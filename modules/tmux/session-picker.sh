#!/usr/bin/env bash
# tmux session picker — fzf popup HUD with live pane previews.
# Bound to Option+` in .tmux.conf.local: the tmux equivalent of the macOS
# Cmd+Tab HUD.
#
#   ⌥` (alt-`) : move DOWN the MRU list — tap repeatedly to walk it,
#                exactly like tapping Tab while holding Cmd
#   ⌥~ (alt-~) : move UP
#   enter      : switch to highlighted session
#   type       : filter by name
#   esc        : cancel
set -uo pipefail

current=$(tmux display-message -p '#S' 2>/dev/null || true)

# NOTE: tmux only expands \t in config-file strings, not in -F argv —
# build the tab with $'\t' so cut/sort/fzf see a real delimiter.
target=$(
    tmux list-sessions -F "#S"$'\t'"#{session_last_attached}" \
        | sort -t$'\t' -k2,2rn \
        | cut -f1 \
        | while IFS= read -r name; do
            if [[ "$name" == "$current" ]]; then
                printf '\033[38;2;111;160;106m●\033[0m\t%s\n' "$name"
            else
                printf '\033[38;2;154;151;165m○\033[0m\t%s\n' "$name"
            fi
        done \
        | fzf --ansi --reverse --cycle --delimiter='\t' \
              --with-nth='2' \
              --prompt='❯ ' --pointer='▌' --info=hidden \
              --bind='alt-`:down,alt-~:up' \
              --header=' ⌥` next · ⌥~ prev · ⏎ jump · esc cancel' \
              --preview='tmux capture-pane -ep -t {2}: 2>/dev/null | tail -40' \
              --preview-window='right,55%,border-left' \
              --preview-label=' screen ' \
              --color='bg:#f4f2f0,bg+:#eae6e2,fg:#7a7888,fg+:#3f3e4a,gutter:#f4f2f0,hl:#6fa06a,hl+:#6fa06a,prompt:#8fb88a,pointer:#6fa06a,header:#9a97a5,border:#dcd8d2,preview-border:#dcd8d2,preview-label:#9a97a5,label:#9a97a5'
) || exit 0

[[ -n "$target" ]] || exit 0

name="$(printf '%s' "$target" | cut -f2)"
[[ -n "$name" ]] || exit 0
exec tmux switch-client -t "$name"
