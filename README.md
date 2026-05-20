# tmux-claude-monitor

A tmux plugin that shows you, at a glance, what every Claude Code session in
your tmux is doing — and lets you jump straight to the one that needs you.

```
status bar:  󰚩 4 (1!)        ← 4 claude panes, 1 needs attention
picker (prefix+C):
  working · main   · core-services    · fix-auth-bug      · 2m ago
  waiting · dev    · admin-frontend   · upload-pdf-flow   · 12s ago     ← (1!)
  idle    · main   · tmux-claude…     · encapsulated-…    · 8m ago
```

## Requirements

`tmux ≥ 3.0`, `jq`, `fzf`, and Claude Code installed (`~/.claude/`).

## Install

Via [TPM](https://github.com/tmux-plugins/tpm), add to your tmux config:

```tmux
set -g @plugin 'pehota/tmux-claude-monitor'
set -g status-right '#{@claude_status} | %H:%M'
```

Then `prefix + I`. Claude Code hooks are installed automatically on first load
(a tmux toast confirms). Nothing else to do.

## Use

- **Status line** — `#{@claude_status}` renders as `󰚩 <total> (<attention>!)`.
  The `(N!)` count is how many panes finished or got blocked while you weren't
  looking. Empty when no Claude is running.
- **Picker** — `prefix + C` opens a popup. Pick a pane → tmux switches to it
  and clears its attention flag. Rebind with `set -g @claude-monitor-key 'X'`.

  ![picker popup showing two running claude sessions](docs/picker.png)

- **Session names** — sessions started with `claude -n my-task` show as
  `my-task`; otherwise the auto-generated slug
  (`encapsulated-dazzling-giraffe`) is used.

### State color key

| Color          | State     | Means                                          |
| -------------- | --------- | ---------------------------------------------- |
| 🟡 bold yellow | `working` | Claude is generating                           |
| 🟢 green       | `idle`    | Finished, waiting for next prompt              |
| 🔴 bold red    | `waiting` | Blocked mid-task on a permission/input request |
| ⚫ dim grey    | `unknown` | No hook has fired yet for this pane            |

## Uninstall

```sh
~/.tmux/plugins/tmux-claude-monitor/scripts/uninstall_hooks.sh
```

Strips only entries tagged `tmux-claude-monitor` from `~/.claude/settings.json`
(other hooks untouched), deletes the auto-install marker. Then remove the
`@plugin` line and `prefix + alt + u` to drop the plugin itself.

For a fully nuclear uninstall (also clears runtime state and the TPM symlink):

```sh
~/.tmux/plugins/tmux-claude-monitor/uninstall.sh
```

## How it works

Two decoupled layers sharing files in `~/.cache/tmux-claude/`:

- **Claude side** — nine hooks (`SessionStart`, `UserPromptSubmit`, `Stop`,
  `Notification`, `PreToolUse`, `PostToolUse`, `PostToolUseFailure`,
  `PermissionRequest`, `PermissionDenied`) write per-pane JSON state on
  lifecycle events. Each file is named `%N.json` where `%N` is the tmux pane
  id (from `$TMUX_PANE`).
- **Tmux side** — `status_line.sh` polls those files on every status-interval
  tick and emits the indicator. `picker.sh` reads them on demand for the fzf
  popup. `detect.sh` finds claude processes by joining `tmux list-panes` with
  a `ps` snapshot in a single awk pass.

Neither side knows about the other directly — they communicate purely through
the state files. Stale files (panes that no longer exist) get cleaned up by
`detect.sh` automatically.

See [`docs/architecture.md`](docs/architecture.md) for a detailed diagram.

## Contributing

Commits must follow [Conventional Commits](https://www.conventionalcommits.org/)
— `scripts/publish.sh` derives semver bumps from the subjects. A `commit-msg`
hook in `scripts/git-hooks/` enforces this locally. Enable it once per clone:

```sh
git config core.hooksPath scripts/git-hooks
```

(Git refuses to auto-run hooks from a fresh clone for security reasons, so
this step is unavoidably manual — it's a single command, then every commit is
checked.)

## Publishing a release

`scripts/publish.sh` automates versioning and tagging. It scans
[conventional-commit](https://www.conventionalcommits.org/) subjects since
the last `v*` tag and chooses the bump:

| Commit prefix | Bump | Notes |
|---|---|---|
| `feat!:` / `fix!:` / `BREAKING CHANGE:` in body | **major** | `vX.0.0` |
| `feat:` | **minor** | `v0.X.0` |
| `fix:` | **patch** | `v0.0.X` |
| `chore:` / `docs:` / `refactor:` / `perf:` / `test:` | none | ignored unless paired with the above |

Then it generates a new `CHANGELOG.md` section, commits, tags, and pushes.

```sh
./scripts/publish.sh --dry-run   # preview the bump + changelog
./scripts/publish.sh             # interactive: publish / abort / edit version
./scripts/publish.sh --yes       # skip the prompt (for CI)
```

The interactive prompt is `y / n / e`. `e` lets you type a different version
(e.g. to jump to `1.0.0`); the changelog section is regenerated with that
version and the plan is re-shown for confirmation.

The script refuses to run on a dirty working tree and exits cleanly if no
semver-impacting commits exist since the last tag.

## Troubleshooting

- **Picker shows nothing.** No Claude Code is running in any pane (the plugin
  detects via `ps` ancestry walk from each tmux pane).
- **Status line is empty.** Either no Claude is running or `jq` is missing
  from tmux's `default-shell` `PATH`.
- **A pane shows `unknown`.** The session predates the hook install. Submit
  any prompt to fire a hook and populate the state.
- **Hooks not firing.** Confirm `jq '.hooks' ~/.claude/settings.json` lists
  the nine event entries tagged `"tmux-claude-monitor": true`. If not,
  re-run `scripts/install_hooks.sh` manually.

## File layout

```
claude-monitor.tmux             # TPM entry, auto-installs hooks on first load
uninstall.sh                    # full-uninstall helper
scripts/
  status_line.sh                # status-right indicator
  picker.sh                     # fzf popup
  detect.sh                     # pane → claude resolver, TSV emitter
  install_hooks.sh              # jq-merge hooks into ~/.claude/settings.json
  uninstall_hooks.sh            # remove them
  hooks/
    on_session_start.sh         # state = idle, capture session name
    on_prompt_submit.sh         # state = working
    on_stop.sh                  # state = idle, bell
    on_notification.sh          # passive notification, attention flag only
    on_pre_tool_use.sh          # state = waiting (only AskUserQuestion)
    on_post_tool_use.sh         # state = working
    on_post_tool_use_failure.sh # state = idle
    on_permission_request.sh    # state = waiting
    on_permission_denied.sh     # state = idle
  lib/
    state.sh                    # JSON read/write helpers
    panes.sh                    # tmux↔ps process-tree join
docs/architecture.md            # detailed design
```
