#!/bin/sh
# install_hooks.sh - Idempotently install tmux-claude-monitor hooks into ~/.claude/settings.json
set -eu

plugin_dir=$(cd "$(dirname "$0")/.." && pwd)
settings_dir="$HOME/.claude"
settings_file="$settings_dir/settings.json"
backup_file="$settings_dir/settings.json.bak.tmux-claude"

if ! command -v jq >/dev/null 2>&1; then
    echo "error: jq is required but not found in PATH" >&2
    exit 1
fi

mkdir -p "$settings_dir"

if [ ! -f "$settings_file" ]; then
    echo "creating new $settings_file"
    printf '{}\n' > "$settings_file"
fi

# Backup once per install run
cp "$settings_file" "$backup_file"
echo "backup written to $backup_file"

install_event() {
    event=$1
    script=$2
    cmd="$plugin_dir/scripts/hooks/$script"
    tmp="$settings_file.new"

    jq --arg event "$event" --arg cmd "$cmd" '
        .hooks = (.hooks // {})
        | .hooks[$event] = (
            ((.hooks[$event] // []))
            | map(select(."tmux-claude-monitor" != true))
            | . + [{"tmux-claude-monitor": true, "hooks": [{"type": "command", "command": $cmd}]}]
          )
    ' "$settings_file" > "$tmp"
    mv "$tmp" "$settings_file"
    echo "  + $event -> $cmd"
}

echo "installing hooks into $settings_file:"
install_event SessionStart         on_session_start.sh
install_event UserPromptSubmit     on_prompt_submit.sh
install_event Stop                 on_stop.sh
install_event Notification         on_notification.sh
install_event PreToolUse           on_pre_tool_use.sh
install_event PostToolUse          on_post_tool_use.sh
install_event PostToolUseFailure   on_post_tool_use_failure.sh
install_event PermissionRequest    on_permission_request.sh
install_event PermissionDenied     on_permission_denied.sh
install_event Elicitation          on_elicitation.sh
install_event ElicitationResult    on_elicitation_result.sh

echo ""
echo "summary of tmux-claude-monitor entries:"
jq '{
    SessionStart:        (.hooks.SessionStart        // [] | map(select(."tmux-claude-monitor" == true))),
    UserPromptSubmit:    (.hooks.UserPromptSubmit    // [] | map(select(."tmux-claude-monitor" == true))),
    Stop:                (.hooks.Stop                // [] | map(select(."tmux-claude-monitor" == true))),
    Notification:        (.hooks.Notification        // [] | map(select(."tmux-claude-monitor" == true))),
    PreToolUse:          (.hooks.PreToolUse          // [] | map(select(."tmux-claude-monitor" == true))),
    PostToolUse:         (.hooks.PostToolUse         // [] | map(select(."tmux-claude-monitor" == true))),
    PostToolUseFailure:  (.hooks.PostToolUseFailure  // [] | map(select(."tmux-claude-monitor" == true))),
    PermissionRequest:   (.hooks.PermissionRequest   // [] | map(select(."tmux-claude-monitor" == true))),
    PermissionDenied:    (.hooks.PermissionDenied    // [] | map(select(."tmux-claude-monitor" == true)))
}' "$settings_file"

echo "done."
