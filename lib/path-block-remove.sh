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
        validate_rel_path "$line_rel" || continue
        if [[ $line_rel == "$rel" ]]; then
            [[ -n $line_backup && $line_backup != *$'\t'* ]] || line_backup="-"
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
        validate_rel_path "$line_rel" || continue
        if [[ $line_rel == "$rel" ]]; then
            if [[ $line_created == 1 ]]; then printf '1\n'; else printf '0\n'; fi
            return 0
        fi
    done <"$PATH_BLOCK_STATE"
    printf '0\n'
}

path_block_remove_file() {
    local target=$1 verbose=${2:-0} rc=0 tmp created
    [[ -f $target && ! -L $target ]] || return 0
    grep -qxF -- "$PATH_BLOCK_START" "$target" 2>/dev/null || return 0
    if ((DRY_RUN)); then
        ((verbose)) && info "[dry-run] remove PATH block from $target"
        return 0
    fi
    rc_block_stage_remove "$target" "$PATH_BLOCK_START" "$PATH_BLOCK_END" || rc=$?
    ((rc == 0)) || return 1
    tmp=$RC_BLOCK_TMP
    created=$(path_block_created_flag_for "$target")
    if ((created == 1)) && ! grep -q '[^[:space:]]' "$tmp"; then
        rm -f -- "$tmp"
        rm -f -- "$target" || return 1
    else
        chmod --reference="$target" "$tmp" 2>/dev/null || true
        if ! mv -fT -- "$tmp" "$target"; then
            rm -f -- "$tmp"
            return 1
        fi
    fi
    info "Removed PATH block from $target"
}
