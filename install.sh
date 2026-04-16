#!/usr/bin/env bash

set -euo pipefail

SMARTSH_BIN_DIR="${SMARTSH_BIN_DIR:-$HOME/.local/bin}"
SMARTSH_TARGET="$SMARTSH_BIN_DIR/smartsh"

mkdir -p "$SMARTSH_BIN_DIR"

cat > "$SMARTSH_TARGET" <<'SMARTSH_EOF'
#!/usr/bin/env bash

set -euo pipefail

SMARTSH_VERSION="0.1.0"
SMARTSH_NAME="smartsh"
SMARTSH_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}/smartsh"
SMARTSH_CONFIG_FILE="$SMARTSH_CONFIG_HOME/config"
SMARTSH_BIN_DIR="${SMARTSH_BIN_DIR:-$HOME/.local/bin}"
SMARTSH_MANAGED_START="# >>> smartsh >>>"
SMARTSH_MANAGED_END="# <<< smartsh <<<"

smartsh_print() {
  printf '%s\n' "$*"
}

smartsh_err() {
  printf '%s\n' "$*" >&2
}

smartsh_ui_print() {
  if smartsh_has_tty; then
    printf '%s\n' "$*" > /dev/tty
  else
    printf '%s\n' "$*" >&2
  fi
}

smartsh_has_tty() {
  [[ -t 1 ]] || [[ -r /dev/tty && -w /dev/tty ]]
}

smartsh_prompt() {
  local prompt="$1"
  local default="${2-}"
  local answer

  if smartsh_has_tty; then
    if [[ -n "$default" ]]; then
      printf '%s [%s]: ' "$prompt" "$default" > /dev/tty
    else
      printf '%s: ' "$prompt" > /dev/tty
    fi
    IFS= read -r answer < /dev/tty || true
    if [[ -z "$answer" ]]; then
      answer="$default"
    fi
    printf '%s' "$answer"
    return 0
  fi

  printf '%s' "$default"
}

smartsh_detect_available_clis() {
  local cli
  for cli in codex claude gemini; do
    if command -v "$cli" >/dev/null 2>&1; then
      printf '%s\n' "$cli"
    fi
  done
}

smartsh_default_cli() {
  smartsh_detect_available_clis | head -n 1
}

smartsh_require_available_cli() {
  local cli="$1"
  if ! command -v "$cli" >/dev/null 2>&1; then
    smartsh_err "Configured CLI '$cli' is not available on PATH."
    exit 1
  fi
}

smartsh_ensure_config_dir() {
  mkdir -p "$SMARTSH_CONFIG_HOME"
}

smartsh_load_config() {
  SMARTSH_CLI="${SMARTSH_CLI:-}"
  SMARTSH_MODE="${SMARTSH_MODE:-interactive}"

  if [[ -f "$SMARTSH_CONFIG_FILE" ]]; then
    # shellcheck disable=SC1090
    source "$SMARTSH_CONFIG_FILE"
  fi

  if [[ -z "${SMARTSH_CLI:-}" ]]; then
    SMARTSH_CLI="$(smartsh_default_cli || true)"
  fi

  if [[ -z "${SMARTSH_MODE:-}" ]]; then
    SMARTSH_MODE="interactive"
  fi
}

smartsh_write_config() {
  local cli="$1"
  local mode="$2"

  smartsh_ensure_config_dir
  cat > "$SMARTSH_CONFIG_FILE" <<EOF
SMARTSH_CLI=$(printf '%q' "$cli")
SMARTSH_MODE=$(printf '%q' "$mode")
EOF
}

smartsh_current_shell_default() {
  local shell_name
  shell_name="${SHELL##*/}"
  case "$shell_name" in
    bash|zsh|fish) printf '%s' "$shell_name" ;;
    *) printf 'zsh' ;;
  esac
}

smartsh_choose_cli() {
  local -a available
  local cli default_cli answer index

  mapfile -t available < <(smartsh_detect_available_clis)
  if [[ "${#available[@]}" -eq 0 ]]; then
    smartsh_err "No supported AI CLI found. Install one of: codex, claude, gemini."
    exit 1
  fi

  if [[ "${#available[@]}" -eq 1 ]]; then
    printf '%s' "${available[0]}"
    return 0
  fi

  default_cli="${SMARTSH_CLI:-${available[0]}}"
  smartsh_ui_print ""
  smartsh_ui_print "Available AI CLIs:"
  index=1
  for cli in "${available[@]}"; do
    smartsh_ui_print "  $index. $cli"
    index=$((index + 1))
  done

  answer="$(smartsh_prompt "Select CLI by number" "1")"
  if [[ "$answer" =~ ^[0-9]+$ ]] && (( answer >= 1 && answer <= ${#available[@]} )); then
    printf '%s' "${available[answer-1]}"
    return 0
  fi

  printf '%s' "$default_cli"
}

smartsh_choose_mode() {
  local answer
  smartsh_ui_print ""
  smartsh_ui_print "Select mode:"
  smartsh_ui_print "  1. interactive"
  smartsh_ui_print "  2. yolo"
  answer="$(smartsh_prompt "Select mode by number" "1")"
  case "$answer" in
    2) printf 'yolo' ;;
    *) printf 'interactive' ;;
  esac
}

smartsh_choose_shells() {
  local default_shell answer
  default_shell="$(smartsh_current_shell_default)"
  smartsh_ui_print ""
  smartsh_ui_print "Shell hooks to install (comma-separated):"
  smartsh_ui_print "  1. bash"
  smartsh_ui_print "  2. zsh"
  smartsh_ui_print "  3. fish"
  answer="$(smartsh_prompt "Select shell numbers" "$(
    case "$default_shell" in
      bash) printf '1' ;;
      zsh) printf '2' ;;
      fish) printf '3' ;;
      *) printf '2' ;;
    esac
  )")"

  case "$answer" in
    *1*|*2*|*3*)
      local result=()
      [[ "$answer" == *1* ]] && result+=("bash")
      [[ "$answer" == *2* ]] && result+=("zsh")
      [[ "$answer" == *3* ]] && result+=("fish")
      printf '%s\n' "${result[@]}"
      ;;
    *)
      printf '%s\n' "$default_shell"
      ;;
  esac
}

smartsh_rc_file_for_shell() {
  local shell_name="$1"
  case "$shell_name" in
    bash) printf '%s' "$HOME/.bashrc" ;;
    zsh) printf '%s' "$HOME/.zshrc" ;;
    fish) printf '%s' "${XDG_CONFIG_HOME:-$HOME/.config}/fish/config.fish" ;;
    *)
      smartsh_err "Unsupported shell '$shell_name'."
      exit 1
      ;;
  esac
}

smartsh_managed_block() {
  local shell_name="$1"
  case "$shell_name" in
    bash|zsh)
      cat <<EOF
$SMARTSH_MANAGED_START
if command -v smartsh >/dev/null 2>&1; then
  eval "\$(smartsh init $shell_name)"
fi
$SMARTSH_MANAGED_END
EOF
      ;;
    fish)
      cat <<EOF
$SMARTSH_MANAGED_START
if command -sq smartsh
  smartsh init fish | source
end
$SMARTSH_MANAGED_END
EOF
      ;;
  esac
}

smartsh_strip_managed_block() {
  local file="$1"
  [[ -f "$file" ]] || return 0
  awk -v start="$SMARTSH_MANAGED_START" -v end="$SMARTSH_MANAGED_END" '
    $0 == start { skip=1; next }
    $0 == end { skip=0; next }
    skip != 1 { print }
  ' "$file" > "${file}.smartsh.tmp"
  mv "${file}.smartsh.tmp" "$file"
}

smartsh_install_hook_for_shell() {
  local shell_name="$1"
  local rc_file
  rc_file="$(smartsh_rc_file_for_shell "$shell_name")"
  mkdir -p "$(dirname "$rc_file")"
  touch "$rc_file"
  smartsh_strip_managed_block "$rc_file"
  if [[ -s "$rc_file" ]]; then
    printf '\n' >> "$rc_file"
  fi
  smartsh_managed_block "$shell_name" >> "$rc_file"
  smartsh_print "Updated $rc_file"
}

smartsh_uninstall_hook_for_shell() {
  local shell_name="$1"
  local rc_file
  rc_file="$(smartsh_rc_file_for_shell "$shell_name")"
  [[ -f "$rc_file" ]] || return 0
  smartsh_strip_managed_block "$rc_file"
  smartsh_print "Removed hook from $rc_file"
}

smartsh_init_bash() {
  cat <<'EOF'
if declare -F command_not_found_handle >/dev/null 2>&1 && ! declare -F _smartsh_prev_command_not_found_handle >/dev/null 2>&1; then
  eval "$(declare -f command_not_found_handle | sed '1s/command_not_found_handle/_smartsh_prev_command_not_found_handle/')"
fi
command_not_found_handle() {
  if command -v smartsh >/dev/null 2>&1; then
    smartsh shell-dispatch bash "$@"
    return $?
  fi
  if declare -F _smartsh_prev_command_not_found_handle >/dev/null 2>&1; then
    _smartsh_prev_command_not_found_handle "$@"
    return $?
  fi
  printf '%s: command not found\n' "$1" >&2
  return 127
}
EOF
}

smartsh_init_zsh() {
  cat <<'EOF'
if typeset -f command_not_found_handler >/dev/null 2>&1 && ! typeset -f _smartsh_prev_command_not_found_handler >/dev/null 2>&1; then
  functions[_smartsh_prev_command_not_found_handler]="$functions[command_not_found_handler]"
fi
command_not_found_handler() {
  if command -v smartsh >/dev/null 2>&1; then
    smartsh shell-dispatch zsh "$@"
    return $?
  fi
  if typeset -f _smartsh_prev_command_not_found_handler >/dev/null 2>&1; then
    _smartsh_prev_command_not_found_handler "$@"
    return $?
  fi
  printf '%s: command not found\n' "$1" >&2
  return 127
}
_smartsh_zsh_should_dispatch_buffer() {
  local line words first_word
  line="${BUFFER:-}"
  [[ -n "${line//[[:space:]]/}" ]] || return 1

  words=("${(z)line}")
  [[ "${#words[@]}" -gt 0 ]] || return 1

  first_word="${words[1]}"
  [[ "$first_word" == *"="* ]] && return 1

  if whence -w -- "$first_word" >/dev/null 2>&1; then
    return 1
  fi

  return 0
}
if [[ -o interactive ]] && whence -w zle >/dev/null 2>&1; then
  function _smartsh_accept_line() {
    if _smartsh_zsh_should_dispatch_buffer; then
      local prompt_line="$BUFFER"
      BUFFER=""
      zle -I
      print -s -- "$prompt_line"
      smartsh dispatch "$prompt_line"
      zle redisplay
      return 0
    fi
    zle .accept-line
  }
  zle -N accept-line _smartsh_accept_line
fi
EOF
}

smartsh_init_fish() {
  cat <<'EOF'
if functions -q fish_command_not_found; and not functions -q __smartsh_prev_fish_command_not_found
  functions -c fish_command_not_found __smartsh_prev_fish_command_not_found
end
function __smartsh_fish_should_dispatch
  set -l line (commandline -b)
  if test -z (string trim -- "$line")
    return 1
  end

  set -l words (commandline -b --tokens-raw)
  if test (count $words) -eq 0
    return 1
  end

  set -l first_word $words[1]
  if string match -q '*=*' -- "$first_word"
    return 1
  end

  if type -q -- "$first_word"
    return 1
  end

  return 0
end
function __smartsh_fish_accept_line
  if __smartsh_fish_should_dispatch
    set -l prompt_line (commandline -b)
    commandline -r ''
    smartsh dispatch "$prompt_line"
    commandline -f repaint
    return 0
  end

  commandline -f execute
end
function fish_command_not_found
  if command -sq smartsh
    smartsh shell-dispatch fish $argv
    return $status
  end
  if functions -q __smartsh_prev_fish_command_not_found
    __smartsh_prev_fish_command_not_found $argv
    return $status
  end
  printf '%s: command not found\n' $argv[1] >&2
  return 127
end
bind \r __smartsh_fish_accept_line
bind \n __smartsh_fish_accept_line
EOF
}

smartsh_join_args() {
  local first=1
  local arg
  for arg in "$@"; do
    if (( first )); then
      printf '%s' "$arg"
      first=0
    else
      printf ' %s' "$arg"
    fi
  done
}

smartsh_dispatch_prompt() {
  local prompt="${1-}"
  smartsh_load_config

  if [[ -z "${SMARTSH_CLI:-}" ]]; then
    smartsh_err "smartsh is not configured. Run 'smartsh configure'."
    exit 1
  fi

  smartsh_require_available_cli "$SMARTSH_CLI"

  case "$SMARTSH_CLI" in
    codex)
      if [[ "$SMARTSH_MODE" == "yolo" ]]; then
        exec codex exec --skip-git-repo-check --dangerously-bypass-approvals-and-sandbox "$prompt"
      else
        exec codex "$prompt"
      fi
      ;;
    claude)
      if [[ "$SMARTSH_MODE" == "yolo" ]]; then
        exec claude --dangerously-skip-permissions -p "$prompt"
      else
        exec claude "$prompt"
      fi
      ;;
    gemini)
      if [[ "$SMARTSH_MODE" == "yolo" ]]; then
        exec gemini -y -p "$prompt"
      else
        exec gemini -i "$prompt"
      fi
      ;;
    *)
      smartsh_err "Unsupported CLI '$SMARTSH_CLI'."
      exit 1
      ;;
  esac
}

smartsh_doctor() {
  local cli
  smartsh_load_config
  smartsh_print "smartsh $SMARTSH_VERSION"
  smartsh_print "Config: $SMARTSH_CONFIG_FILE"
  smartsh_print "Selected CLI: ${SMARTSH_CLI:-<none>}"
  smartsh_print "Mode: ${SMARTSH_MODE:-<none>}"
  smartsh_print ""
  smartsh_print "Detected CLIs:"
  for cli in codex claude gemini; do
    if command -v "$cli" >/dev/null 2>&1; then
      smartsh_print "  - $cli: $(command -v "$cli")"
    else
      smartsh_print "  - $cli: not found"
    fi
  done
}

smartsh_configure() {
  local cli mode
  local -a shells=()

  smartsh_load_config
  cli="${SMARTSH_CLI:-}"
  mode="${SMARTSH_MODE:-interactive}"

  if [[ "${1-}" != "--non-interactive" ]]; then
    cli="$(smartsh_choose_cli)"
    mode="$(smartsh_choose_mode)"
    mapfile -t shells < <(smartsh_choose_shells)
  else
    cli="${SMARTSH_CLI:-$(smartsh_default_cli || true)}"
    mode="${SMARTSH_MODE:-interactive}"
    if [[ -n "${SMARTSH_SHELLS:-}" ]]; then
      IFS=',' read -r -a shells <<< "$SMARTSH_SHELLS"
    else
      shells=("$(smartsh_current_shell_default)")
    fi
  fi

  if [[ -z "$cli" ]]; then
    smartsh_err "No supported AI CLI found. Install one of: codex, claude, gemini."
    exit 1
  fi

  smartsh_write_config "$cli" "$mode"
  smartsh_print ""
  smartsh_print "Saved config:"
  smartsh_print "  CLI: $cli"
  smartsh_print "  Mode: $mode"

  if [[ "${#shells[@]}" -gt 0 ]]; then
    smartsh_print ""
    for shell_name in "${shells[@]}"; do
      smartsh_install_hook_for_shell "$shell_name"
    done
  fi
}

smartsh_usage() {
  cat <<EOF
smartsh $SMARTSH_VERSION

Usage:
  smartsh configure [--non-interactive]
  smartsh dispatch <prompt...>
  smartsh shell-dispatch <shell> <words...>
  smartsh init <bash|zsh|fish>
  smartsh install-hooks <bash|zsh|fish>...
  smartsh uninstall-hooks <bash|zsh|fish>...
  smartsh doctor
  smartsh version
EOF
}

main() {
  local cmd="${1-help}"
  shift || true

  case "$cmd" in
    configure|reconfigure)
      smartsh_configure "$@"
      ;;
    dispatch)
      smartsh_dispatch_prompt "$(smartsh_join_args "$@")"
      ;;
    shell-dispatch)
      local shell_name="${1-}"
      shift || true
      if [[ -z "$shell_name" ]]; then
        smartsh_err "shell-dispatch requires a shell name."
        exit 1
      fi
      smartsh_dispatch_prompt "$(smartsh_join_args "$@")"
      ;;
    init)
      case "${1-}" in
        bash) smartsh_init_bash ;;
        zsh) smartsh_init_zsh ;;
        fish) smartsh_init_fish ;;
        *)
          smartsh_err "Usage: smartsh init <bash|zsh|fish>"
          exit 1
          ;;
      esac
      ;;
    install-hooks)
      if [[ "$#" -eq 0 ]]; then
        set -- "$(smartsh_current_shell_default)"
      fi
      local shell_name
      for shell_name in "$@"; do
        smartsh_install_hook_for_shell "$shell_name"
      done
      ;;
    uninstall-hooks)
      if [[ "$#" -eq 0 ]]; then
        set -- bash zsh fish
      fi
      local shell_name
      for shell_name in "$@"; do
        smartsh_uninstall_hook_for_shell "$shell_name"
      done
      ;;
    doctor|status)
      smartsh_doctor
      ;;
    version|--version|-v)
      smartsh_print "$SMARTSH_VERSION"
      ;;
    help|--help|-h)
      smartsh_usage
      ;;
    *)
      smartsh_usage
      exit 1
      ;;
  esac
}

main "$@"
SMARTSH_EOF

chmod +x "$SMARTSH_TARGET"

printf 'Installed smartsh to %s\n' "$SMARTSH_TARGET"
if ! printf '%s' "$PATH" | grep -q "$SMARTSH_BIN_DIR"; then
  printf 'Add %s to PATH if needed.\n' "$SMARTSH_BIN_DIR"
fi

if [[ "${SMARTSH_NON_INTERACTIVE:-0}" == "1" ]]; then
  "$SMARTSH_TARGET" configure --non-interactive
else
  "$SMARTSH_TARGET" configure
fi
