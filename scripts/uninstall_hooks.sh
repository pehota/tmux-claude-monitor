#!/bin/sh
# uninstall_hooks.sh - Remove tmux-claude-monitor hooks from ~/.claude/settings.json
set -eu

settings_file="$HOME/.claude/settings.json"

if ! command -v jq >/dev/null 2>&1; then
    echo "error: jq is required but not found in PATH" >&2
    exit 1
fi

if [ ! -f "$settings_file" ]; then
    echo "no settings file at $settings_file; nothing to uninstall"
    exit 0
fi

removed_before=$(jq '[
    (.hooks.UserPromptSubmit // []),
    (.hooks.Stop             // []),
    (.hooks.Notification     // [])
] | add // [] | map(select(."tmux-claude-monitor" == true)) | length' "$settings_file")

tmp="$settings_file.new"
jq '
    if .hooks then
        .hooks |= (
            (if .SessionStart        then .SessionStart        |= map(select(."tmux-claude-monitor" != true)) else . end)
            | (if .UserPromptSubmit    then .UserPromptSubmit    |= map(select(."tmux-claude-monitor" != true)) else . end)
            | (if .Stop                then .Stop                |= map(select(."tmux-claude-monitor" != true)) else . end)
            | (if .Notification        then .Notification        |= map(select(."tmux-claude-monitor" != true)) else . end)
            | (if .PreToolUse          then .PreToolUse          |= map(select(."tmux-claude-monitor" != true)) else . end)
            | (if .PostToolUse         then .PostToolUse         |= map(select(."tmux-claude-monitor" != true)) else . end)
            | (if .PostToolUseFailure  then .PostToolUseFailure  |= map(select(."tmux-claude-monitor" != true)) else . end)
            | (if .PermissionRequest   then .PermissionRequest   |= map(select(."tmux-claude-monitor" != true)) else . end)
            | (if .PermissionDenied    then .PermissionDenied    |= map(select(."tmux-claude-monitor" != true)) else . end)
            | (if .Elicitation         then .Elicitation         |= map(select(."tmux-claude-monitor" != true)) else . end)
            | (if .ElicitationResult   then .ElicitationResult   |= map(select(."tmux-claude-monitor" != true)) else . end)
        )
    else . end
' "$settings_file" > "$tmp"
mv "$tmp" "$settings_file"

echo "removed $removed_before tmux-claude-monitor hook entries from $settings_file"

# Remove the auto-install marker so the plugin's .tmux entry can re-run the
# installer next time tmux loads (e.g. if the user re-enables the plugin).
rm -f "$HOME/.cache/tmux-claude/.installed"
