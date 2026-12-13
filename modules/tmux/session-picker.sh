#!/usr/bin/env bash
# tmux session/window/pane picker — fzf popup HUD with live pane previews.
# Bound to Option+S in .tmux.conf.local: the tmux equivalent of the macOS
# Cmd+Tab HUD.
#
# Two list modes, switched automatically while you type:
#   empty query → TREE: session headers (● current / ○ dim, MRU order)
#                 with aligned ├─/└─ pane children
#   typing      → FLAT: every row fully qualified (session · idx cmd) so
#                 fuzzy matches always carry their context
#
#   ⌥s  : move DOWN the list — tap repeatedly to walk it,
#         exactly like tapping Tab while holding Cmd
#   ⌥S  : move UP
#   enter      : jump to the highlighted session/window/pane
#                (Option+A opens the picker filtered to coding agents only)
#   type       : fuzzy-match (flat mode kicks in)
#   esc        : cancel
#
# Coding agents are detected by walking each pane's descendant processes
# from ONE `ps` snapshot per emit (no per-pane forks; pane_current_command
# alone misses agents launched via `sh -c ...`). Panes whose foreground is
# `ssh` are marked ` ⇢` and never guessed at (remote agents are invisible).
#
# State glyphs (×/◐/✓) appear ONLY when an external hook sets the pane
# option `@agent_state` (e.g. `tmux set -p -t <pane> @agent_state "×"`).
# No hooks are installed by default: unknown state is omitted, never
# inferred from screen text.
set -uo pipefail

# Prefer user-local tools (e.g. fzf >= 0.54 installed by install.sh when the
# distro package is older).
export PATH="$HOME/.local/bin:$PATH"

GREEN=$'\033[38;2;111;160;106m'
DIM=$'\033[38;2;154;151;165m'
SOFT=$'\033[38;2;122;120;136m'
RESET=$'\033[0m'

SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"

state_file() {
    printf '%s/tmux-session-picker.mode.%s' "${TMPDIR:-/tmp}" "$1"
}

# Emit rows: <sess>\t<widx>\t<pidx>\t<display label>   ($1 = tree|flat, $2 = all|only)
# NOTE: tmux only expands \t in config-file strings, not in -F argv —
# build tabs with $'\t' so sort/awk/fzf see a real delimiter.
emit() {
    local current mode filter
    mode="$1"
    filter="${2:-all}"
    current=$(tmux display-message -p '#S' 2>/dev/null || true)
    tmux list-panes -a -F "#S"$'\t'"#{session_last_attached}"$'\t'"#{window_index}"$'\t'"#{window_name}"$'\t'"#{window_panes}"$'\t'"#{pane_index}"$'\t'"#{pane_current_command}"$'\t'"#{?window_active,1,0}"$'\t'"#{?pane_active,1,0}"$'\t'"#{pane_pid}"$'\t'"#{?@agent_state,#{@agent_state},}" \
        | sort -t$'\t' -k2,2rn -k1,1 -k3,3n -k6,6n \
        | awk -F'\t' -v mode="$mode" -v filter="$filter" -v cur="$current" \
              -v green="$GREEN" -v dim="$DIM" -v soft="$SOFT" -v reset="$RESET" '
            NR == FNR {
                # Single ps snapshot: "  PID  PPID COMM"
                line = $0
                sub(/^[[:space:]]+/, "", line)
                i = index(line, " "); pid = substr(line, 1, i - 1); line = substr(line, i + 1)
                sub(/^[[:space:]]+/, "", line)
                i = index(line, " "); par[pid] = substr(line, 1, i - 1); nm[pid] = substr(line, i + 1)
                sub(/^[[:space:]]+/, "", nm[pid])
                next
            }
            {
                sess = $1
                if ($7 != "ssh") pane_root[$10] = 1
                n = ++raw_cnt[sess]
                rows[sess, n] = $0
                if ($8 == "1" && $9 == "1") { aw[sess] = $3; ap[sess] = $6 }
                if (!(sess in seen)) { seen[sess] = 1; order[++nsess] = sess }
            }
            END {
                detect_agents()
                for (s = 1; s <= nsess; s++) {
                    sess = order[s]
                    vcnt = 0
                    for (i = 1; i <= raw_cnt[sess]; i++) {
                        split(rows[sess, i], f, "\t")
                        is_agent = (f[7] != "ssh" && (f[10] in pane_agent)) ? 1 : 0
                        if (is_agent) agent_cnt[sess]++
                        if (filter == "only" && !is_agent) continue
                        key = sess SUBSEP f[3]
                        if (!(key in seenwin)) { seenwin[key] = 1; wins[sess]++ }
                        vis[++vcnt] = rows[sess, i]
                    }
                    if (vcnt == 0) continue
                    mark = (sess == cur) ? green "●" reset : dim "○" reset
                    if (mode == "flat") {
                        if (wins[sess] == 1 && vcnt == 1) {
                            label = row_label(vis[1])
                            printf "%s\t%s\t%s\t%s\n", sess, aw[sess], ap[sess], mark " " sess (label != "" ? soft "  " label reset : "")
                        } else {
                            for (i = 1; i <= vcnt; i++) {
                                split(vis[i], f, "\t")
                                if (f[5] + 0 > 1) idx = f[3] "." f[6]; else idx = f[3]
                                label = row_label(vis[i])
                                printf "%s\t%s\t%s\t%s\n", sess, f[3], f[6], \
                                    mark " " sess soft "  ·  " sprintf("%-5s", idx) label reset
                            }
                        }
                        continue
                    }
                    # tree mode (in agents-only view every agent row is shown,
                    # without redundant per-session agent counts)
                    suffix = ""
                    if (filter != "only" && agent_cnt[sess] > 0) {
                        suffix = soft "  " agent_cnt[sess] " agent" (agent_cnt[sess] == 1 ? "" : "s") reset
                    }
                    printf "%s\t%s\t%s\t%s\n", sess, aw[sess], ap[sess], mark " " sess suffix
                    if (filter != "only" && wins[sess] == 1 && vcnt == 1) continue
                    for (i = 1; i <= vcnt; i++) {
                        split(vis[i], f, "\t")
                        branch = (i == vcnt) ? "└─" : "├─"
                        if (f[5] + 0 > 1) idx = f[3] "." f[6]; else idx = f[3]
                        printf "%s\t%s\t%s\t%s\n", sess, f[3], f[6], \
                            soft "    " branch " " sprintf("%-5s", idx) row_label(vis[i]) reset
                    }
                }
            }
            function row_label(row,   f, widx, wname, wpanes, pidx, pcmd, agent, st, name) {
                split(row, f, "\t")
                widx = f[3]; wname = f[4]; wpanes = f[5]; pidx = f[6]; pcmd = f[7]
                if (wpanes + 0 > 1) name = pcmd; else name = wname
                if (pcmd == "ssh") return name " ⇢"
                agent = pane_agent[f[10]]
                if (agent == "") return name
                st = f[11]
                return (st != "" ? st " " : "") agent
            }
            function agent_name(c,   lc, i, a) {
                lc = tolower(c)
                if (lc in known) return lc
                for (i = 1; i <= na; i++) {
                    a = agents[i]
                    if (substr(lc, 1, length(a) + 1) == a "-" ||
                        substr(lc, 1, length(a) + 1) == a "_" ||
                        substr(lc, 1, length(a) + 1) == a ".") return a
                }
                return ""
            }
            # Walk parents only from matched agent processes (not every
            # process per pane) and credit the nearest pane root within 12 hops.
            function detect_agents(   p, q, d, a) {
                for (p in nm) {
                    a = agent_name(nm[p])
                    if (a == "") continue
                    if (p in pane_root) {
                        if (!(p in pane_agent)) pane_agent[p] = a
                        continue
                    }
                    q = par[p]; d = 1
                    while (q != "" && q != "0" && d < 12) {
                        if (q in pane_root) {
                            if (!(q in pane_depth) || d < pane_depth[q]) {
                                pane_depth[q] = d; pane_agent[q] = a
                            }
                            break
                        }
                        q = par[q]; d++
                    }
                }
            }
            BEGIN {
                na = split("claude codex pi opencode cursor-agent gemini aider goose amp kimi droid grok qwen crush copilot cline hermes kilo", agents, " ")
                for (i = 1; i <= na; i++) known[agents[i]] = 1
            }' <(ps -eo pid=,ppid=,comm=) -
}

HEADER_ALL=' sessions · ↑↓ select · ⏎ jump · esc cancel'
HEADER_AGENTS=' agents · ↑↓ select · ⏎ jump · esc cancel'

if [[ "${1:-}" == "--emit" ]]; then
    query="${2:-}"
    filter="all"
    if [[ -n "${3:-}" && -f "$(state_file "$3")" ]]; then
        filter=$(cat "$(state_file "$3")")
    fi
    if [[ -z "$query" ]]; then emit tree "$filter"; else emit flat "$filter"; fi
    exit 0
fi

# Inside the popup fzf owns the keyboard, so Option+A / Option+S switch views
# via fzf transform actions backed by a PID-keyed mode file.
if [[ "${1:-}" == "--switch" ]]; then
    mode="${2:-all}"
    printf '%s\n' "$mode" > "$(state_file "$3")"
    if [[ "$mode" == "only" ]]; then
        printf 'change-header(%s)+reload(%s --emit "$FZF_QUERY" %s)\n' "$HEADER_AGENTS" "$SELF" "$3"
    else
        printf 'change-header(%s)+reload(%s --emit "$FZF_QUERY" %s)\n' "$HEADER_ALL" "$SELF" "$3"
    fi
    exit 0
fi

if [[ "${1:-}" == "--key-s" ]]; then
    if [[ "$(cat "$(state_file "$2")" 2>/dev/null || true)" == "only" ]]; then
        "$SELF" --switch all "$2"
    else
        printf 'down\n'
    fi
    exit 0
fi

# `all` for Option+S, `only` for Option+A (--only).
initial_filter="all"
header="$HEADER_ALL"
if [[ "${1:-}" == "--only" ]]; then
    initial_filter="only"
    header="$HEADER_AGENTS"
fi
STATE="$(state_file $$)"
printf '%s\n' "$initial_filter" > "$STATE"
trap 'rm -f "$STATE"' EXIT

target=$(
    emit tree "$initial_filter" \
        | fzf --ansi --reverse --cycle --delimiter='\t' \
              --with-nth='4' \
              --prompt='❯ ' --pointer='▌' --info=hidden \
              --bind="alt-s:transform($SELF --key-s $$),alt-S:up" \
              --bind="alt-a:transform($SELF --switch only $$)" \
              --bind='change:reload('"$SELF"' --emit "$FZF_QUERY" '"$$"')' \
              --header="$header" \
              --preview='tmux capture-pane -ep -t {1}:{2}.{3} 2>/dev/null | tail -40' \
              --preview-window='right,55%,border-left' \
              --preview-label=' screen ' \
              --color='bg:#f4f2f0,bg+:#eae6e2,fg:#7a7888,fg+:#3f3e4a,gutter:#f4f2f0,hl:#6fa06a,hl+:#6fa06a,prompt:#8fb88a,pointer:#6fa06a,header:#9a97a5,border:#dcd8d2,preview-border:#dcd8d2,preview-label:#9a97a5,label:#9a97a5'
) || exit 0

[[ -n "$target" ]] || exit 0

sess="$(printf '%s' "$target" | cut -f1)"
widx="$(printf '%s' "$target" | cut -f2)"
pidx="$(printf '%s' "$target" | cut -f3)"
[[ -n "$sess" && -n "$widx" && -n "$pidx" ]] || exit 0
exec tmux switch-client -t "$sess" \; select-window -t "$sess:$widx" \; select-pane -t "$sess:$widx.$pidx"
