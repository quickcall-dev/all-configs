#!/usr/bin/env bash
# tmux session/window picker — fzf popup HUD with live pane previews.
# Bound to Option+` in .tmux.conf.local: the tmux equivalent of the macOS
# Cmd+Tab HUD.
#
# Every window of every session is its own row, grouped under its session;
# sessions are sorted MRU-first (session_last_attached), windows by index.
# Single-window sessions show just the session name.
#
#   ⌥` (alt-`) : move DOWN the list — tap repeatedly to walk it,
#                exactly like tapping Tab while holding Cmd
#   ⌥~ (alt-~) : move UP
#   enter      : jump to the highlighted session/window
#   type       : filter
#   esc        : cancel
set -uo pipefail

current=$(tmux display-message -p '#S' 2>/dev/null || true)
GREEN=$'\033[38;2;111;160;106m'
DIM=$'\033[38;2;154;151;165m'
RESET=$'\033[0m'

# NOTE: tmux only expands \t in config-file strings, not in -F argv —
# build tabs with $'\t' so sort/awk/fzf see a real delimiter.
target=$(
    tmux list-windows -a -F "#S"$'\t'"#{session_last_attached}"$'\t'"#{window_index}"$'\t'"#{window_name}"$'\t'"#{?window_active,1,0}" \
        | sort -t$'\t' -k2,2rn -k3,3n \
        | awk -F'\t' -v cur="$current" -v green="$GREEN" -v dim="$DIM" -v reset="$RESET" '
            { n[$1]++; rows[NR] = $0 }
            END {
                for (i = 1; i <= NR; i++) {
                    split(rows[i], f, "\t")
                    sess = f[1]; idx = f[3]; wname = f[4]; active = f[5]
                    label = (n[sess] > 1) ? sess "  ·  " idx ":" wname : sess
                    mark  = (sess == cur && active == "1") ? green "●" reset : dim "○" reset
                    printf "%s\t%s\t%s\t%s\n", mark, sess, idx, label
                }
            }' \
        | fzf --ansi --reverse --cycle --delimiter='\t' \
              --with-nth='4' \
              --prompt='❯ ' --pointer='▌' --info=hidden \
              --bind='alt-`:down,alt-~:up' \
              --header=' ⌥` next · ⌥~ prev · ⏎ jump · esc cancel' \
              --preview='tmux capture-pane -ep -t {2}:{3} 2>/dev/null | tail -40' \
              --preview-window='right,55%,border-left' \
              --preview-label=' screen ' \
              --color='bg:#f4f2f0,bg+:#eae6e2,fg:#7a7888,fg+:#3f3e4a,gutter:#f4f2f0,hl:#6fa06a,hl+:#6fa06a,prompt:#8fb88a,pointer:#6fa06a,header:#9a97a5,border:#dcd8d2,preview-border:#dcd8d2,preview-label:#9a97a5,label:#9a97a5'
) || exit 0

[[ -n "$target" ]] || exit 0

sess="$(printf '%s' "$target" | cut -f2)"
idx="$(printf '%s' "$target" | cut -f3)"
[[ -n "$sess" && -n "$idx" ]] || exit 0
exec tmux switch-client -t "$sess" \; select-window -t "$sess:$idx"
