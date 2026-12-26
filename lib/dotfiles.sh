#!/usr/bin/env bash
# Dotfile linking, verification, and link removal for Nocturne.

if [[ -n ${NOCTURNE_DOTFILES_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_DOTFILES_LOADED=1

REMOVED_COUNT=0

stow_apply() {
    if ((${#DOTFILES_PACKAGES[@]} == 0)); then
        info "No Stow packages selected."
        return 0
    fi
    if ((DRY_RUN)); then
        info "[dry-run] stow --no-folding -d $NOCTURNE_ROOT/stow -t $HOME -R ${DOTFILES_PACKAGES[*]}"
        return 0
    fi
    stow --no-folding -d "$NOCTURNE_ROOT/stow" -t "$HOME" -R "${DOTFILES_PACKAGES[@]}"
}

link_extra_managed() {
    local rel target source
    for rel in "${EXTRA_MANAGED_RELS[@]}"; do
        target="$HOME/$rel"
        source=$(managed_source_for "$rel") || return 1
        if ((DRY_RUN)); then
            info "[dry-run] link $target -> $source"
            continue
        fi
        if is_owned_link "$target" "$source"; then
            continue
        fi
        if [[ -e $target || -L $target ]]; then
            err "Unexpected path left before linking: $target"
            return 1
        fi
        ln -s -- "$source" "$target" || return 1
    done
    return 0
}

verify_managed_links() {
    local rel target source
    for rel in "${MANAGED_RELS[@]}"; do
        target="$HOME/$rel"
        source=$(managed_source_for "$rel")
        if ! is_owned_link "$target" "$source"; then
            err "Expected symlink is missing or wrong: $target"
            return 1
        fi
    done
    return 0
}

remove_owned_links() {
    local verbose=${1:-0}
    local rel target pkg dir_target source_dir pair
    REMOVED_COUNT=0
    for rel in "${MANAGED_RELS[@]}"; do
        target="$HOME/$rel"
        if is_owned_link "$target" "$(managed_source_for "$rel")"; then
            if ((DRY_RUN)); then
                ((verbose)) && info "[dry-run] remove $target"
            else
                rm -- "$target" || return 1
            fi
            REMOVED_COUNT=$((REMOVED_COUNT + 1))
        fi
    done
    for pkg in "${DOTFILES_PACKAGES[@]}"; do
        for pair in \
            ".config/nocturne/$pkg:$NOCTURNE_ROOT/stow/$pkg/.config/nocturne/$pkg" \
            ".config/$pkg:$NOCTURNE_ROOT/stow/$pkg/.config/$pkg"; do
            dir_target="$HOME/${pair%%:*}"
            source_dir=${pair#*:}
            if is_link_to_dir "$dir_target" "$source_dir"; then
                if ((DRY_RUN)); then
                    ((verbose)) && info "[dry-run] remove $dir_target"
                else
                    rm -- "$dir_target" || return 1
                fi
                REMOVED_COUNT=$((REMOVED_COUNT + 1))
            fi
        done
    done
    return 0
}

prune_empty_dirs() {
    local rel parent
    for rel in "${MANAGED_RELS[@]}"; do
        parent=${rel%/*}
        while [[ $parent == .config/* || $parent == .local/* ]]; do
            rmdir --ignore-fail-on-non-empty -- "$HOME/$parent" 2>/dev/null || break
            parent=${parent%/*}
        done
    done
}
