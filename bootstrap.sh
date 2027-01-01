#!/usr/bin/env bash
# Nocturne curl bootstrap: clone or update the repo, then run install.sh.
set -euo pipefail

die() {
    printf 'nocturne-bootstrap: %s\n' "$*" >&2
    exit 1
}

info() {
    printf 'nocturne-bootstrap: %s\n' "$*"
}

ensure_git() {
    command -v git >/dev/null 2>&1 && return 0
    if ! command -v pacman >/dev/null 2>&1; then
        die "git is required. Install git and run the command again."
    fi
    local privilege
    if command -v sudo >/dev/null 2>&1; then
        privilege=sudo
    elif command -v doas >/dev/null 2>&1; then
        privilege=doas
    else
        die "git is required and neither sudo nor doas is available."
    fi
    info "git not found; installing git with pacman..."
    "$privilege" pacman -Syu --needed --noconfirm git || die "Could not install git."
    command -v git >/dev/null 2>&1 || die "git is still unavailable after installation."
}

repo_url=${NOCTURNE_REPO_URL:-https://github.com/evreniel/nocturne.git}
ref=${NOCTURNE_REF:-main}
state_root=${XDG_STATE_HOME:-$HOME/.local/state}/nocturne/root

target=${NOCTURNE_DIR:-}
if [[ -z $target && -f $state_root ]]; then
    saved_root=""
    IFS= read -r saved_root <"$state_root" || true
    if [[ -n $saved_root && -f $saved_root/install.sh && -f $saved_root/Cargo.toml && -d $saved_root/src ]] &&
        git -C "$saved_root" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        target=$saved_root
    fi
fi
target=${target:-$HOME/nocturne}

((EUID != 0)) || die "Do not run the installer as root. Run it as your user."
ensure_git

if [[ -e $target || -L $target ]]; then
    [[ -d $target ]] || die "Target exists but is not a directory: $target"
    if ! git -C "$target" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        die "Target exists but is not a Nocturne Git checkout: $target. Set NOCTURNE_DIR or move it manually."
    fi
    if [[ ! -f $target/install.sh || ! -f $target/Cargo.toml || ! -d $target/src || ! -d $target/stow ]]; then
        die "Target is a Git checkout, but not a Nocturne checkout: $target. Set NOCTURNE_DIR or move it manually."
    fi
    if ! status=$(git -C "$target" status --porcelain 2>/dev/null); then
        die "Could not read git status for $target."
    fi
    [[ -z $status ]] || die "Nocturne worktree is dirty: $target. Commit or stash changes, or set NOCTURNE_DIR."
    info "Updating Nocturne in $target..."
    git -C "$target" pull --ff-only || die "git pull --ff-only failed in $target."
else
    info "Cloning Nocturne into $target..."
    mkdir -p -- "$(dirname -- "$target")" || die "Could not create parent directory for $target."
    git clone --depth 1 --branch "$ref" "$repo_url" "$target" || die "git clone failed."
fi

exec bash "$target/install.sh" "$@" </dev/null
