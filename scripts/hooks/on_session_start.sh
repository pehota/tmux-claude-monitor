#!/bin/sh
# Claude Code SessionStart hook: capture session name immediately on start.

[ -z "$TMUX_PANE" ] && exit 0

HOOK_DIR=$(dirname "$0")
. "$HOOK_DIR/../lib/state.sh" 2>/dev/null || exit 0

# Read hook payload (may contain session_id and cwd)
payload=$(cat 2>/dev/null || true)

cwd=$(printf '%s' "$payload" | jq -r '.cwd // ""' 2>/dev/null)
[ -z "$cwd" ] && cwd="$PWD"

session_id=$(printf '%s' "$payload" | jq -r '.session_id // ""' 2>/dev/null)
[ -z "$session_id" ] && session_id="$CLAUDE_CODE_SESSION_ID"

branch=$(git -C "$cwd" rev-parse --abbrev-ref HEAD 2>/dev/null || true)

state_write "$TMUX_PANE" "idle" "" "$cwd" "$branch" 2>/dev/null || true

if [ -n "$session_id" ]; then
    _proj="$(printf '%s' "$cwd" | tr '/' '-')"
    _jsonl="$HOME/.claude/projects/${_proj}/${session_id}.jsonl"
    # The jsonl may not exist for a few hundred ms after session start
    _attempts=0
    while [ ! -s "$_jsonl" ] && [ "$_attempts" -lt 10 ]; do
        sleep 0.2
        _attempts=$((_attempts + 1))
    done
    if [ -s "$_jsonl" ]; then
        _name="$(awk -F'"customTitle":"' '/"customTitle":/{split($2,a,"\""); print a[1]; exit}' "$_jsonl" 2>/dev/null || true)"
        [ -z "$_name" ] && _name="$(awk -F'"slug":"' '/"slug":/{split($2,a,"\""); print a[1]; exit}' "$_jsonl" 2>/dev/null || true)"
        [ -n "$_name" ] && state_set_name "$TMUX_PANE" "$_name" 2>/dev/null || true
    fi
fi

exit 0
