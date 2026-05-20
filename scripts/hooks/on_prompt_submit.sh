#!/bin/sh
# Claude Code UserPromptSubmit hook: mark pane as working.

[ -z "$TMUX_PANE" ] && exit 0

HOOK_DIR=$(dirname "$0")
# shellcheck disable=SC1091
. "$HOOK_DIR/../lib/state.sh" 2>/dev/null || exit 0

payload=$(cat 2>/dev/null || true)

prompt=$(printf '%s' "$payload" | jq -r '.prompt // ""' 2>/dev/null | cut -c1-200)
cwd=$(printf '%s' "$payload" | jq -r '.cwd // ""' 2>/dev/null)
[ -z "$cwd" ] && cwd="$PWD"
branch=$(git -C "$cwd" rev-parse --abbrev-ref HEAD 2>/dev/null || true)

state_write "$TMUX_PANE" "working" "$prompt" "$cwd" "$branch" 2>/dev/null || true

# Capture session name. Prefer session_id from the payload over env var
# because env vars can be inherited and stale across sessions.
session_id=$(printf '%s' "$payload" | jq -r '.session_id // ""' 2>/dev/null)
[ -z "$session_id" ] && session_id="$CLAUDE_CODE_SESSION_ID"

if [ -n "$session_id" ]; then
    _proj="$(printf '%s' "$cwd" | tr '/' '-')"
    _jsonl="$HOME/.claude/projects/${_proj}/${session_id}.jsonl"
    _name="$(awk -F'"customTitle":"' '/"customTitle":/{split($2,a,"\""); print a[1]; exit}' "$_jsonl" 2>/dev/null || true)"
    [ -z "$_name" ] && _name="$(awk -F'"slug":"' '/"slug":/{split($2,a,"\""); print a[1]; exit}' "$_jsonl" 2>/dev/null || true)"
    [ -n "$_name" ] && state_set_name "$TMUX_PANE" "$_name" 2>/dev/null || true
fi

exit 0
