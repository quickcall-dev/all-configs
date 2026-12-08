#!/usr/bin/env bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
source "$ROOT_DIR/lib/common.sh"

step "Installing tmux config (oh-my-tmux)"

ensure_cmd tmux

ensure_cmd git

# ─── oh-my-tmux ───

OMT_DIR="$HOME/.oh-my-tmux"
if [[ -d "$OMT_DIR" ]]; then
    ok "oh-my-tmux already cloned"
else
    git clone --depth 1 --single-branch https://github.com/gpakosz/.tmux.git "$OMT_DIR"
    ok "oh-my-tmux cloned"
fi

# ─── Config ───

CONF_DEST="$HOME/.tmux.conf"
LOCAL_DEST="$HOME/.tmux.conf.local"

backup_file "$CONF_DEST"
backup_file "$LOCAL_DEST"

[[ -L "$CONF_DEST" ]] && rm "$CONF_DEST"
ln -sf "$OMT_DIR/.tmux.conf" "$CONF_DEST"
ok "tmux.conf ${D}→ ~/.tmux.conf (symlinked to oh-my-tmux)${R}"

if [[ -L "$LOCAL_DEST" ]]; then
    # migrate a symlink (possibly pointing into a since-deleted repo path,
    # e.g. an npm runtime dir) to a stable regular file
    rm "$LOCAL_DEST"
    cp "$SCRIPT_DIR/.tmux.conf.local" "$LOCAL_DEST"
    ok ".tmux.conf.local ${D}→ ~/.tmux.conf.local (copied — user edits are safe)${R}"
elif [[ -e "$LOCAL_DEST" ]]; then
    if cmp -s "$LOCAL_DEST" "$SCRIPT_DIR/.tmux.conf.local"; then
        ok ".tmux.conf.local kept (matches repo)${R}"
    else
        warn ".tmux.conf.local kept but differs from repo — new fixes won't apply"
        warn "diff: ${D}diff $SCRIPT_DIR/.tmux.conf.local $LOCAL_DEST${R}"
        warn "to adopt the repo version: ${D}cp $SCRIPT_DIR/.tmux.conf.local $LOCAL_DEST && tmux source-file ~/.tmux.conf${R}"
    fi
else
    cp "$SCRIPT_DIR/.tmux.conf.local" "$LOCAL_DEST"
    ok ".tmux.conf.local ${D}→ ~/.tmux.conf.local (copied)${R}"
fi

# ─── Shell helpers (auto-name tmux sessions from CWD) ───
# Copy to a stable per-user location: rc files must not reference the repo
# (which may live in an npm runtime dir under a temp path).

HELPERS_SRC="$SCRIPT_DIR/shell-helpers.sh"
HELPERS_DEST="${XDG_CONFIG_HOME:-$HOME/.config}/all-configs/tmux-shell-helpers.sh"
mkdir -p "$(dirname "$HELPERS_DEST")"
cp "$HELPERS_SRC" "$HELPERS_DEST"
ok "shell helpers ${D}→ $HELPERS_DEST${R}"

# Session picker (fzf HUD bound to Option+` in .tmux.conf.local)
PICKER_DEST="$(dirname "$HELPERS_DEST")/tmux-session-picker.sh"
cp "$SCRIPT_DIR/session-picker.sh" "$PICKER_DEST"
chmod +x "$PICKER_DEST"
ok "session picker ${D}→ $PICKER_DEST${R}"

# fzf powers the session picker — install if missing, warn if ancient.
# Version floor 0.54: --preview-label (picker) and --info=hidden need it.
FZF_MIN_MINOR=54
if ! command -v fzf &>/dev/null; then
    warn "fzf missing — session picker (Option+\`) needs it; installing"
    pkg_install fzf && ok "fzf installed" || warn "fzf install failed"
fi
if command -v fzf &>/dev/null; then
    fzf_minor="$(fzf --version 2>/dev/null | grep -oE '^0\.[0-9]+' | cut -d. -f2)"
    if [[ -n "$fzf_minor" && "$fzf_minor" -lt "$FZF_MIN_MINOR" ]]; then
        warn "fzf 0.$fzf_minor is too old for the session picker — upgrade to >= 0.$FZF_MIN_MINOR"
    else
        ok "fzf ${D}$(fzf --version | head -1)${R}"
    fi
fi

SNIPPET="[ -f \"$HELPERS_DEST\" ] && source \"$HELPERS_DEST\"  # claude-config tmux helpers"

for rc in "$HOME/.zshrc" "$HOME/.bashrc"; do
    [[ -f "$rc" ]] || continue
    # Replace stale paths from older repo layouts instead of treating any
    # marker as current.
    tmp="$(mktemp)"
    grep -Fv "claude-config tmux helpers" "$rc" > "$tmp" || true
    cat "$tmp" > "$rc"
    rm -f "$tmp"
    printf '\n%s\n' "$SNIPPET" >> "$rc"
    ok "shell helpers ${D}→ $(basename "$rc")${R}"
done

echo ""
echo -e "  ${GRN}Done!${R} Run ${CYN}tmux${R} to start"
echo -e "  ${D}Prefix: Ctrl+b  |  Reload: prefix r${R}"
echo ""
