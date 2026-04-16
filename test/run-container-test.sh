#!/usr/bin/env bash

set -euo pipefail

IMAGE_NAME="${SMARTSH_TEST_IMAGE:-smartsh:test}"
SHELL_NAME="${1:-zsh}"
CLI_NAME="${2:-codex}"
MODE_NAME="${3:-interactive}"

if command -v docker >/dev/null 2>&1; then
  RUNTIME="docker"
elif command -v podman >/dev/null 2>&1; then
  RUNTIME="podman"
else
  echo "No supported container runtime found. Install docker or podman." >&2
  exit 1
fi

case "$SHELL_NAME" in
  bash|zsh|fish) ;;
  *)
    echo "Usage: $0 [bash|zsh|fish] [codex|claude|gemini] [interactive|yolo]" >&2
    exit 1
    ;;
esac

case "$CLI_NAME" in
  codex|claude|gemini) ;;
  *)
    echo "Usage: $0 [bash|zsh|fish] [codex|claude|gemini] [interactive|yolo]" >&2
    exit 1
    ;;
esac

case "$MODE_NAME" in
  interactive|yolo) ;;
  *)
    echo "Usage: $0 [bash|zsh|fish] [codex|claude|gemini] [interactive|yolo]" >&2
    exit 1
    ;;
esac

"$RUNTIME" build -t "$IMAGE_NAME" -f /workspace/test/Dockerfile /workspace >/dev/null 2>&1 && BUILD_CONTEXT="/workspace" || BUILD_CONTEXT=""
if [[ -z "$BUILD_CONTEXT" ]]; then
  "$RUNTIME" build -t "$IMAGE_NAME" -f test/Dockerfile .
fi

exec "$RUNTIME" run --rm -it \
  -e SMARTSH_TEST_SHELL="$SHELL_NAME" \
  -e SMARTSH_TEST_CLI="$CLI_NAME" \
  -e SMARTSH_TEST_MODE="$MODE_NAME" \
  "$IMAGE_NAME"
