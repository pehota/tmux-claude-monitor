#!/usr/bin/env sh
# state.sh - Read/write pane state JSON files.
#
# Each tmux pane gets one JSON file at:
#   ~/.cache/tmux-claude/<pane_id>.json
#
# Fields: pane_id, state, ts, prompt, cwd, branch, name, attn.
# Sourceable: no top-level side effects, no `set -e`.

# state_dir()
# Print the cache directory path, ensuring it exists.
state_dir() {
    dir="$HOME/.cache/tmux-claude"
    [ -d "$dir" ] || mkdir -p "$dir" 2>/dev/null
    printf '%s\n' "$dir"
}

# state_path(pane_id)
# Print the JSON file path for a given pane id.
state_path() {
    pane_id="$1"
    printf '%s/%s.json\n' "$(state_dir)" "$pane_id"
}

# state_write(pane_id, state, prompt, cwd, branch)
# Atomically write JSON state for a pane. Empty args become empty strings.
# Uses jq to safely encode all string fields. ts is set to current epoch.
state_write() {
    pane_id="$1"
    state="$2"
    prompt="${3:-}"
    cwd="${4:-}"
    branch="${5:-}"

    if [ -z "$pane_id" ]; then
        echo "state_write: pane_id required" >&2
        return 1
    fi

    file="$(state_path "$pane_id")"
    tmp="${file}.tmp.$$"
    ts="$(date +%s)"

    jq -n \
        --arg pane_id "$pane_id" \
        --arg state   "$state" \
        --argjson ts  "$ts" \
        --arg prompt  "$prompt" \
        --arg cwd     "$cwd" \
        --arg branch  "$branch" \
        '{pane_id:$pane_id, state:$state, ts:$ts, prompt:$prompt, cwd:$cwd, branch:$branch}' \
        > "$tmp" 2>/dev/null || {
            rm -f "$tmp"
            return 1
        }

    mv "$tmp" "$file"
}

# state_read(pane_id)
# Print the JSON file contents. Silent if missing.
state_read() {
    pane_id="$1"
    file="$(state_path "$pane_id")"
    [ -f "$file" ] && cat "$file"
}

# state_delete(pane_id)
# Remove the JSON file for a pane.
state_delete() {
    pane_id="$1"
    file="$(state_path "$pane_id")"
    rm -f "$file"
}

# state_set_state(pane_id, new_state)
# Merge a new state value into the existing JSON, preserving other fields.
# Creates a minimal state file if none exists.
state_set_state() {
    _sss_pane="$1"
    _sss_state="$2"
    [ -n "$_sss_pane" ] && [ -n "$_sss_state" ] || return 0
    _sss_file="$(state_path "$_sss_pane")"
    _sss_tmp="${_sss_file}.tmp.$$"
    if [ -f "$_sss_file" ]; then
        jq --arg s "$_sss_state" --argjson ts "$(date +%s)" \
            '. + {state:$s, ts:$ts}' "$_sss_file" > "$_sss_tmp" 2>/dev/null \
            && mv "$_sss_tmp" "$_sss_file" || rm -f "$_sss_tmp"
    else
        jq -n --arg pane "$_sss_pane" --arg s "$_sss_state" --argjson ts "$(date +%s)" \
            '{pane_id:$pane,state:$s,ts:$ts,name:"",prompt:"",cwd:"",branch:""}' \
            > "$_sss_tmp" 2>/dev/null && mv "$_sss_tmp" "$_sss_file" || rm -f "$_sss_tmp"
    fi
}

# state_set_name(pane_id, name)
# Merge a display name into an existing state file without touching other fields.
# Creates a minimal state file if none exists yet.
state_set_name() {
    _ssn_pane="$1"
    _ssn_name="$2"
    [ -n "$_ssn_pane" ] && [ -n "$_ssn_name" ] || return 0
    _ssn_file="$(state_path "$_ssn_pane")"
    _ssn_tmp="${_ssn_file}.tmp.$$"
    if [ -f "$_ssn_file" ]; then
        jq --arg name "$_ssn_name" '. + {name: $name}' "$_ssn_file" > "$_ssn_tmp" 2>/dev/null \
            && mv "$_ssn_tmp" "$_ssn_file" || rm -f "$_ssn_tmp"
    else
        jq -n --arg pane "$_ssn_pane" --arg name "$_ssn_name" --argjson ts "$(date +%s)" \
            '{pane_id:$pane,state:"idle",ts:$ts,name:$name,prompt:"",cwd:"",branch:""}' \
            > "$_ssn_tmp" 2>/dev/null && mv "$_ssn_tmp" "$_ssn_file" || rm -f "$_ssn_tmp"
    fi
}

# state_set_attn(pane_id, 0|1)
# Merge an "attn" boolean into the existing JSON, preserving other fields.
# Single source of truth for "this pane needs the user's attention" — read by
# both status_line.sh and picker.sh. Replaces the old @claude_done tmux option.
state_set_attn() {
    _sa_pane="$1"
    _sa_val="$2"
    [ -n "$_sa_pane" ] || return 0
    case "$_sa_val" in 0|1) ;; *) return 0 ;; esac
    _sa_file="$(state_path "$_sa_pane")"
    _sa_tmp="${_sa_file}.tmp.$$"
    if [ "$_sa_val" = "1" ]; then _sa_bool=true; else _sa_bool=false; fi
    if [ -f "$_sa_file" ]; then
        jq --argjson a "$_sa_bool" '. + {attn:$a}' "$_sa_file" > "$_sa_tmp" 2>/dev/null \
            && mv "$_sa_tmp" "$_sa_file" || rm -f "$_sa_tmp"
    else
        jq -n --arg pane "$_sa_pane" --argjson a "$_sa_bool" --argjson ts "$(date +%s)" \
            '{pane_id:$pane,state:"unknown",ts:$ts,attn:$a,name:"",prompt:"",cwd:"",branch:""}' \
            > "$_sa_tmp" 2>/dev/null && mv "$_sa_tmp" "$_sa_file" || rm -f "$_sa_tmp"
    fi
}

# state_field(pane_id, field)
# Print a single field value from the pane's JSON.
state_field() {
    pane_id="$1"
    field="$2"
    file="$(state_path "$pane_id")"
    [ -f "$file" ] || return 0
    jq -r --arg f "$field" '.[$f] // ""' "$file" 2>/dev/null
}
