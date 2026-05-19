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
ps_env_tmp="${TMPDIR:-/tmp}/tmux-claude-psenv.$$"
trap 'rm -f "$panes_tmp" "$ps_env_tmp"' EXIT INT HUP TERM

# Use claude_pid (col 4) not pane_pid (col 2) — CLAUDE_CODE_SESSION_ID is on the claude process
_all_pids="$(awk -F'\t' 'NF>=4{printf "%s,",$4}' "$panes_tmp" | sed 's/,$//')"
_ps_args_snap=""
if [ -n "$_all_pids" ]; then
    _ps_raw="$(ps eww -p "$_all_pids" -o pid=,args= 2>/dev/null)"
    # pid→session_id map
    printf '%s\n' "$_ps_raw" \
        | awk '{pid=$1; for(i=2;i<=NF;i++) if(index($i,"CLAUDE_CODE_SESSION_ID=")>0){split($i,a,"="); print pid"\t"a[2]; break}}' \
        > "$ps_env_tmp"
    # pid→args map (for -n flag parsing)
    _ps_args_snap="$(printf '%s\n' "$_ps_raw" | awk '{pid=$1; $1=""; sub(/^ /,""); print pid"\t"$0}')"
fi

# session_name_for_pid(pid, cwd)
# 1. Try reading -n flag directly from process args (most reliable).
# 2. Fall back to CLAUDE_CODE_SESSION_ID env → customTitle in jsonl.
session_name_for_pid() {
    _snp_pid="$1"; _snp_cwd="$2"

    # Direct args parse: "claude -n <name>" or "claude --name <name>"
    _args="$(awk -F'\t' -v p="$_snp_pid" '$1==p{print $2; exit}' "$ps_env_tmp" 2>/dev/null)"
    # ps_env_tmp only has session IDs; get args separately from ps snapshot
    _pargs="$(printf '%s\n' "$_ps_args_snap" | awk -v p="$_snp_pid" '$1==p{$1=""; sub(/^ /,""); print; exit}')"
    case "$_pargs" in
        *" -n "*|*" --name "*)
            _sname="$(printf '%s' "$_pargs" | sed 's/.*[[:space:]]-n[[:space:]]\([^ ]*\).*/\1/' 2>/dev/null)"
            [ -n "$_sname" ] && [ "$_sname" != "$_pargs" ] && { printf '%s' "$_sname"; return 0; }
            ;;
    esac

    # Fallback: session ID → jsonl customTitle
    _session_id="$(awk -F'\t' -v p="$_snp_pid" '$1==p{print $2; exit}' "$ps_env_tmp" 2>/dev/null)"
    [ -n "$_session_id" ] || return 0
    _proj="$(printf '%s' "$_snp_cwd" | tr '/' '-')"
    _jsonl="$HOME/.claude/projects/${_proj}/${_session_id}.jsonl"
    [ -f "$_jsonl" ] || return 0
    _sname="$(awk -F'"customTitle":"' '/"customTitle":/{split($2,a,"\""); print a[1]; exit}' "$_jsonl" 2>/dev/null)"
    [ -z "$_sname" ] && _sname="$(awk -F'"slug":"' '/"slug":/{split($2,a,"\""); print a[1]; exit}' "$_jsonl" 2>/dev/null)"
    printf '%s' "$_sname"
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
            '[(.state//"unknown"), (if (.name//"")!="" then .name else (.prompt//""| .[0:60]) end), ((.ts//0)|tostring)]|join("\t")' \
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
