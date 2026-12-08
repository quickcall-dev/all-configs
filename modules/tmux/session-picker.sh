#!/usr/bin/env bash
# tmux session/window/pane picker — fzf popup HUD with live pane previews.
# Bound to Option+` in .tmux.conf.local: the tmux equivalent of the macOS
# Cmd+Tab HUD.
#
# Every pane of every window of every session is a row, grouped under its
# session; sessions sorted MRU-first (session_last_attached), then window
# index, then pane index. Progressive disclosure:
#   1 window, 1 pane   → just the session name
#   >1 window          → one row per window:  session · idx:name
#   >1 pane in window  → one row per pane:    session · win.pane:cmd
#
#   ⌥s or ⌥`  : move DOWN the list — tap repeatedly to walk it,
#                exactly like tapping Tab while holding Cmd
#                (⌥` is a macOS dead key: works in Ghostty, but VS Code's
#                terminal can never deliver it — use ⌥s there)
#   ⌥S or ⌥~  : move UP
#   enter      : jump to the highlighted session/window/pane
#   type       : fuzzy-match the visible rows (session, idx:name, cmd)
#   esc        : cancel
set -uo pipefail

current=$(tmux display-message -p '#S' 2>/dev/null || true)
GREEN=$'\033[38;2;111;160;106m'
DIM=$'\033[38;2;154;151;165m'
RESET=$'\033[0m'

# NOTE: tmux only expands \t in config-file strings, not in -F argv —
# build tabs with $'\t' so sort/awk/fzf see a real delimiter.
target=$(
    tmux list-panes -a -F "#S"$'\t'"#{session_last_attached}"$'\t'"#{window_index}"$'\t'"#{window_name}"$'\t'"#{window_panes}"$'\t'"#{pane_index}"$'\t'"#{pane_current_command}"$'\t'"#{?window_active,1,0}"$'\t'"#{?pane_active,1,0}" \
        | sort -t$'\t' -k2,2rn -k3,3n -k6,6n \
        | awk -F'\t' -v cur="$current" -v green="$GREEN" -v dim="$DIM" -v reset="$RESET" '
            {
                key = $1 SUBSEP $3
                if (!(key in seenwin)) { seenwin[key] = 1; wins[$1]++ }
                rows[NR] = $0
            }
            END {
                for (i = 1; i <= NR; i++) {
                    split(rows[i], f, "\t")
                    sess = f[1]; widx = f[3]; wname = f[4]; wpanes = f[5]
                    pidx = f[6]; pcmd = f[7]; wact = f[8]; pact = f[9]
                    if (wpanes + 0 > 1)
                        label = sess "  ·  " widx "." pidx ":" pcmd
                    else if (wins[sess] > 1)
                        label = sess "  ·  " widx ":" wname
                    else
                        label = sess
                    mark = (sess == cur && wact == "1" && pact == "1") ? green "●" reset : dim "○" reset
                    printf "%s\t%s\t%s\t%s\t%s\n", mark, sess, widx, pidx, label
                }
            }' \
        | fzf --ansi --reverse --cycle --delimiter='\t' \
              --with-nth='5' \
              --prompt='❯ ' --pointer='▌' --info=hidden \
              --bind='alt-`:down,alt-s:down,alt-~:up,alt-S:up' \
              --header=' ⌥s next · ⌥S prev · ⏎ jump · esc cancel' \
              --preview='tmux capture-pane -ep -t {2}:{3}.{4} 2>/dev/null | tail -40' \
              --preview-window='right,55%,border-left' \
              --preview-label=' screen ' \
              --color='bg:#f4f2f0,bg+:#eae6e2,fg:#7a7888,fg+:#3f3e4a,gutter:#f4f2f0,hl:#6fa06a,hl+:#6fa06a,prompt:#8fb88a,pointer:#6fa06a,header:#9a97a5,border:#dcd8d2,preview-border:#dcd8d2,preview-label:#9a97a5,label:#9a97a5'
) || exit 0

[[ -n "$target" ]] || exit 0

sess="$(printf '%s' "$target" | cut -f2)"
widx="$(printf '%s' "$target" | cut -f3)"
pidx="$(printf '%s' "$target" | cut -f4)"
[[ -n "$sess" && -n "$widx" && -n "$pidx" ]] || exit 0
exec tmux switch-client -t "$sess" \; select-window -t "$sess:$widx" \; select-pane -t "$sess:$widx.$pidx"
