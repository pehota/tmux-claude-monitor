#!/bin/sh
# Claude Code SessionStart hook: capture session name immediately on start.

[ -z "$TMUX_PANE" ] && exit 0

HOOK_DIR=$(dirname "$0")
. "$HOOK_DIR/../lib/state.sh" 2>/dev/null || exit 0

cwd="${PWD}"
branch=$(git -C "$cwd" rev-parse --abbrev-ref HEAD 2>/dev/null || true)

# Write initial working state
state_write "$TMUX_PANE" "idle" "" "$cwd" "$branch" 2>/dev/null || true

# Capture session name from customTitle (--name flag) or slug
if [ -n "$CLAUDE_CODE_SESSION_ID" ]; then
    _proj="$(printf '%s' "$cwd" | tr '/' '-')"
    _jsonl="$HOME/.claude/projects/${_proj}/${CLAUDE_CODE_SESSION_ID}.jsonl"
    # Wait briefly for claude to write the jsonl entry (it may not exist yet)
    _attempts=0
    while [ ! -f "$_jsonl" ] && [ "$_attempts" -lt 5 ]; do
        sleep 0.2
        _attempts=$((_attempts + 1))
    done
    if [ -f "$_jsonl" ]; then
        _name="$(awk -F'"customTitle":"' '/"customTitle":/{split($2,a,"\""); print a[1]; exit}' "$_jsonl" 2>/dev/null || true)"
        [ -z "$_name" ] && _name="$(awk -F'"slug":"' '/"slug":/{split($2,a,"\""); print a[1]; exit}' "$_jsonl" 2>/dev/null || true)"
        [ -n "$_name" ] && state_set_name "$TMUX_PANE" "$_name" 2>/dev/null || true
    fi
fi

exit 0
