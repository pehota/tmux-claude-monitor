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

# One ps eww call for all pids → pid→session_id map in a temp file

# One ps call captures args for all claude pids (used for -n name parsing)
_all_pids="$(awk -F'\t' 'NF>=4{printf "%s,",$4}' "$panes_tmp" | sed 's/,$//')"
_ps_args_snap=""
if [ -n "$_all_pids" ]; then
    _ps_args_snap="$(ps -p "$_all_pids" -o pid=,args= 2>/dev/null \
        | awk '{pid=$1; $1=""; sub(/^ /,""); print pid"\t"$0}')"
fi

# session_name_for_pid(pid, cwd)
# Only resolves explicit `claude -n <name>` from process args.
# Auto-generated slugs are written to the state file by the SessionStart hook;
# we don't try to resolve them here because there's no reliable way to map a
# running pid to its session jsonl without trusting an env var that can be
# inherited (CLAUDE_CODE_SESSION_ID).
session_name_for_pid() {
    _snp_pid="$1"
    _pargs="$(printf '%s\n' "$_ps_args_snap" | awk -F'\t' -v p="$_snp_pid" '$1==p{print $2; exit}')"
    case "$_pargs" in
        *" -n "*|*" --name "*)
            _sname="$(printf '%s' "$_pargs" | sed -E 's/.*[[:space:]](-n|--name)[[:space:]]+([^ ]+).*/\2/')"
            [ -n "$_sname" ] && [ "$_sname" != "$_pargs" ] && printf '%s' "$_sname"
            ;;
    esac
}

while IFS="	" read -r pane_id pid cwd claude_pid; do
    [ -n "$pane_id" ] || continue

    branch=""
    if [ -n "$cwd" ] && [ -d "$cwd" ]; then
        branch="$(git -C "$cwd" rev-parse --abbrev-ref HEAD 2>/dev/null)"
    fi

    json="$(state_read "$pane_id")"
    if [ -n "$json" ]; then
        _f="$(printf '%s' "$json" | jq -r \
            '[(.state//"unknown"), (if (.name//"")!="" then .name else (.prompt//"" | gsub("[\\n\\r\\t]";" ") | .[0:60]) end), ((.ts//0)|tostring)]|join("\t")' \
            2>/dev/null)"
        state="${_f%%	*}"; _f="${_f#*	}"
        task="${_f%%	*}"; ts="${_f#*	}"
    else
        state="unknown"; task=""; ts=0
    fi

    [ -n "$state" ] || state="unknown"

    # Always read the live session name from the process env — it changes when
    # a new session starts in the same pane, so the cached state value can't be trusted.
    _live_name="$(session_name_for_pid "${claude_pid:-$pid}" "$cwd")"
    if [ -n "$_live_name" ]; then
        task="$_live_name"
        state_set_name "$pane_id" "$_live_name" 2>/dev/null || true
    fi

    if [ -n "$ts" ] && [ "$ts" -gt 0 ] 2>/dev/null; then
        age=$((now - ts))
    else
        age=0
    fi

    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$pane_id" "$pid" "$cwd" "$state" "$branch" "$task" "$age"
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
