#!/bin/sh
# Claude Code PermissionRequest hook — claude is asking for tool permission.

[ -z "$TMUX_PANE" ] && exit 0

HOOK_DIR=$(dirname "$0")
# shellcheck disable=SC1091
. "$HOOK_DIR/../lib/state.sh" 2>/dev/null || exit 0

state_set_state "$TMUX_PANE" "waiting" 2>/dev/null || true
tmux set-option -t "$TMUX_PANE" @claude_done 1 2>/dev/null || true

exit 0
