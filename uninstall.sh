#!/bin/sh
# uninstall.sh - Full uninstall for tmux-claude-monitor.
# Removes Claude hooks, runtime state, and the tmux symlink (if present).
# Prints manual steps the user must perform in ~/.tmux.conf.
set -eu

PLUGIN_DIR=$(cd "$(dirname "$0")" && pwd)
CACHE_DIR="$HOME/.cache/tmux-claude"
TPM_LINK="$HOME/.tmux/plugins/tmux-claude-monitor"
SETTINGS="$HOME/.claude/settings.json"
BACKUP="$SETTINGS.bak.tmux-claude"

KEEP_BACKUP=1
PURGE_CACHE=1
RESTORE_BACKUP=0

for arg in "$@"; do
    case "$arg" in
        --restore-backup) RESTORE_BACKUP=1 ;;
        --keep-cache)     PURGE_CACHE=0 ;;
        --remove-backup)  KEEP_BACKUP=0 ;;
        -h|--help)
            cat <<EOF
Usage: $0 [options]

  --restore-backup   Restore $BACKUP over settings.json (instead of surgical removal).
  --keep-cache       Keep ~/.cache/tmux-claude state files.
  --remove-backup    Delete the settings.json backup after uninstall.
  -h, --help         Show this help.
EOF
            exit 0
            ;;
        *) echo "unknown option: $arg" >&2; exit 2 ;;
    esac
done

echo "==> tmux-claude-monitor uninstall"

# 1. Claude settings.json
if [ "$RESTORE_BACKUP" -eq 1 ]; then
    if [ -f "$BACKUP" ]; then
        cp "$BACKUP" "$SETTINGS"
        echo "   restored $SETTINGS from $BACKUP"
    else
        echo "   no backup at $BACKUP; nothing to restore" >&2
    fi
else
    if [ -x "$PLUGIN_DIR/scripts/uninstall_hooks.sh" ]; then
        "$PLUGIN_DIR/scripts/uninstall_hooks.sh"
    else
        echo "   warning: scripts/uninstall_hooks.sh missing or not executable" >&2
    fi
fi

# 2. Runtime state
if [ "$PURGE_CACHE" -eq 1 ] && [ -d "$CACHE_DIR" ]; then
    rm -rf "$CACHE_DIR"
    echo "   removed runtime cache: $CACHE_DIR"
fi

# 3. TPM symlink (only if it's a symlink — never touch a real checkout there)
if [ -L "$TPM_LINK" ]; then
    rm "$TPM_LINK"
    echo "   removed TPM symlink: $TPM_LINK"
elif [ -d "$TPM_LINK" ]; then
    echo "   note: $TPM_LINK is a real directory (TPM clone), not a symlink — leaving it alone."
    echo "         remove it manually with: rm -rf '$TPM_LINK'"
fi

# 4. Backup cleanup
if [ "$KEEP_BACKUP" -eq 0 ] && [ -f "$BACKUP" ]; then
    rm "$BACKUP"
    echo "   removed backup: $BACKUP"
fi

# 5. Manual reminders
cat <<EOF

==> Manual steps remaining (cannot be automated safely):
   1. Remove from ~/.tmux.conf:
        - any  run-shell '.../claude-monitor.tmux'  line
        - any  set -g @plugin 'tmux-claude-monitor'  line
        - the  #{@claude_status}  reference from status-right
   2. Reload tmux config:
        tmux source-file ~/.tmux.conf

Done.
EOF
