#!/usr/bin/env bash
# Self-update command: fast-forward pull and idempotent reapply.

if [[ -n ${NOCTURNE_UPDATE_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_UPDATE_LOADED=1

update_command() {
    if ((EUID == 0)); then
        die "Do not run update as root. Run as your user."
    fi
    if ! command -v git >/dev/null 2>&1; then
        die "git is required for ./install.sh update."
    fi
    if ! git -C "$NOCTURNE_ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        die "$NOCTURNE_ROOT is not a git checkout; update from your package source instead."
    fi

    section "Update"
    local dirty
    if ! dirty=$(git -C "$NOCTURNE_ROOT" status --porcelain 2>/dev/null); then
        die "Could not read repository status for $NOCTURNE_ROOT."
    fi
    if [[ -n $dirty ]]; then
        die "Repository has uncommitted changes. Commit, stash, or remove them before update."
    fi
    info "Checking $NOCTURNE_ROOT for fast-forward updates."
    if ((DRY_RUN)); then
        info "[dry-run] git -C $NOCTURNE_ROOT pull --ff-only"
        info "[dry-run] reapply dotfiles, wrapper, and theme with --skip-packages --no-wizard"
        return 0
    fi

    if ! git -C "$NOCTURNE_ROOT" pull --ff-only; then
        die "git pull --ff-only failed. Nothing was reapplied."
    fi
    ok "Repository updated."

    local -a args=(--skip-packages --no-wizard)
    if profile_read default; then
        args+=(--profile default)
    fi
    info "Reapplying configuration without package changes."
    bash "$NOCTURNE_ROOT/install.sh" "${args[@]}"
}
