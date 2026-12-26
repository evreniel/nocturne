#!/usr/bin/env bash
# Managed ~/.local/bin PATH block rendering and application.

if [[ -n ${NOCTURNE_PATH_BLOCK_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_PATH_BLOCK_LOADED=1

PATH_BLOCK_START="# >>> nocturne path >>>"
PATH_BLOCK_END="# <<< nocturne path <<<"
PATH_BLOCK_STATE="$STATE_DIR/path-blocks.tsv"
PATH_BLOCK_BACKUP_DIR="$STATE_DIR/shell-backups"

path_block_backup_name() {
    local rel=${1#"$HOME/"}
    printf '%s/%s.bak\n' "$PATH_BLOCK_BACKUP_DIR" "${rel//\//_}"
}

path_block_state_record() {
    local target=$1 created=$2 backup=$3 rel=${1#"$HOME/"} tmp
    ((DRY_RUN)) && return 0
    mkdir -p -- "$STATE_DIR" || return 1
    tmp=$(mktemp "$STATE_DIR/.path-state.XXXXXX") || return 1
    if [[ -f $PATH_BLOCK_STATE ]]; then
        while IFS=$'\t' read -r line_rel line_created line_backup; do
            [[ $line_rel == "$rel" ]] && continue
            printf '%s\t%s\t%s\n' "$line_rel" "$line_created" "$line_backup" >>"$tmp"
        done <"$PATH_BLOCK_STATE"
    fi
    printf '%s\t%s\t%s\n' "$rel" "$created" "$backup" >>"$tmp"
    mv -f -- "$tmp" "$PATH_BLOCK_STATE"
}

path_block_apply_file() {
    local shell=$1 target=$2
    local block_tmp tmp line skip=0 found=0 created=0 backup="-"

    if [[ -L $target ]]; then
        warn "Skipping PATH block in $target: it is a symlink and is left untouched."
        return 0
    fi
    if [[ -e $target && ! -f $target ]]; then
        warn "Skipping PATH block in $target: it is not a regular file."
        return 0
    fi
    if ((DRY_RUN)); then
        info "[dry-run] write PATH block in $target"
        return 0
    fi
    mkdir -p -- "$(dirname -- "$target")" || return 1
    block_tmp=$(mktemp) || return 1
    tmp=$(mktemp) || { rm -f -- "$block_tmp"; return 1; }
    path_block_text "$shell" >"$block_tmp"

    if [[ -f $target ]]; then
        backup=$(path_block_state_backup_for "$target")
        created=$(path_block_created_flag_for "$target")
        [[ -n $backup ]] || backup="-"
        while IFS= read -r line || [[ -n $line ]]; do
            if [[ $line == "$PATH_BLOCK_START" ]]; then
                if ((skip)); then
                    err "Incomplete Nocturne PATH block markers in $target."
                    rm -f -- "$block_tmp" "$tmp"
                    return 1
                fi
                cat -- "$block_tmp" >>"$tmp"
                skip=1
                found=1
                continue
            fi
            if ((skip)); then
                if [[ $line == "$PATH_BLOCK_END" ]]; then skip=0; fi
                continue
            fi
            printf '%s\n' "$line" >>"$tmp"
        done <"$target"
        if ((skip)); then
            err "Incomplete Nocturne PATH block markers in $target."
            rm -f -- "$block_tmp" "$tmp"
            return 1
        fi
        if ((found == 0)); then
            cat -- "$block_tmp" >>"$tmp"
            backup=$(path_block_backup_name "$target")
            mkdir -p -- "$PATH_BLOCK_BACKUP_DIR" || return 1
            cp -p -- "$target" "$backup" || return 1
            created=0
        fi
        if cmp -s -- "$tmp" "$target"; then
            rm -f -- "$block_tmp" "$tmp"
            return 0
        fi
        chmod --reference="$target" "$tmp" 2>/dev/null || true
    else
        created=1
        backup="-"
        cat -- "$block_tmp" >>"$tmp"
        chmod 644 -- "$tmp"
    fi

    if ! mv -f -- "$tmp" "$target"; then
        rm -f -- "$block_tmp" "$tmp"
        return 1
    fi
    rm -f -- "$block_tmp"
    path_block_state_record "$target" "$created" "$backup"
    info "PATH block ready in $target"
}
