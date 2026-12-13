# Tmux Setup

Minimal, vim-style tmux config powered by [oh-my-tmux](https://github.com/gpakosz/.tmux).

## Install

```bash
./install.sh tmux           # safe install (keeps an existing ~/.tmux.conf.local)
./install.sh tmux --force   # adopt the repo's ~/.tmux.conf.local (backs up first)
```

Requires `fzf >= 0.54` for the session/agent HUD — the installer upgrades
older distro packages via an upstream binary in `~/.local/bin` on Linux.

## What's included

### Session & agent HUD
- **`Option+s`** opens all sessions/windows/panes; **`Option+a`** opens coding agents only.
- Press **`Option+a`** / **`Option+s`** inside either popup to switch views without closing it.
- Agents are detected from a single `ps` snapshot walking each pane's process tree
  (catches agents launched via `sh -c …`, ignores bare `node`/shells). Foreground
  `ssh` panes show ` ⇢`.
- Tree session headers show agent counts; pane rows show the agent name and an
  optional `@agent_state` glyph (`tmux set -p -t <pane> @agent_state "×"`) when set
  by an external hook — state is never guessed from screen text.

### Framework
- **oh-my-tmux** — self-contained tmux framework with Powerline status bar
- Pastel sage theme (warm cream, zero harsh colors)
- Status bar at top with session name, pane number, hostname

### Key bindings

| Key | Action |
|-----|--------|
| `Option+s` | Session/pane HUD |
| `Option+a` | Agents-only HUD |
| `Option+Shift+s` | Switch to last session |
| `prefix \|` | Split horizontal (side-by-side) |
| `prefix _` | Split vertical (stacked) |
| `prefix h/j/k/l` | Navigate panes (repeatable) |
| `C-h/j/k/l` | Smart pane nav + vim passthrough |
| `prefix C-h` | Previous window |
| `prefix C-l` | Next window |
| `prefix Tab` | Last window |
| `prefix 1-9` | Jump to window |
| `prefix j` | Swap pane down |
| `prefix k` | Swap pane up |
| `prefix H/J/K/L` | Resize pane (2 cells) |
| `prefix Escape` | Enter copy mode |
| `v` / `V` | Visual select / line select |
| `y` | Copy to clipboard |
| `prefix q` | Kill pane (confirm) |
| `prefix Q` | Kill window (confirm) |
| `prefix M` | Maximize pane to new window |
| `prefix C-f` | Find session |
| `prefix C-c` | New session |
| `prefix r` | Reload config |
| `prefix U` | URL scanner |
| `prefix F` | PathPicker |

### Misc
- History: 100,000 lines
- Mouse: always on (click tabs to switch windows)
- 1-based window/pane indexing
- Silent (no bell, no activity alerts)
- Ghostty-compatible extended keys
