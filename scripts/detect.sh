#!/usr/bin/env sh
# detect.sh - Emit TSV of active claude panes and clean stale state files.
#
# Output columns (TAB-separated):
#   pane_id  pid  cwd  state  branch  task  age

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$SCRIPT_DIR/lib/panes.sh"
. "$SCRIPT_DIR/lib/state.sh"

now="$(date +%s)"

panes_tmp="${TMPDIR:-/tmp}/tmux-claude-detect.$$"
trap 'rm -f "$panes_tmp"' EXIT INT HUP TERM

find_claude_panes > "$panes_tmp"

while IFS="	" read -r pane_id pid cwd; do
    [ -n "$pane_id" ] || continue

    branch=""
    if [ -n "$cwd" ] && [ -d "$cwd" ]; then
        branch="$(git -C "$cwd" rev-parse --abbrev-ref HEAD 2>/dev/null)"
    fi

    json="$(state_read "$pane_id")"
    if [ -n "$json" ]; then
        # Single jq call: tab-separated state, prompt (≤60 chars), ts
        _f="$(printf '%s' "$json" | jq -r \
            '[(.state//"unknown"), (if (.name//"")!="" then .name else (.prompt//""| .[0:60]) end), ((.ts//0)|tostring)]|join("\t")' \
            2>/dev/null)"
        state="${_f%%	*}"; _f="${_f#*	}"
        prompt="${_f%%	*}"; ts="${_f#*	}"
    else
        state="unknown"; prompt=""; ts=0
    fi

    [ -n "$state" ] || state="unknown"

    if [ -n "$ts" ] && [ "$ts" -gt 0 ] 2>/dev/null; then
        age=$((now - ts))
    else
        age=0
    fi

    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$pane_id" "$pid" "$cwd" "$state" "$branch" "$prompt" "$age"
done < "$panes_tmp"

# Stale cleanup
all_panes="$(tmux list-panes -a -F '#{pane_id}' 2>/dev/null)"
dir="$(state_dir)"
if [ -d "$dir" ]; then
    for f in "$dir"/*.json; do
        [ -f "$f" ] || continue
        base="${f##*/}"; pid_key="${base%.json}"
        case "$pid_key" in '%'*) ;; *) continue ;; esac
        found=0
        for p in $all_panes; do
            [ "$p" = "$pid_key" ] && { found=1; break; }
        done
        [ "$found" -eq 0 ] && state_delete "$pid_key"
    done
fi
