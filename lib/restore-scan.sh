#!/usr/bin/env bash
# Snapshot manifest loading and restore displacement scanning.

if [[ -n ${NOCTURNE_RESTORE_SCAN_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_RESTORE_SCAN_LOADED=1

RESTORE_RELS=()
RESTORE_KINDS=()
RESTORE_EXTRAS=()

load_restore_snapshot() {
    local snap=$1 manifest="$1/manifest.tsv"
    local kind rel extra
    RESTORE_RELS=()
    RESTORE_KINDS=()
    RESTORE_EXTRAS=()

    while IFS=$'\t' read -r kind rel extra || [[ -n ${kind:-} ]]; do
        [[ -z ${kind:-} ]] && continue
        kind=${kind%$'\r'}
        rel=${rel%$'\r'}
        extra=${extra%$'\r'}
        case "$kind" in
            file|dir|symlink) ;;
            *) die "Invalid entry type in manifest: $kind" ;;
        esac
        if ! validate_rel_path "$rel"; then
            die "Invalid path in manifest: $rel"
        fi
        if [[ ! -e $snap/$rel && ! -L $snap/$rel ]]; then
            die "Snapshot is missing an entry listed in its manifest: $snap/$rel"
        fi
        RESTORE_RELS+=("$rel")
        RESTORE_KINDS+=("$kind")
        RESTORE_EXTRAS+=("${extra:--}")
    done <"$manifest"

    if ((${#RESTORE_RELS[@]} == 0)); then
        die "Snapshot manifest is empty: $manifest"
    fi
}

contains_in_restore() {
    local needle=$1 item
    for item in "${RESTORE_RELS[@]}"; do
        [[ $item == "$needle" ]] && return 0
    done
    return 1
}

scan_restore_displacements() {
    pending_reset
    local rel target prefix ancestor segment skip_leaf
    local -a parts

    for rel in "${RESTORE_RELS[@]}"; do
        target="$HOME/$rel"
        prefix=""
        skip_leaf=0
        IFS='/' read -r -a parts <<<"${rel%/*}"

        for segment in "${parts[@]}"; do
            if [[ -z $prefix ]]; then prefix=$segment; else prefix="$prefix/$segment"; fi
            ancestor="$HOME/$prefix"
            if [[ $prefix == .config || $prefix == .local ]]; then
                if [[ -L $ancestor || ( -e $ancestor && ! -d $ancestor ) ]]; then
                    die "$HOME/$prefix is not a real directory. Fix it before restoring."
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
            pending_add "$rel" file "-"
        fi
    done
}
