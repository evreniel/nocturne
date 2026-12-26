#!/usr/bin/env bash
# Snapshot manifest loading and restore displacement scanning.

if [[ -n ${NOCTURNE_RESTORE_SCAN_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_RESTORE_SCAN_LOADED=1

RESTORE_RELS=()
RESTORE_KINDS=()
RESTORE_EXTRAS=()

snapshot_entry_matches_kind() {
    local snap=$1 rel=$2 kind=$3
    local prefix="" segment
    local -a parts=()
    IFS='/' read -r -a parts <<<"$rel"
    for segment in "${parts[@]}"; do
        if [[ -z $prefix ]]; then prefix=$segment; else prefix="$prefix/$segment"; fi
        [[ $prefix == "$rel" ]] && break
        [[ -d $snap/$prefix && ! -L $snap/$prefix ]] || return 1
    done
    case "$kind" in
        file) [[ -f $snap/$rel && ! -L $snap/$rel ]] ;;
        dir) [[ -d $snap/$rel && ! -L $snap/$rel ]] ;;
        symlink) [[ -L $snap/$rel ]] ;;
        *) return 1 ;;
    esac
}

load_restore_snapshot() {
    local snap=$1 manifest="$1/manifest.tsv"
    local line kind rel extra
    RESTORE_RELS=()
    RESTORE_KINDS=()
    RESTORE_EXTRAS=()

    [[ -f $manifest && -r $manifest && ! -L $manifest ]] ||
        die "Snapshot manifest is missing or unsafe: $manifest"
    while IFS= read -r line || [[ -n $line ]]; do
        line=${line%$'\r'}
        if [[ $line != *$'\t'*$'\t'* || $line == *$'\t'*$'\t'*$'\t'* ]]; then
            die "Malformed entry in manifest (expected 3 tab-separated fields): $line"
        fi
        IFS=$'\t' read -r kind rel extra <<<"$line"
        if [[ -z $kind || -z $rel || -z $extra ]]; then
            die "Empty field in manifest entry: $line"
        fi
        case "$kind" in
            file|dir)
                [[ $extra == - ]] || die "Invalid extra field for $kind manifest entry: $line"
                ;;
            symlink)
                if [[ $extra =~ [[:cntrl:]] ]]; then
                    die "Invalid symlink target in manifest entry: $rel"
                fi
                ;;
            *) die "Invalid entry type in manifest: $kind" ;;
        esac
        if ! validate_rel_path "$rel"; then
            die "Invalid path in manifest: $rel"
        fi
        if array_contains "$rel" "${RESTORE_RELS[@]:-}"; then
            die "Duplicate path in manifest: $rel"
        fi
        if ! snapshot_entry_matches_kind "$snap" "$rel" "$kind"; then
            die "Snapshot entry does not match its manifest type: $snap/$rel ($kind)"
        fi
        RESTORE_RELS+=("$rel")
        RESTORE_KINDS+=("$kind")
        RESTORE_EXTRAS+=("$extra")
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
