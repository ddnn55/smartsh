#!/usr/bin/env bash

set -euo pipefail

TEST_HOME="${TEST_HOME:-/tmp/smartsh-home}"
STUB_BIN_DIR="/tmp/smartsh-stub-bin"
DEFAULT_SHELL="${SMARTSH_TEST_SHELL:-zsh}"
DEFAULT_CLI="${SMARTSH_TEST_CLI:-codex}"
DEFAULT_MODE="${SMARTSH_TEST_MODE:-interactive}"
NON_INTERACTIVE="${SMARTSH_TEST_NON_INTERACTIVE:-1}"

mkdir -p "$TEST_HOME" "$STUB_BIN_DIR"

create_stub_cli() {
  local name="$1"
  cat > "$STUB_BIN_DIR/$name" <<EOF
#!/usr/bin/env bash
printf '%s %s\n' "$name" "\$*" >> "$TEST_HOME/cli-invocations.log"
printf '[stub:%s] %s\n' "$name" "\$*"
EOF
  chmod +x "$STUB_BIN_DIR/$name"
}

create_stub_cli codex
create_stub_cli claude
create_stub_cli gemini

export HOME="$TEST_HOME"
export XDG_CONFIG_HOME="$HOME/.config"
export SMARTSH_BIN_DIR="$HOME/.local/bin"
export PATH="$STUB_BIN_DIR:$SMARTSH_BIN_DIR:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

mkdir -p "$HOME/.config" "$HOME/.local/bin"

if [[ "$NON_INTERACTIVE" == "1" ]]; then
  export SMARTSH_CLI="$DEFAULT_CLI"
  export SMARTSH_MODE="$DEFAULT_MODE"
  case "$DEFAULT_SHELL" in
    bash) export SMARTSH_SHELLS="bash" ;;
    zsh) export SMARTSH_SHELLS="zsh" ;;
    fish) export SMARTSH_SHELLS="fish" ;;
    *) echo "Unsupported SMARTSH_TEST_SHELL: $DEFAULT_SHELL" >&2; exit 1 ;;
  esac
  /workspace/install.sh >/tmp/smartsh-install.log
else
  /workspace/install.sh
fi

cat <<EOF
smartsh test container ready

Home: $HOME
Shell: $DEFAULT_SHELL
CLI stub: $DEFAULT_CLI
Mode: $DEFAULT_MODE

Files:
  install log: /tmp/smartsh-install.log
  config: $XDG_CONFIG_HOME/smartsh/config
  invocation log: $HOME/cli-invocations.log

Try:
  smartsh doctor
  smartsh dispatch explain this repo
  $DEFAULT_SHELL
EOF

exec "$DEFAULT_SHELL" -i
