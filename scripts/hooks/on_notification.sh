#!/bin/sh
# Claude Code Notification hook — passive notifications (e.g. "are you still
# there?" idle reminders). State changes are handled by the more specific
# PermissionRequest / PreToolUse hooks; here we only raise the attention flag.

[ -z "$TMUX_PANE" ] && exit 0

HOOK_DIR=$(dirname "$0")
# shellcheck disable=SC1091
. "$HOOK_DIR/../lib/state.sh" 2>/dev/null || exit 0

payload=$(cat 2>/dev/null || true)
message=$(printf '%s' "$payload" | jq -r '.message // ""' 2>/dev/null | cut -c1-200)

tmux set-option -t "$TMUX_PANE" @claude_done 1 2>/dev/null || true
tmux display-message -d 0 "claude: $message" 2>/dev/null || true

if command -v osascript >/dev/null 2>&1; then
    safe_msg=$(printf '%s' "$message" | sed 's/"/\\"/g')
    osascript -e "display notification \"$safe_msg\" with title \"Claude Code\" sound name \"Ping\"" >/dev/null 2>&1 || true
fi

exit 0
