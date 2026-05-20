# tmux-claude-monitor — Architecture

```
╔══════════════════════════════════════════════════════════════════════════════════╗
║              tmux-claude-monitor — Architecture                                  ║
╚══════════════════════════════════════════════════════════════════════════════════╝

┌─────────────────────────────────────────────────────────────────────────────────┐
│ CONFIGURATION (one-time install)                                                │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│  ~/.config/tmux/tmux.conf                  ~/.claude/settings.json              │
│  ┌──────────────────────────┐              ┌─────────────────────────────────┐  │
│  │ set -g @plugin           │              │ {                               │  │
│  │   'tmux-claude-monitor'  │              │   "hooks": {                    │  │
│  │ run-shell (after tpm):   │              │     "SessionStart":     [...]   │  │
│  │   prepend @claude_status │              │     "UserPromptSubmit": [...]   │  │
│  │   to status-right        │              │     "Stop":             [...]   │  │
│  └──────────────────────────┘              │     "Notification":     [...]   │  │
│            │                               │   }                             │  │
│            │ TPM loads on startup          │ }                               │  │
│            ▼                               └─────────────────────────────────┘  │
│  ┌──────────────────────────┐                          ▲                        │
│  │ claude-monitor.tmux      │                          │ install_hooks.sh       │
│  │  • set @claude_status to │                          │ uninstall_hooks.sh     │
│  │    #(status_line.sh)     │                          │   (jq merge,           │
│  │  • bind prefix+C →       │                          │    marker-tagged,      │
│  │    display-popup picker  │                          │    idempotent)         │
│  └──────────────────────────┘                          │                        │
│                                                                                 │
└─────────────────────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────────────────────┐
│ RUNTIME DATA FLOW                                                               │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│   ┌──── claude side ──────────────────┐    ┌──── tmux side ─────────────────┐   │
│   │                                   │    │                                │   │
│   │   claude (in pane %N)             │    │   tmux daemon                  │   │
│   │   ┌─────────────────────┐         │    │   ┌──────────────────────┐     │   │
│   │   │ User types prompt   │         │    │   │ status-interval=5s   │     │   │
│   │   └──────────┬──────────┘         │    │   │ ticks status line    │     │   │
│   │              ▼                    │    │   └──────────┬───────────┘     │   │
│   │   ┌─────────────────────┐         │    │              │                 │   │
│   │   │ Lifecycle event:    │         │    │              ▼                 │   │
│   │   │  SessionStart       │         │    │   ┌──────────────────────┐     │   │
│   │   │  UserPromptSubmit   │         │    │   │ status_line.sh       │     │   │
│   │   │  Stop               │         │    │   │  • find_claude_panes │     │   │
│   │   │  Notification       │         │    │   │  • count total       │     │   │
│   │   └──────────┬──────────┘         │    │   │  • count attn:       │     │   │
│   │              │ env: $TMUX_PANE,   │    │   │    panes whose JSON  │     │   │
│   │              │      $CLAUDE_CODE_ │    │   │    has .attn == true │     │   │
│   │              │      SESSION_ID    │    │   │  • emit 󰚩 N (M!)     │     │   │
│   │              │ stdin: JSON        │    │   └──────────┬───────────┘     │   │
│   │              │  {prompt, cwd,     │    │              ▼                 │   │
│   │              │   session_id,...}  │    │      status bar render         │   │
│   │              ▼                    │    │                                │   │
│   │  ┌─────────────────────────────┐  │    │   prefix+C  (keybind)          │   │
│   │  │ hooks/on_session_start.sh   │  │    │      │                         │   │
│   │  │ hooks/on_prompt_submit.sh   │  │    │      ▼                         │   │
│   │  │ hooks/on_stop.sh            │  │    │   ┌──────────────────────┐     │   │
│   │  │ hooks/on_notification.sh   ─┼──┼────┼──▶│ display-popup -E     │     │   │
│   │  └─────────────┬───────────────┘  │    │   │   picker.sh          │     │   │
│   │                │ state_write()    │    │   │     │ runs detect.sh │     │   │
│   │                │ state_set_name() │    │   │     │ pipes to fzf   │     │   │
│   │                ▼                  │    │   │     │ select pane    │     │   │
│   │                                   │    │   └─────┼────────────────┘     │   │
│   └───────────────────────────────────┘    │         ▼                      │   │
│                   │                        │   switch-client +              │   │
│                   │                        │   select-pane                  │   │
│                   ▼                        │                                │   │
│           ┌───────────────────────┐  ◀─────┘                                │   │
│           │  ~/.cache/tmux-claude │                                         │   │
│           │       /%1.json        │                                         │   │
│           │       /%2.json        │      shared state cache                 │   │
│           │       /%N.json        │      (atomic writes via tmp+mv)         │   │
│           │                       │                                         │   │
│           │ {                     │                                         │   │
│           │   pane_id, state,     │                                         │   │
│           │   ts, name, prompt,   │                                         │   │
│           │   cwd, branch, attn   │                                         │   │
│           │ }                     │                                         │   │
│           └───────────────────────┘                                         │   │
│                                                                             │   │
└─────────────────────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────────────────────┐
│ DETECTION ENGINE (the clever bit)                                               │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│   detect.sh / status_line.sh  ──▶  lib/panes.sh::find_claude_panes()            │
│                                                                                 │
│   ┌────────────────────────────────────────────────────────────────────────┐    │
│   │  ONE awk invocation joins two snapshots:                               │    │
│   │                                                                        │    │
│   │  ① tmux list-panes -a -F '#{pane_id}:#{pane_pid}:#{pane_current_path}' │    │
│   │  ② ps -axo pid=,ppid=,comm=,args=  (entire process table)              │    │
│   │                                                                        │    │
│   │   ┌─────────────────┐         ┌─────────────────────────────┐          │    │
│   │   │ panes table     │         │ ppid lookup                 │          │    │
│   │   │ pane_id│pid│cwd │         │ pid → ppid, is_claude flag  │          │    │
│   │   └────────┬────────┘         └─────────────┬───────────────┘          │    │
│   │            │                                │                          │    │
│   │            └────────────┬───────────────────┘                          │    │
│   │                         ▼                                              │    │
│   │       For each is_claude pid: walk parent chain.                       │    │
│   │       First ancestor that matches a pane_pid wins.                     │    │
│   │       → record pane_id ↔ claude_pid mapping.                           │    │
│   │                                                                        │    │
│   │   Output: pane_id │ pane_pid │ cwd │ claude_pid                        │    │
│   └────────────────────────────────────────────────────────────────────────┘    │
│                                                                                 │
│   detect.sh then per-pane:                                                      │
│     • git branch from cwd                                                       │
│     • state, name, prompt, ts ← state file (single jq call)                     │
│     • live -n / --name parse from `ps -p $claude_pid -o args=`                  │
│     • emit TSV row: pane_id│pid│cwd│state│branch│task│age                       │
│     • stale cleanup: delete state files for vanished panes                      │
│                                                                                 │
└─────────────────────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────────────────────┐
│ NAME RESOLUTION (cascading)                                                     │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                 │
│   Priority 1   SessionStart hook fires on `claude` startup                      │
│                  • Reads `session_id` from hook stdin payload                   │
│                  • Polls ~/.claude/projects/<proj>/<sid>.jsonl until non-empty  │
│                  • Extracts customTitle (-n flag) or slug (auto-generated)      │
│                  • state_set_name() → state file                                │
│                                                                                 │
│   Priority 2   UserPromptSubmit hook (same logic, fires per prompt)             │
│                  • Backs up SessionStart in case it missed                      │
│                                                                                 │
│   Priority 3   detect.sh live `-n` parse from process args                      │
│                  • For sessions that were running before hooks were installed   │
│                  • Only catches explicit `-n`; auto-slug needs the hook         │
│                                                                                 │
│   Fallback     state file's stored `prompt` field (UserPromptSubmit's payload)  │
│                                                                                 │
└─────────────────────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────────────────────┐
│ PROCESS DEPENDENCIES                                                            │
├─────────────────────────────────────────────────────────────────────────────────┤
│   Required: tmux ≥ 3.0, jq, fzf, awk, ps, git, sh (POSIX)                       │
│   No daemons, no background processes. All work happens on:                     │
│     • tmux status-interval ticks (status_line.sh, ~5s)                          │
│     • keybind press (picker.sh → detect.sh)                                     │
│     • Claude lifecycle events (hooks)                                           │
└─────────────────────────────────────────────────────────────────────────────────┘
```

## Design notes

The two-layer split is the key design choice: **claude-side hooks write state,
tmux-side scripts read state, neither knows about the other directly** — they
are decoupled through the `~/.cache/tmux-claude/%N.json` files. That is why the
picker still shows panes when claude is idle (no hook running) and why
`detect.sh` can clean up stale state for vanished panes without coordination.
