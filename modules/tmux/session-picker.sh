#!/usr/bin/env bash
# tmux session picker — fzf popup with live pane previews.
# Bound to Option+` in .tmux.conf.local: the tmux equivalent of the macOS
# Cmd+Tab HUD — you see the session list (and what's on each screen)
# before committing to the jump.
#
#   enter : switch to highlighted session
#   down  : walk the list — sorted MRU-first (like Cmd+Tab), so ↓+enter
#           bounces to the previous session
#   type  : filter by name
#   esc   : cancel
set -uo pipefail

target=$(
    tmux list-sessions -F '#{session_last_attached}	#{?session_attached,●,○}	#S	#{session_windows} win' \
        | sort -rn \
        | cut -f2- \
        | fzf --ansi --reverse --cycle --delimiter='\t' \
              --with-nth='1,2,3' \
              --prompt='session ➜ ' \
              --header='enter: jump · ↓: next · type: filter · esc: cancel' \
              --preview='tmux capture-pane -ep -t {2}: 2>/dev/null | tail -40' \
              --preview-window='right,55%,border-left'
) || exit 0

[[ -n "$target" ]] || exit 0

name="$(printf '%s' "$target" | cut -f2)"
[[ -n "$name" ]] || exit 0
exec tmux switch-client -t "$name"
