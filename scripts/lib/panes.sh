#!/usr/bin/env sh
# panes.sh - Enumerate tmux panes and identify those running `claude`.
#
# Sourceable: no top-level side effects, no `set -e`.

# list_tmux_panes()
# Emit one line per pane: pane_id:pane_pid:pane_current_path
list_tmux_panes() {
    tmux list-panes -a -F '#{pane_id}:#{pane_pid}:#{pane_current_path}' 2>/dev/null
}

# find_claude_panes()
# Emit pane_id<TAB>pid<TAB>cwd for each pane that has a `claude` process
# anywhere in its descendant tree.
#
# Everything runs inside two process invocations: one ps, one awk.
find_claude_panes() {
    _panes="$(list_tmux_panes)" || return 0
    [ -n "$_panes" ] || return 0

    _ps_snap="$(ps -axo pid=,ppid=,comm=,args= 2>/dev/null)" || return 0

    printf '%s\n' "$_panes" "$_ps_snap" | awk -v pane_count="$(printf '%s\n' "$_panes" | wc -l | tr -d ' ')" '
    BEGIN { split("", ppid); split("", is_claude); split("", pane_pid); split("", pane_cwd) }

    NR <= pane_count {
        # Lines from _panes: pane_id:pid:cwd
        n = split($0, a, ":")
        if (n >= 2) {
            pid = a[2]
            cwd = (n >= 3 ? a[3] : "")
            panes[NR] = a[1]       # pane_id
            pane_pid[NR] = pid
            pane_cwd[NR] = cwd
            pane_by_pid[pid] = NR
        }
        next
    }

    NR > pane_count {
        # Lines from _ps_snap: pid ppid comm [args...]
        pid = $1; par = $2; comm = $3
        ppid[pid] = par
        args = ""
        for (i = 4; i <= NF; i++) args = (args == "" ? $i : args " " $i)
        if (comm == "claude" || comm ~ /\/claude$/ ||
            args ~ /\/claude( |$)/ || args ~ / claude$/ || args == "claude") {
            is_claude[pid] = 1
        }
    }

    END {
        # For each claude pid, walk ancestors to find which pane owns it.
        # Store the claude pid on the pane so callers can query its env.
        split("", matched)
        split("", pane_claude_pid)
        for (cpid in is_claude) {
            cur = cpid
            depth = 0
            while (cur != "" && cur != "1" && depth < 10) {
                if (cur in pane_by_pid) {
                    idx = pane_by_pid[cur]
                    matched[idx] = 1
                    pane_claude_pid[idx] = cpid
                    break
                }
                cur = ppid[cur]
                depth++
            }
        }
        # Emit matched panes: pane_id, pane_pid, cwd, claude_pid
        for (i = 1; i <= pane_count; i++) {
            if (i in matched)
                printf "%s\t%s\t%s\t%s\n", panes[i], pane_pid[i], pane_cwd[i], pane_claude_pid[i]
        }
    }
    '
}
