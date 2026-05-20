# tmux-claude-monitor

Tmux plugin (pure bash) that surfaces Claude Code session state in the status line + an fzf picker.

## Architecture

Two decoupled layers communicating only via JSON files in `~/.cache/tmux-claude/<pane-id>.json`:

- **Claude side** — `scripts/hooks/*.sh` write per-pane state on Claude Code lifecycle events. Registered in `~/.claude/settings.json` by `scripts/install_hooks.sh` (jq-merge, tagged `"tmux-claude-monitor": true`).
- **Tmux side** — `scripts/status_line.sh` (polled via `#{@claude_status}`) and `scripts/picker.sh` (prefix+C) read those files. `scripts/detect.sh` joins `tmux list-panes` with `ps` to map panes → claude PIDs and cleans stale state.

Shared helpers: `scripts/lib/state.sh` (JSON read/write), `scripts/lib/panes.sh` (tmux↔ps join).

States: `working` / `idle` / `waiting` / `unknown`.

## Conventions

- Pure bash; deps are `tmux ≥ 3.0`, `jq`, `fzf`. No other runtimes.
- Use [Conventional Commits](https://www.conventionalcommits.org/) — `scripts/publish.sh` derives semver bumps from them.
- Hook scripts must be idempotent and fast (they run on every Claude event).
- Never edit `~/.claude/settings.json` directly; go through `install_hooks.sh` / `uninstall_hooks.sh` so the `tmux-claude-monitor` tag stays intact.

## Entry points

- `claude-monitor.tmux` — TPM entry, auto-installs hooks on first load.
- `scripts/publish.sh` — versioning/tagging (`--dry-run` to preview).
- `docs/architecture.md` — full design.
