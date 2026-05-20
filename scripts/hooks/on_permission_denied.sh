#!/bin/sh
# Claude Code PermissionDenied hook — user denied a tool permission.
# Optimistically set idle; if claude continues with another tool, the tool
# hooks will update the state.

[ -z "$TMUX_PANE" ] && exit 0

HOOK_DIR=$(dirname "$0")
# shellcheck disable=SC1091
. "$HOOK_DIR/../lib/state.sh" 2>/dev/null || exit 0

state_set_state "$TMUX_PANE" "idle" 2>/dev/null || true
state_set_attn "$TMUX_PANE" 0 2>/dev/null || true

exit 0
