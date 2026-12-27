#!/usr/bin/env bash
# Managed file copies, verification, removal, and rollback for Nocturne.

if [[ -n ${NOCTURNE_DOTFILES_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_DOTFILES_LOADED=1

REMOVED_COUNT=0
INSTALLED_CHANGED_RELS=()

install_managed_files() {
    INSTALLED_CHANGED_RELS=()
    local rel target source parent tmp
    for rel in "${MANAGED_RELS[@]}"; do
        target="$HOME/$rel"
        source=$(managed_source_for "$rel") || return 1
        if [[ -f $target && ! -L $target ]] && cmp -s -- "$target" "$source"; then
            continue
        fi
        if ((DRY_RUN)); then
            info "[dry-run] install $target"
            continue
        fi
        parent=$(dirname -- "$target")
        mkdir -p -- "$parent" || return 1
        tmp=$(mktemp -- "$parent/.nocturne-file.XXXXXX") || return 1
        if ! cp -- "$source" "$tmp" ||
            ! chmod --reference="$source" -- "$tmp" ||
            ! mv -fT -- "$tmp" "$target"; then
            rm -f -- "$tmp"
            return 1
        fi
        INSTALLED_CHANGED_RELS+=("$rel")
    done
    return 0
}

verify_managed_files() {
    local rel target source
    for rel in "${MANAGED_RELS[@]}"; do
        target="$HOME/$rel"
        source=$(managed_source_for "$rel") || return 1
        if [[ ! -f $target || -L $target ]]; then
            err "Expected installed file is missing or not a regular file: $target"
            return 1
        fi
        if ! cmp -s -- "$target" "$source"; then
            err "Installed file does not match the managed source: $target"
            return 1
        fi
    done
    return 0
}

rollback_installed_files() {
    local rel target source
    for rel in "${INSTALLED_CHANGED_RELS[@]}"; do
        target="$HOME/$rel"
        source=$(managed_source_for "$rel") || continue
        if [[ -f $target && ! -L $target ]] && cmp -s -- "$target" "$source"; then
            ((DRY_RUN)) || rm -- "$target" || return 1
        fi
    done
    return 0
}

remove_folded_component_links() {
    local verbose=${1:-0} pkg pair dir_target source_dir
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

remove_managed_files() {
    local verbose=${1:-0} rel target
    REMOVED_COUNT=0
    remove_folded_component_links "$verbose" || return 1
    for rel in "${MANAGED_RELS[@]}"; do
        target="$HOME/$rel"
        managed_parents_real "$rel" || continue
        if [[ -L $target ]]; then
            is_repo_link "$target" || continue
        elif ! managed_file_owned "$rel" "$target"; then
            continue
        fi
        if ((DRY_RUN)); then
            ((verbose)) && info "[dry-run] remove $target"
        else
            rm -- "$target" || return 1
        fi
        REMOVED_COUNT=$((REMOVED_COUNT + 1))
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
