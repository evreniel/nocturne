#!/usr/bin/env bash
# Conflict scanning, writability checks, and parent creation for dotfiles.

if [[ -n ${NOCTURNE_CONFLICTS_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_CONFLICTS_LOADED=1

scan_setup_conflicts() {
    pending_reset
    local rel target parent_rel prefix ancestor segment skip_leaf source
    local -a parts

    for rel in "${MANAGED_RELS[@]}"; do
        target="$HOME/$rel"
        parent_rel=${rel%/*}
        prefix=""
        skip_leaf=0
        IFS='/' read -r -a parts <<<"$parent_rel"

        for segment in "${parts[@]}"; do
            if [[ -z $prefix ]]; then prefix=$segment; else prefix="$prefix/$segment"; fi
            ancestor="$HOME/$prefix"
            if [[ $prefix == .config || $prefix == .local ]]; then
                if [[ -L $ancestor ]]; then
                    die "$HOME/$prefix is a symlink. Move it to a real directory before running Nocturne."
                elif [[ -e $ancestor && ! -d $ancestor ]]; then
                    die "$HOME/$prefix exists but is not a directory."
                elif [[ ! -e $ancestor ]]; then
                    break
                fi
                continue
            fi
            if pending_contains "$prefix"; then
                skip_leaf=1
                break
            fi
            if [[ -L $ancestor ]]; then
                pending_add "$prefix" symlink "$(readlink -- "$ancestor" 2>/dev/null || true)"
                skip_leaf=1
                break
            elif [[ -d $ancestor ]]; then
                continue
            elif [[ -e $ancestor ]]; then
                pending_add "$prefix" file "-"
                skip_leaf=1
                break
            else
                break
            fi
        done

        ((skip_leaf)) && continue
        if [[ -L $target ]]; then
            pending_add "$rel" symlink "$(readlink -- "$target" 2>/dev/null || true)"
        elif [[ -d $target ]]; then
            pending_add "$rel" dir "-"
        elif [[ -e $target ]]; then
            source=$(managed_source_for "$rel") || return 1
            if [[ -f $target ]] && cmp -s -- "$target" "$source"; then
                continue
            fi
            pending_add "$rel" file "-"
        fi
    done
}

check_target_writability() {
    local rel path parent check moved_count=${#PENDING_RELS[@]}
    local -a roots=(.config .local)

    if [[ ! -w $HOME ]]; then
        die "$HOME is not writable."
    fi
    for rel in "${roots[@]}"; do
        path="$HOME/$rel"
        if [[ -L $path || ( -e $path && ! -d $path ) ]]; then
            die "$path must be a real directory."
        fi
        if [[ -d $path && ! -w $path ]]; then
            die "$path is not writable."
        fi
    done

    if ((moved_count > 0)); then
        for rel in "${PENDING_RELS[@]}"; do
            path="$HOME/$rel"
            parent=$(dirname -- "$path")
            if [[ ! -w $parent ]]; then
                die "Cannot move $path: parent directory is not writable."
            fi
        done
    fi

    for rel in "${MANAGED_RELS[@]}"; do
        path="$HOME/$rel"
        parent=$(dirname -- "$path")
        if [[ -d $parent && ! -L $parent && ! -w $parent ]]; then
            die "Cannot install $path: parent directory is not writable."
        fi
    done

    if ((moved_count > 0)); then
        check=$BACKUP_ROOT
        while [[ ! -e $check && $check != "/" && $check != "." ]]; do
            check=$(dirname -- "$check")
        done
        if [[ ! -w $check ]]; then
            die "Backup location is not writable: $check"
        fi
    fi
}

print_conflict_summary() {
    local i rel kind extra
    for ((i = 0; i < ${#PENDING_RELS[@]}; i++)); do
        rel=${PENDING_RELS[$i]}
        kind=${PENDING_KINDS[$i]}
        extra=${PENDING_EXTRAS[$i]}
        if [[ $kind == symlink ]]; then
            info "conflict: $HOME/$rel (symlink -> $extra)"
        elif [[ $kind == dir ]]; then
            info "conflict: $HOME/$rel (directory)"
        else
            info "conflict: $HOME/$rel"
        fi
    done
}

ensure_parent_dirs() {
    local rel parent
    for rel in "${MANAGED_RELS[@]}"; do
        parent=$(dirname -- "$HOME/$rel")
        if ((DRY_RUN)); then
            printf '  [dry-run] mkdir -p %s\n' "$parent"
        else
            mkdir -p -- "$parent" || return 1
        fi
    done
    return 0
}
