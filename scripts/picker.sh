#!/usr/bin/env sh
# picker.sh - fzf popup to switch to a claude pane.

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

if ! command -v fzf >/dev/null 2>&1; then
    printf 'picker.sh: fzf is not installed. Install it (e.g. `brew install fzf`) and try again.\n' >&2
    exit 1
fi

# Format an age (seconds) as a short "Xs ago" / "Xm ago" / "Xh ago" / "Xd ago".
fmt_age() {
    a="$1"
    [ -n "$a" ] || { printf '?'; return; }
    if [ "$a" -lt 60 ] 2>/dev/null; then
        printf '%ds ago' "$a"
    elif [ "$a" -lt 3600 ] 2>/dev/null; then
        printf '%dm ago' "$((a / 60))"
    elif [ "$a" -lt 86400 ] 2>/dev/null; then
        printf '%dh ago' "$((a / 3600))"
    else
        printf '%dd ago' "$((a / 86400))"
    fi
}

# Build display lines. Hidden first column = pane_id; visible columns follow,
# separated by " · ". fzf splits on TAB so we put pane_id then a TAB.
rows="$("$SCRIPT_DIR/detect.sh" 2>/dev/null)"

if [ -z "$rows" ]; then
    printf 'No active claude panes.\n'
    printf 'Press any key to close...'
    # shellcheck disable=SC2034
    read -r _dummy
    exit 0
fi

display="$(printf '%s\n' "$rows" | while IFS="	" read -r pane_id pid cwd state branch task age; do
    base="${cwd##*/}"
    age_str="$(fmt_age "$age")"
    printf '%s\t%s · %s · %s · %s · %s\n' \
        "$pane_id" "$state" "${branch:-—}" "${base:-—}" "${task:-—}" "$age_str"
done)"

selection="$(printf '%s\n' "$display" | fzf \
    --with-nth=2.. \
    --delimiter='	' \
    --prompt='claude pane > ' \
    --header='state · branch · dir · task · age')"

[ -n "$selection" ] || exit 0

pane_id="${selection%%	*}"
[ -n "$pane_id" ] || exit 0

tmux switch-client -t "$pane_id" 2>/dev/null
tmux select-pane -t "$pane_id" 2>/dev/null
tmux set-option -t "$pane_id" -u @claude_done 2>/dev/null
