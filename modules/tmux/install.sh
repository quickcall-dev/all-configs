#!/usr/bin/env bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
source "$ROOT_DIR/lib/common.sh"

step "Installing tmux config (oh-my-tmux)"

FORCE=false
for arg in "$@"; do
    case "$arg" in
        -f|--force) FORCE=true ;;
        *) fail "Unknown option: $arg (supported: --force)"; exit 1 ;;
    esac
done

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
    elif [[ "$FORCE" == true ]]; then
        cp "$SCRIPT_DIR/.tmux.conf.local" "$LOCAL_DEST"
        ok ".tmux.conf.local ${D}→ ~/.tmux.conf.local (updated via --force)${R}"
        tmux source-file "$CONF_DEST" 2>/dev/null || true
    else
        warn ".tmux.conf.local kept but differs from repo — new fixes won't apply"
        warn "diff: ${D}diff $SCRIPT_DIR/.tmux.conf.local $LOCAL_DEST${R}"
        warn "to adopt the repo version: ${D}./install.sh tmux --force${R} (backs up your current file first)"
    fi
else
    cp "$SCRIPT_DIR/.tmux.conf.local" "$LOCAL_DEST"
    ok ".tmux.conf.local ${D}→ ~/.tmux.conf.local (copied)${R}"
    tmux source-file "$CONF_DEST" 2>/dev/null || true
fi

# ─── Shell helpers (auto-name tmux sessions from CWD) ───
# Copy to a stable per-user location: rc files must not reference the repo
# (which may live in an npm runtime dir under a temp path).

HELPERS_SRC="$SCRIPT_DIR/shell-helpers.sh"
HELPERS_DEST="${XDG_CONFIG_HOME:-$HOME/.config}/all-configs/tmux-shell-helpers.sh"
mkdir -p "$(dirname "$HELPERS_DEST")"
cp "$HELPERS_SRC" "$HELPERS_DEST"
ok "shell helpers ${D}→ $HELPERS_DEST${R}"

# Session picker (fzf HUD bound to Option+S / Option+A in .tmux.conf.local)
PICKER_DEST="$(dirname "$HELPERS_DEST")/tmux-session-picker.sh"
cp "$SCRIPT_DIR/session-picker.sh" "$PICKER_DEST"
chmod +x "$PICKER_DEST"
ok "session picker ${D}→ $PICKER_DEST${R}"

# fzf powers the session picker (Option+S / Option+A). Version floor 0.54:
# --preview-label and --info=hidden need it. Ubuntu/Debian apt often ships
# 0.44.x, so fall back to the official upstream binary in ~/.local/bin.
FZF_MIN_MINOR=54
fzf_minor() {
    fzf --version 2>/dev/null | grep -oE '^0\.[0-9]+' | cut -d. -f2 || true
}

if ! command -v fzf &>/dev/null; then
    warn "fzf missing — session picker (Option+S / Option+A) needs it; installing"
    pkg_install fzf || true
fi

if [[ -z "$(fzf_minor)" ]] || [[ "$(fzf_minor)" -lt "$FZF_MIN_MINOR" ]]; then
    if [[ "$OS" == "Linux" ]] && command -v curl &>/dev/null && command -v tar &>/dev/null; then
        case "$(uname -m)" in
            x86_64|amd64)  fzf_arch="amd64" ;;
            aarch64|arm64) fzf_arch="arm64" ;;
            *)             fzf_arch="" ;;
        esac
        if [[ -n "$fzf_arch" ]]; then
            warn "system fzf is older than 0.$FZF_MIN_MINOR — installing upstream fzf to ~/.local/bin"
            fzf_tmp="$(mktemp -d)"
            fzf_tag="$(curl -fsSIL -o /dev/null -w '%{url_effective}' \
                https://github.com/junegunn/fzf/releases/latest 2>/dev/null | sed 's|.*/tag/||' || true)"
            [[ "$fzf_tag" == v* ]] || fzf_tag="v0.75.0"
            fzf_ver="${fzf_tag#v}"
            if curl -fsSL -o "$fzf_tmp/fzf.tar.gz" \
                "https://github.com/junegunn/fzf/releases/download/${fzf_tag}/fzf-${fzf_ver}-linux_${fzf_arch}.tar.gz"; then
                tar -xzf "$fzf_tmp/fzf.tar.gz" -C "$fzf_tmp"
                mkdir -p "$HOME/.local/bin"
                mv "$fzf_tmp/fzf" "$HOME/.local/bin/fzf"
                chmod +x "$HOME/.local/bin/fzf"
                export PATH="$HOME/.local/bin:$PATH"
                hash -r 2>/dev/null || true
                ok "fzf upgraded ${D}→ ~/.local/bin/fzf ($(fzf --version | head -1))${R}"
            else
                warn "fzf download failed — install fzf >= 0.$FZF_MIN_MINOR manually"
            fi
            rm -rf "$fzf_tmp"
        fi
    fi
fi

if [[ -n "$(fzf_minor)" && "$(fzf_minor)" -lt "$FZF_MIN_MINOR" ]]; then
    warn "fzf $(fzf --version | head -1) is still too old for the session picker — upgrade to >= 0.$FZF_MIN_MINOR"
elif command -v fzf &>/dev/null; then
    ok "fzf ${D}$(fzf --version | head -1)${R}"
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
