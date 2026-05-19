#!/bin/sh
# Claude Code Notification hook: claude needs user attention.

[ -z "$TMUX_PANE" ] && exit 0

HOOK_DIR=$(dirname "$0")
# shellcheck disable=SC1091
. "$HOOK_DIR/../lib/state.sh" 2>/dev/null || exit 0

payload=$(cat 2>/dev/null || true)
message=$(printf '%s' "$payload" | jq -r '.message // ""' 2>/dev/null | cut -c1-200)

# Preserve prior context.
prior=$(state_read "$TMUX_PANE" 2>/dev/null || true)
prompt=$(printf '%s' "$prior" | jq -r '.prompt // ""' 2>/dev/null)
cwd=$(printf '%s' "$prior" | jq -r '.cwd // ""' 2>/dev/null)
[ -z "$cwd" ] && cwd="$PWD"
branch=$(printf '%s' "$prior" | jq -r '.branch // ""' 2>/dev/null)

state_write "$TMUX_PANE" "waiting" "${message:-$prompt}" "$cwd" "$branch" 2>/dev/null || true

tmux set-option -t "$TMUX_PANE" @claude_done 1 2>/dev/null || true
tmux display-message -d 0 "claude needs input in $TMUX_PANE: $message" 2>/dev/null || true

if command -v osascript >/dev/null 2>&1; then
    safe_msg=$(printf '%s' "$message" | sed 's/"/\\"/g')
    osascript -e "display notification \"$safe_msg\" with title \"Claude Code\" sound name \"Ping\"" >/dev/null 2>&1 || true
fi

exit 0
