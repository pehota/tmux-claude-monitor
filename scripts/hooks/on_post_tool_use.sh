#!/bin/sh
# Claude Code PostToolUse hook — tool succeeded, claude is generating again.

[ -z "$TMUX_PANE" ] && exit 0

HOOK_DIR=$(dirname "$0")
# shellcheck disable=SC1091
. "$HOOK_DIR/../lib/state.sh" 2>/dev/null || exit 0

state_set_state "$TMUX_PANE" "working" 2>/dev/null || true
# Do NOT clear attn here: a Notification or AskUserQuestion sets attn=1, and
# Claude almost always runs another tool immediately after, which would wipe
# the flag before tmux's status poll (default 5s) ever displays it. attn is
# cleared by UserPromptSubmit (state_write rebuilds JSON without attn), which
# is the correct "user has engaged" signal.

exit 0
