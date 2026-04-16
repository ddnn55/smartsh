# smartsh

Type AI prompts right into your normal shell.

Supported AI CLIs:

- `codex`
- `claude`
- `gemini`

Supported shells:

- `bash`
- `zsh`
- `fish`

## Install

Local install:

```bash
bash install.sh
```

Pipeable install once this repo is published somewhere raw-file accessible:

```bash
curl -fsSL https://raw.githubusercontent.com/OWNER/REPO/main/install.sh | bash
```

The installer:

- detects which AI CLIs are available on your `PATH`
- shows a terminal menu to choose the backing CLI
- lets you choose `interactive` or `yolo`
- installs a `smartsh` command into `~/.local/bin`
- updates your selected shell rc file with a managed `smartsh` block

## Isolated macOS testing

You can test `smartsh` in a disposable temp home on macOS without touching your real dotfiles.

Run:

```bash
chmod +x test/run-macos-sandbox.sh
./test/run-macos-sandbox.sh zsh codex interactive
```

Arguments:

- shell: `bash`, `zsh`, or `fish`
- CLI: `codex`, `claude`, or `gemini`
- mode: `interactive` or `yolo`

What it does:

- creates a fresh temporary `HOME`
- sets isolated `XDG_CONFIG_HOME` and `SMARTSH_BIN_DIR`
- runs the installer against that temp home
- opens the selected shell interactively with `smartsh` enabled
- uses the real installed CLI by default
- can use stubbed CLIs if you set `SMARTSH_TEST_USE_STUBS=1`

Inside the sandbox shell:

```bash
smartsh doctor
cat ~/.config/smartsh/config
this is an ai prompt now
```

The prompt line should trigger `smartsh`, which will call the selected real CLI inside the isolated temp-home environment.

If you want stubbed testing instead:

```bash
SMARTSH_TEST_USE_STUBS=1 ./test/run-macos-sandbox.sh fish codex interactive
```

## Usage

Reconfigure at any time:

```bash
smartsh configure
```

Check status:

```bash
smartsh doctor
```

Print shell integration manually:

```bash
smartsh init zsh
smartsh init bash
smartsh init fish
```

Install or remove hooks manually:

```bash
smartsh install-hooks zsh
smartsh uninstall-hooks zsh
```

## Dispatch behavior

`smartsh` maps modes like this:

- `codex`
  - `interactive`: `codex "<prompt>"`
  - `yolo`: `codex exec --skip-git-repo-check --dangerously-bypass-approvals-and-sandbox "<prompt>"`
- `claude`
  - `interactive`: `claude "<prompt>"`
  - `yolo`: `claude --dangerously-skip-permissions -p "<prompt>"`
- `gemini`
  - `interactive`: `gemini -i "<prompt>"`
  - `yolo`: `gemini -y -p "<prompt>"`

## Notes

- The shell handler can only reconstruct the prompt from shell-parsed argv, so quote characters are not preserved exactly.
- Existing command-not-found handlers are chained when possible.
