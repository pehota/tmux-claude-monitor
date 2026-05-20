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

    # Read state + attn from the JSON file (single jq call). This is the same
    # source of truth picker.sh uses, so the icon can't drift out of sync.
    f="$cache_dir/$pane_id.json"
    attn_flag=""
    if [ -f "$f" ]; then
        attn_flag="$(jq -r '(if (.attn // false) then "1" else "" end)' "$f" 2>/dev/null)"
    fi
    [ -n "$attn_flag" ] && attn=$((attn + 1))
done
IFS="$IFS_BAK"

if [ "$total" -eq 0 ]; then
    printf ''
    exit 0
fi

if [ "$attn" -gt 0 ]; then
    printf '#[fg=red,bold]󰂞 %d (%d!)#[default]' "$total" "$attn"
else
    printf '󰚩 %d' "$total"
fi
