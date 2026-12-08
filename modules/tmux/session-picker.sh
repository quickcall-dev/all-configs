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
#   type       : fuzzy-match (flat mode kicks in)
#   esc        : cancel
set -uo pipefail

GREEN=$'\033[38;2;111;160;106m'
DIM=$'\033[38;2;154;151;165m'
SOFT=$'\033[38;2;122;120;136m'
RESET=$'\033[0m'

SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"

# Emit rows: <sess>\t<widx>\t<pidx>\t<display label>   ($1 = tree|flat)
# NOTE: tmux only expands \t in config-file strings, not in -F argv —
# build tabs with $'\t' so sort/awk/fzf see a real delimiter.
emit() {
    local current
    current=$(tmux display-message -p '#S' 2>/dev/null || true)
    tmux list-panes -a -F "#S"$'\t'"#{session_last_attached}"$'\t'"#{window_index}"$'\t'"#{window_name}"$'\t'"#{window_panes}"$'\t'"#{pane_index}"$'\t'"#{pane_current_command}"$'\t'"#{?window_active,1,0}"$'\t'"#{?pane_active,1,0}" \
        | sort -t$'\t' -k2,2rn -k1,1 -k3,3n -k6,6n \
        | awk -F'\t' -v mode="$1" -v cur="$current" \
              -v green="$GREEN" -v dim="$DIM" -v soft="$SOFT" -v reset="$RESET" '
            {
                sess = $1
                key = sess SUBSEP $3
                if (!(key in seenwin)) { seenwin[key] = 1; wins[sess]++ }
                n = ++count[sess]
                rows[sess, n] = $0
                if ($8 == "1" && $9 == "1") { aw[sess] = $3; ap[sess] = $6 }
                if (!(sess in seen)) { seen[sess] = 1; order[++nsess] = sess }
            }
            END {
                for (s = 1; s <= nsess; s++) {
                    sess = order[s]
                    mark = (sess == cur) ? green "●" reset : dim "○" reset
                    if (mode == "flat") {
                        if (wins[sess] == 1 && count[sess] == 1) {
                            printf "%s\t%s\t%s\t%s\n", sess, aw[sess], ap[sess], mark " " sess
                        } else {
                            for (i = 1; i <= count[sess]; i++) {
                                split(rows[sess, i], f, "\t")
                                widx = f[3]; wname = f[4]; wpanes = f[5]; pidx = f[6]; pcmd = f[7]
                                if (wpanes + 0 > 1) { idx = widx "." pidx; name = pcmd }
                                else                { idx = widx;          name = wname }
                                printf "%s\t%s\t%s\t%s\n", sess, widx, pidx, \
                                    mark " " sess soft "  ·  " sprintf("%-5s", idx) name reset
                            }
                        }
                        continue
                    }
                    # tree mode
                    printf "%s\t%s\t%s\t%s\n", sess, aw[sess], ap[sess], mark " " sess
                    if (wins[sess] == 1 && count[sess] == 1) continue
                    for (i = 1; i <= count[sess]; i++) {
                        split(rows[sess, i], f, "\t")
                        widx = f[3]; wname = f[4]; wpanes = f[5]; pidx = f[6]; pcmd = f[7]
                        branch = (i == count[sess]) ? "└─" : "├─"
                        if (wpanes + 0 > 1) { idx = widx "." pidx; name = pcmd }
                        else                { idx = widx;          name = wname }
                        printf "%s\t%s\t%s\t%s\n", sess, widx, pidx, \
                            soft "    " branch " " sprintf("%-5s", idx) name reset
                    }
                }
            }'
}

# Internal mode: fzf reloads call this with the live query.
if [[ "${1:-}" == "--emit" ]]; then
    if [[ -z "${2:-}" ]]; then emit tree; else emit flat; fi
    exit 0
fi

target=$(
    emit tree \
        | fzf --ansi --reverse --cycle --delimiter='\t' \
              --with-nth='4' \
              --prompt='❯ ' --pointer='▌' --info=hidden \
              --bind='alt-s:down,alt-S:up' \
              --bind='change:reload('"$SELF"' --emit "$FZF_QUERY")' \
              --header=' ⌥s next · ⌥S prev · ⏎ jump · esc cancel' \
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
