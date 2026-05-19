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

# Capture Claude session slug as display name (once per session).
if [ -n "$CLAUDE_CODE_SESSION_ID" ]; then
    _proj="$(printf '%s' "$cwd" | tr '/' '-')"
    _jsonl="$HOME/.claude/projects/${_proj}/${CLAUDE_CODE_SESSION_ID}.jsonl"
    # Use awk (not grep) to avoid ripgrep alias mangling the output
    _name="$(awk -F'"customTitle":"' '/"customTitle":/{split($2,a,"\""); print a[1]; exit}' "$_jsonl" 2>/dev/null || true)"
    [ -z "$_name" ] && _name="$(awk -F'"slug":"' '/"slug":/{split($2,a,"\""); print a[1]; exit}' "$_jsonl" 2>/dev/null || true)"
    [ -n "$_name" ] && state_set_name "$TMUX_PANE" "$_name" 2>/dev/null || true
fi

exit 0
