# tmux-claude-monitor

A tmux plugin that surfaces the live status of every Claude Code pane in your
tmux status line and gives you a popup picker (powered by `fzf`) to jump
straight to whichever session needs attention. Idle, working, and
notification states are tracked via Claude Code hooks that write small state
files to `$XDG_RUNTIME_DIR` (or `/tmp`), and tmux polls those files on its
normal status-interval tick.

## Requirements

- tmux >= 3.0 (popups + format expansion)
- `jq`
- `fzf`
- `claude` CLI (Claude Code) configured at `~/.claude/`

## Installation

Via [TPM](https://github.com/tmux-plugins/tpm), add to `~/.tmux.conf`:

```tmux
set -g @plugin 'pehota/tmux-claude-monitor'
```

Then press `prefix + I` to fetch and source the plugin.

### Activate the Claude Code hooks (one-time)

The plugin only knows about pane state because Claude Code tells it. Run:

```sh
~/.tmux/plugins/tmux-claude-monitor/scripts/install_hooks.sh
```

This merges `UserPromptSubmit`, `Stop`, and `Notification` hook entries into
`~/.claude/settings.json` (a backup is written to
`~/.claude/settings.json.bak.tmux-claude`). Re-running the installer is safe

- entries are tagged with a `"tmux-claude-monitor": true` marker so they get
  replaced rather than duplicated.

## Configuration

Add the status indicator anywhere in your status line format:

```tmux
set -g status-right '#{@claude_status} %H:%M'
```

Open the popup picker with `prefix + C` (default). To rebind:

```tmux
set -g @claude-monitor-key 'X'
```

## How it works

1. Each Claude Code pane sets `$TMUX_PANE` in its environment.
2. On `UserPromptSubmit` the hook writes a `working` marker keyed by pane id.
3. On `Stop` / `Notification` the marker is updated to `idle` or `attention`.
4. `scripts/status_line.sh` aggregates the state files and emits a glyph
   (e.g. 󰚩) plus counts for the status line.
5. `scripts/detect.sh` powers the `fzf` popup, letting you switch to any
   tracked pane.

## Uninstall

```sh
~/.tmux/plugins/tmux-claude-monitor/scripts/uninstall_hooks.sh
```

This strips every entry tagged with the `tmux-claude-monitor` marker from
`~/.claude/settings.json`, preserving any other hooks you have configured.
To remove the plugin itself, delete the TPM line and run `prefix + alt + u`.

## File layout

```
claude-monitor.tmux           # TPM entry point
scripts/
  status_line.sh              # status-line renderer
  detect.sh                   # popup picker (fzf)
  install_hooks.sh            # merges hooks into ~/.claude/settings.json
  uninstall_hooks.sh          # removes them
  hooks/
    on_prompt_submit.sh       # marks pane as working
    on_stop.sh                # marks pane as idle
    on_notification.sh        # marks pane as attention
  lib/                        # shared helpers
```

## Troubleshooting

- **No panes detected.** The hook scripts rely on `$TMUX_PANE` being set in
  the Claude Code process's environment. Run `tmux show-environment` inside
  the pane, or `printenv TMUX_PANE` from within the same shell where you
  launch `claude` - if it is empty, launch `claude` from a tmux pane rather
  than a detached terminal.
- **Status line is empty.** Ensure `jq` is installed and on `PATH` for tmux's
  shell (`tmux show-options -g default-shell`). The status script silently
  no-ops if `jq` is missing.
- **Hooks didn't fire.** Confirm `~/.claude/settings.json` contains entries
  with `"tmux-claude-monitor": true` after running the installer, and that
  the referenced paths exist and are executable.
