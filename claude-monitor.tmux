#!/usr/bin/env sh
# claude-monitor.tmux - TPM plugin entry point for tmux-claude-monitor
# This file is loaded by TPM when user adds:
#   set -g @plugin 'user/tmux-claude-monitor'

# Plugin directory
PLUGIN_DIR="$(cd "$(dirname "$0")" && pwd)"
CURRENT_DIR="$PLUGIN_DIR"

# Initialize cache directory
mkdir -p ~/.cache/tmux-claude

# Set default option for keybind
if [ -z "$(tmux show-option -gv @claude-monitor-key 2>/dev/null)" ]; then
  tmux set-option -g @claude-monitor-key 'C'
fi

# Set default status-interval only if user hasn't configured it
if [ -z "$(tmux show-option -gv status-interval 2>/dev/null)" ]; then
  tmux set-option -g status-interval 5
fi

# Wire up status format variable. Users can include #{@claude_status} in status-right.
tmux set-option -g @claude_status "#(${CURRENT_DIR}/scripts/status_line.sh)"

# Bind the keybind (prefix table) to open the picker.
MONITOR_KEY="$(tmux show-option -gv @claude-monitor-key)"
tmux bind-key -N "Open Claude monitor picker" "$MONITOR_KEY" \
  "display-popup -E -w 80% -h 60% '$PLUGIN_DIR/scripts/picker.sh'"

# First-run hook installation. Touch a marker file after a successful install
# so we don't re-run on every tmux reload. The uninstaller deletes this marker.
INSTALL_MARKER="$HOME/.cache/tmux-claude/.installed"
if [ ! -f "$INSTALL_MARKER" ] && [ -x "$PLUGIN_DIR/scripts/install_hooks.sh" ]; then
    LOG="$HOME/.cache/tmux-claude/install.log"
    if "$PLUGIN_DIR/scripts/install_hooks.sh" >"$LOG" 2>&1; then
        touch "$INSTALL_MARKER"
        tmux display-message -d 2000 "tmux-claude-monitor: hooks installed (~/.claude/settings.json)"
    else
        tmux display-message -d 4000 "tmux-claude-monitor: hook install FAILED — see $LOG"
    fi
fi
