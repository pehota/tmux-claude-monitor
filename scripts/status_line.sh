#!/usr/bin/env sh
# status_line.sh - Compact tmux status-right indicator for claude panes.
#
# Output: "<nf-icon> <total> (<attn>!)" or "" if no claude panes.
# Optimised for speed: avoids subshells in the hot loop where possible.

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$SCRIPT_DIR/lib/panes.sh"
. "$SCRIPT_DIR/lib/state.sh"

total=0
attn=0
cache_dir="$HOME/.cache/tmux-claude"

# Enumerate claude panes once.
panes="$(find_claude_panes 2>/dev/null)"
[ -n "$panes" ] || { printf '' ; exit 0; }

# Iterate. Use heredoc-style while to keep counters in this shell.
IFS_BAK="$IFS"
IFS='
'
for line in $panes; do
    pane_id="${line%%	*}"
    [ -n "$pane_id" ] || continue
    total=$((total + 1))

    # Read state field directly from the JSON file (fast: one jq call).
    state=""
    f="$cache_dir/$pane_id.json"
    if [ -f "$f" ]; then
        state="$(jq -r '.state // ""' "$f" 2>/dev/null)"
    fi

    if [ "$state" = "idle" ] || [ "$state" = "waiting" ]; then
        done_flag="$(tmux show-options -t "$pane_id" -v @claude_done 2>/dev/null)"
        if [ -n "$done_flag" ]; then
            attn=$((attn + 1))
        fi
    fi
done
IFS="$IFS_BAK"

if [ "$total" -eq 0 ]; then
    printf ''
    exit 0
fi

if [ "$attn" -gt 0 ]; then
    printf '󰚩 %d (%d!)' "$total" "$attn"
else
    printf '󰚩 %d' "$total"
fi
