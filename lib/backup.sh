#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared globals are consumed by other modules.
# Backup snapshots and pending conflict tracking for Nocturne.

if [[ -n ${NOCTURNE_BACKUP_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_BACKUP_LOADED=1

PENDING_RELS=()
PENDING_KINDS=()
PENDING_EXTRAS=()
SNAPSHOT_DIR=""

pending_contains() {
    local needle=$1 item
    for item in "${PENDING_RELS[@]}"; do
        [[ $item == "$needle" ]] && return 0
    done
    return 1
}

pending_add() {
    local rel=$1 kind=$2 extra=${3:--}
    validate_rel_path "$rel" || die "Invalid pending path: $rel"
    case "$kind" in
        file|dir|symlink) ;;
        *) die "Invalid pending entry type: $kind" ;;
    esac
    PENDING_RELS+=("$rel")
    PENDING_KINDS+=("$kind")
    PENDING_EXTRAS+=("$extra")
}

pending_reset() {
    PENDING_RELS=(); PENDING_KINDS=(); PENDING_EXTRAS=()
}

pending_extra_safe() {
    local extra=${1:--}
    extra=${extra//$'\t'/ }
    extra=${extra//$'\n'/ }
    extra=${extra//$'\r'/ }
    [[ -n $extra ]] || extra="-"
    printf '%s\n' "$extra"
}

backup_snapshots_sorted() {
    local dir
    [[ -d $BACKUP_ROOT ]] || return 0
    while IFS= read -r dir; do
        [[ -f $dir/manifest.tsv && -r $dir/manifest.tsv && ! -L $dir/manifest.tsv ]] || continue
        printf '%s\n' "$dir"
    done < <(find "$BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d | LC_ALL=C sort)
}

backup_latest_normal() {
    local dir base latest=""
    while IFS= read -r dir; do
        base=${dir##*/}
        [[ $base == *-pre-restore || $base == *-pre-restore-[0-9]* ]] && continue
        latest=$dir
    done < <(backup_snapshots_sorted)
    [[ -n $latest ]] || return 1
    printf '%s\n' "$latest"
}

next_snapshot_path() {
    local suffix=${1:-} stamp base candidate n=1
    stamp=$(date +%Y%m%d-%H%M%S)
    base="$BACKUP_ROOT/${stamp}${suffix}"
    candidate=$base
    while [[ -e $candidate || -L $candidate ]]; do
        candidate="${base}-${n}"
        n=$((n + 1))
    done
    printf '%s\n' "$candidate"
}

write_pending_manifest() {
    local snap=$1 i extra tmp
    [[ $snap == "$BACKUP_ROOT"/* ]] || return 1
    for ((i = 0; i < ${#PENDING_RELS[@]}; i++)); do
        validate_rel_path "${PENDING_RELS[$i]}" || return 1
        case "${PENDING_KINDS[$i]}" in file|dir|symlink) ;; *) return 1 ;; esac
    done
    mkdir -p -- "$snap" || return 1
    tmp=$(mktemp -- "$snap/.manifest.XXXXXX") || return 1
    {
        for ((i = 0; i < ${#PENDING_RELS[@]}; i++)); do
            extra=$(pending_extra_safe "${PENDING_EXTRAS[$i]}")
            printf '%s\t%s\t%s\n' "${PENDING_KINDS[$i]}" "${PENDING_RELS[$i]}" "$extra"
        done
    } >"$tmp" || { rm -f -- "$tmp"; return 1; }
    if ! chmod 644 -- "$tmp" || ! mv -fT -- "$tmp" "$snap/manifest.tsv"; then
        rm -f -- "$tmp"
        return 1
    fi
}

move_pending_entries_back() {
    local snap=$1 limit=$2 i rel dest parent
    for ((i = limit - 1; i >= 0; i--)); do
        rel=${PENDING_RELS[$i]}
        validate_rel_path "$rel" || return 1
        dest="$HOME/$rel"
        if [[ -e $snap/$rel || -L $snap/$rel ]]; then
            parent=$(dirname -- "$dest")
            mkdir -p -- "$parent" || return 1
            [[ ! -e $dest && ! -L $dest ]] || return 1
            mv -T -- "$snap/$rel" "$dest" || return 1
        fi
    done
    return 0
}

move_pending_entries() {
    local snap=$1 i rel source dest moved=0
    for ((i = 0; i < ${#PENDING_RELS[@]}; i++)); do
        rel=${PENDING_RELS[$i]}
        source="$HOME/$rel"
        dest="$snap/$rel"
        if ! validate_rel_path "$rel" ||
            ! mkdir -p -- "$(dirname -- "$dest")" ||
            [[ ! -e $source && ! -L $source ]] || [[ -e $dest || -L $dest ]] ||
            ! mv -T -- "$source" "$dest"; then
            move_pending_entries_back "$snap" "$moved" || true
            return 1
        fi
        moved=$((moved + 1))
    done
    return 0
}

backup_pending_conflicts() {
    local snap
    snap=$(next_snapshot_path "") || return 1
    if ! write_pending_manifest "$snap"; then
        snapshot_cleanup_empty "$snap" || true
        return 1
    fi
    if ! move_pending_entries "$snap"; then
        snapshot_cleanup_empty "$snap" &&
            err "Could not move every conflicting entry; changes were reversed." && return 1
        err "Could not move every conflicting entry. Snapshot kept at $snap"
        return 1
    fi
    printf '%s\n' "$snap"
}
