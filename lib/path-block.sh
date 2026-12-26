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
    local target=$1 created=$2 backup=$3 rel tmp
    ((DRY_RUN)) && return 0
    [[ $target == "$HOME/"* ]] || return 1
    rel=${target#"$HOME/"}
    validate_rel_path "$rel" || return 1
    case "$created" in 0|1) ;; *) return 1 ;; esac
    [[ -n $backup && $backup != *$'\t'* && $backup != *$'\n'* ]] || return 1
    mkdir -p -- "$STATE_DIR" || return 1
    tmp=$(mktemp -- "$STATE_DIR/.path-state.XXXXXX") || return 1
    if [[ -f $PATH_BLOCK_STATE ]]; then
        while IFS=$'\t' read -r line_rel line_created line_backup; do
            [[ $line_rel == "$rel" ]] && continue
            validate_rel_path "$line_rel" || continue
            [[ $line_created == 0 || $line_created == 1 ]] || continue
            [[ -n $line_backup && $line_backup != *$'\t'* ]] || line_backup="-"
            printf '%s\t%s\t%s\n' "$line_rel" "$line_created" "$line_backup" >>"$tmp" ||
                { rm -f -- "$tmp"; return 1; }
        done <"$PATH_BLOCK_STATE" || { rm -f -- "$tmp"; return 1; }
    fi
    if ! printf '%s\t%s\t%s\n' "$rel" "$created" "$backup" >>"$tmp" ||
        ! mv -fT -- "$tmp" "$PATH_BLOCK_STATE"; then
        rm -f -- "$tmp"
        return 1
    fi
}

path_block_apply_file() {
    local shell=$1 target=$2
    local block tmp created=0 backup="-" existing_backup existing_created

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
    block=$(path_block_text "$shell") || return 1
    existing_backup=$(path_block_state_backup_for "$target")
    existing_created=$(path_block_created_flag_for "$target")
    [[ -n $existing_backup ]] || existing_backup="-"
    if ! rc_block_stage_apply "$target" "$block" "$PATH_BLOCK_START" "$PATH_BLOCK_END"; then
        return 1
    fi
    tmp=$RC_BLOCK_TMP
    if ((RC_BLOCK_FOUND == 0)); then
        if [[ -f $target ]]; then
            backup=$(path_block_backup_name "$target")
            mkdir -p -- "$PATH_BLOCK_BACKUP_DIR" || { rm -f -- "$tmp"; return 1; }
            if [[ ! -e $backup && ! -L $backup ]]; then
                cp -p -- "$target" "$backup" || { rm -f -- "$tmp"; return 1; }
            fi
            created=0
        else
            created=1
            backup="-"
        fi
    else
        backup=$existing_backup
        created=$existing_created
    fi

    if [[ -f $target ]]; then
        if cmp -s -- "$tmp" "$target"; then
            rm -f -- "$tmp"
            return 0
        fi
        chmod --reference="$target" "$tmp" 2>/dev/null || true
    else
        chmod 644 -- "$tmp"
    fi

    if ! mv -fT -- "$tmp" "$target"; then
        rm -f -- "$tmp"
        return 1
    fi
    if ! path_block_state_record "$target" "$created" "$backup"; then
        err "Could not record PATH block state for $target."
        return 1
    fi
    info "PATH block ready in $target"
}
