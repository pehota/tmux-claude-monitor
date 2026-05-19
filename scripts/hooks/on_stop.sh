#!/bin/sh
# Claude Code Stop hook: mark pane idle and ring bell.

[ -z "$TMUX_PANE" ] && exit 0

HOOK_DIR=$(dirname "$0")
# shellcheck disable=SC1091
. "$HOOK_DIR/../lib/state.sh" 2>/dev/null || exit 0

# Preserve prior prompt/cwd/branch for picker display.
prior=$(state_read "$TMUX_PANE" 2>/dev/null || true)
prompt=$(printf '%s' "$prior" | jq -r '.prompt // ""' 2>/dev/null)
cwd=$(printf '%s' "$prior" | jq -r '.cwd // ""' 2>/dev/null)
[ -z "$cwd" ] && cwd="$PWD"
branch=$(printf '%s' "$prior" | jq -r '.branch // ""' 2>/dev/null)
[ -z "$branch" ] && branch=$(git -C "$cwd" rev-parse --abbrev-ref HEAD 2>/dev/null || true)

state_write "$TMUX_PANE" "idle" "$prompt" "$cwd" "$branch" 2>/dev/null || true

tmux set-option -t "$TMUX_PANE" @claude_done 1 2>/dev/null || true
tmux display-message -d 0 "claude done in $TMUX_PANE" 2>/dev/null || true

# Audible bell
printf '\a' >/dev/tty 2>/dev/null || true

exit 0
