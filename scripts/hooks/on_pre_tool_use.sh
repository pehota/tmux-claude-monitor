#!/bin/sh
# Claude Code PreToolUse hook — fires before any tool. We only react to tools
# that block on user interaction (currently: AskUserQuestion). Add more tool
# names here if the model gains other interactive tools.

[ -z "$TMUX_PANE" ] && exit 0

HOOK_DIR=$(dirname "$0")
# shellcheck disable=SC1091
. "$HOOK_DIR/../lib/state.sh" 2>/dev/null || exit 0

payload=$(cat 2>/dev/null || true)
tool=$(printf '%s' "$payload" | jq -r '.tool_name // ""' 2>/dev/null)

case "$tool" in
    AskUserQuestion)
        state_set_state "$TMUX_PANE" "waiting" 2>/dev/null || true
        tmux set-option -t "$TMUX_PANE" @claude_done 1 2>/dev/null || true
        ;;
esac

exit 0
