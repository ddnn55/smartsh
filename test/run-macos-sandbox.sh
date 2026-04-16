#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEFAULT_SHELL_NAME="${SHELL##*/}"
case "$DEFAULT_SHELL_NAME" in
  bash|zsh|fish) ;;
  *) DEFAULT_SHELL_NAME="fish" ;;
esac
SHELL_NAME="${1:-$DEFAULT_SHELL_NAME}"
CLI_NAME="${2:-codex}"
MODE_NAME="${3:-interactive}"
NON_INTERACTIVE="${SMARTSH_TEST_NON_INTERACTIVE:-1}"
USE_STUBS="${SMARTSH_TEST_USE_STUBS:-0}"

usage() {
  cat <<EOF
Usage: $0 [bash|zsh|fish] [codex|claude|gemini] [interactive|yolo]

Creates a disposable temp HOME, installs smartsh into it, and opens the
selected shell with smartsh enabled.

Defaults to the real installed AI CLI. Set SMARTSH_TEST_USE_STUBS=1 to use
stubbed CLIs instead.
EOF
}

case "$SHELL_NAME" in
  bash|zsh|fish) ;;
  -h|--help)
    usage
    exit 0
    ;;
  *)
    usage >&2
    exit 1
    ;;
esac

case "$CLI_NAME" in
  codex|claude|gemini) ;;
  *)
    usage >&2
    exit 1
    ;;
esac

case "$MODE_NAME" in
  interactive|yolo) ;;
  *)
    usage >&2
    exit 1
    ;;
esac

if ! command -v "$SHELL_NAME" >/dev/null 2>&1; then
  echo "Requested shell '$SHELL_NAME' is not installed." >&2
  exit 1
fi

TEMP_HOME="$(mktemp -d "${TMPDIR:-/tmp}/smartsh-home.XXXXXX")"
STUB_BIN_DIR="$TEMP_HOME/stub-bin"
INSTALL_LOG="$TEMP_HOME/install.log"
INVOCATION_LOG="$TEMP_HOME/cli-invocations.log"
CLI_PATH=""

cleanup_notice() {
  cat <<EOF

Sandbox preserved at:
  $TEMP_HOME

To remove it manually:
  rm -rf "$TEMP_HOME"
EOF
}

create_stub_cli() {
  local name="$1"
  cat > "$STUB_BIN_DIR/$name" <<EOF
#!/usr/bin/env bash
printf '%s %s\n' "$name" "\$*" >> "$INVOCATION_LOG"
printf '[stub:%s] %s\n' "$name" "\$*"
EOF
  chmod +x "$STUB_BIN_DIR/$name"
}

mkdir -p "$STUB_BIN_DIR" "$TEMP_HOME/.config" "$TEMP_HOME/.local/bin"
if [[ "$USE_STUBS" == "1" ]]; then
  create_stub_cli codex
  create_stub_cli claude
  create_stub_cli gemini
  CLI_PATH="$STUB_BIN_DIR/$CLI_NAME"
else
  CLI_PATH="$(command -v "$CLI_NAME" || true)"
  if [[ -z "$CLI_PATH" ]]; then
    echo "Requested CLI '$CLI_NAME' is not installed. Set SMARTSH_TEST_USE_STUBS=1 to use stub binaries." >&2
    exit 1
  fi
fi

export HOME="$TEMP_HOME"
export XDG_CONFIG_HOME="$HOME/.config"
export SMARTSH_BIN_DIR="$HOME/.local/bin"
if [[ "$USE_STUBS" == "1" ]]; then
  export PATH="$STUB_BIN_DIR:$SMARTSH_BIN_DIR:$PATH"
else
  export PATH="$SMARTSH_BIN_DIR:$PATH"
fi
export SMARTSH_CLI="$CLI_NAME"
export SMARTSH_MODE="$MODE_NAME"
export SMARTSH_SHELLS="$SHELL_NAME"
export SMARTSH_NON_INTERACTIVE="$NON_INTERACTIVE"

if [[ "$NON_INTERACTIVE" == "1" ]]; then
  "$ROOT_DIR/install.sh" >"$INSTALL_LOG" 2>&1
else
  "$ROOT_DIR/install.sh"
fi

cat <<EOF
smartsh macOS sandbox ready

Home: $HOME
Shell: $SHELL_NAME
CLI: $CLI_NAME
CLI path: $CLI_PATH
Mode: $MODE_NAME

Files:
  install log: $INSTALL_LOG
  config: $XDG_CONFIG_HOME/smartsh/config
EOF

if [[ "$USE_STUBS" == "1" ]]; then
  cat <<EOF
  invocation log: $INVOCATION_LOG
EOF
fi

cat <<EOF

Try:
  smartsh doctor
  cat "$XDG_CONFIG_HOME/smartsh/config"
  this is an ai prompt now
EOF

if [[ "$USE_STUBS" == "1" ]]; then
  cat <<EOF
  cat "$INVOCATION_LOG"
EOF
fi

cleanup_notice

exec "$SHELL_NAME" -i
