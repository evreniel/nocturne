#!/usr/bin/env bash
# PATH block state lookup and removal helpers.

if [[ -n ${NOCTURNE_PATH_BLOCK_REMOVE_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_PATH_BLOCK_REMOVE_LOADED=1

path_block_state_backup_for() {
    local target=$1 rel=${1#"$HOME/"} line_rel line_created line_backup
    [[ -f $PATH_BLOCK_STATE ]] || return 0
    while IFS=$'\t' read -r line_rel line_created line_backup; do
        if [[ $line_rel == "$rel" ]]; then
            printf '%s\n' "$line_backup"
            return 0
        fi
    done <"$PATH_BLOCK_STATE"
    return 0
}

path_block_created_flag_for() {
    local target=$1 rel=${1#"$HOME/"} line_rel line_created line_backup
    [[ -f $PATH_BLOCK_STATE ]] || { printf '0\n'; return 0; }
    while IFS=$'\t' read -r line_rel line_created line_backup; do
        if [[ $line_rel == "$rel" ]]; then
            printf '%s\n' "$line_created"
            return 0
        fi
    done <"$PATH_BLOCK_STATE"
    printf '0\n'
}

path_block_remove_file() {
    local target=$1 verbose=${2:-0} tmp line skip=0 created
    [[ -f $target && ! -L $target ]] || return 0
    grep -qxF -- "$PATH_BLOCK_START" "$target" 2>/dev/null || return 0
    if ((DRY_RUN)); then
        ((verbose)) && info "[dry-run] remove PATH block from $target"
        return 0
    fi
    tmp=$(mktemp) || return 1
    while IFS= read -r line || [[ -n $line ]]; do
        if [[ $line == "$PATH_BLOCK_START" ]]; then
            skip=1
            continue
        fi
        if ((skip)); then
            [[ $line == "$PATH_BLOCK_END" ]] && skip=0
            continue
        fi
        printf '%s\n' "$line" >>"$tmp"
    done <"$target"
    created=$(path_block_created_flag_for "$target")
    if ((created == 1)) && ! grep -q '[^[:space:]]' "$tmp"; then
        rm -f -- "$tmp" "$target"
    else
        chmod --reference="$target" "$tmp" 2>/dev/null || true
        mv -f -- "$tmp" "$target"
    fi
    info "Removed PATH block from $target"
}
