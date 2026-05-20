#!/bin/sh
# Claude Code PostToolUse hook — tool succeeded, claude is generating again.

[ -z "$TMUX_PANE" ] && exit 0

HOOK_DIR=$(dirname "$0")
# shellcheck disable=SC1091
. "$HOOK_DIR/../lib/state.sh" 2>/dev/null || exit 0

state_set_state "$TMUX_PANE" "working" 2>/dev/null || true
tmux set-option -t "$TMUX_PANE" -u @claude_done 2>/dev/null || true

exit 0
