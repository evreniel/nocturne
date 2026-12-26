#!/usr/bin/env bash
# Managed shell source blocks for isolated Nocturne shell configs.

if [[ -n ${NOCTURNE_SOURCE_BLOCK_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_SOURCE_BLOCK_LOADED=1

SOURCE_BLOCK_START="# >>> nocturne source >>>"
SOURCE_BLOCK_END="# <<< nocturne source <<<"
SOURCE_BLOCK_BACKUP_DIR="$STATE_DIR/shell-backups"

source_block_target_for() {
    case "$1" in
        bash) printf '%s\n' "$HOME/.bashrc" ;;
        zsh) printf '%s\n' "$HOME/.zshrc" ;;
        *) return 1 ;;
    esac
}

source_block_selected_shells() {
    local id
    for id in bash zsh; do
        array_contains "$id" "${DOTFILES_PACKAGES[@]:-}" && printf '%s\n' "$id"
    done
}

source_block_shell_targets() {
    local shell target
    while IFS= read -r shell; do
        target=$(source_block_target_for "$shell") || continue
        printf '%s\t%s\n' "$shell" "$target"
    done < <(source_block_selected_shells | sort -u)
}

source_block_config_rel() {
    case "$1" in
        bash) printf '.config/nocturne/bash/bashrc\n' ;;
        zsh) printf '.config/nocturne/zsh/zshrc\n' ;;
        *) return 1 ;;
    esac
}

source_block_text() {
    local shell=$1 rel
    rel=$(source_block_config_rel "$shell") || return 1
    cat <<EOF
# >>> nocturne source >>>
if [ -r "\$HOME/$rel" ]; then
    . "\$HOME/$rel"
fi
# <<< nocturne source <<<
EOF
}

source_block_backup_name() {
    local rel=${1#"$HOME/"}
    printf '%s/%s.source.bak\n' "$SOURCE_BLOCK_BACKUP_DIR" "${rel//\//_}"
}

source_block_apply_file() {
    local shell=$1 target=$2
    local block_tmp tmp line skip=0 found=0 created=0 backup="-"
    if [[ -L $target ]]; then
        warn "Skipping source block in $target: it is a symlink and is left untouched."
        return 0
    fi
    if [[ -e $target && ! -f $target ]]; then
        warn "Skipping source block in $target: it is not a regular file."
        return 0
    fi
    if ((DRY_RUN)); then
        info "[dry-run] write Nocturne source block in $target"
        return 0
    fi
    mkdir -p -- "$(dirname -- "$target")" || return 1
    block_tmp=$(mktemp) || return 1
    tmp=$(mktemp) || { rm -f -- "$block_tmp"; return 1; }
    if ! source_block_text "$shell" >"$block_tmp"; then
        rm -f -- "$block_tmp" "$tmp"
        return 1
    fi

    if [[ -f $target ]]; then
        backup=$(source_block_state_field "$target" backup)
        created=$(source_block_state_field "$target" created)
        [[ -n $backup ]] || backup="-"
        while IFS= read -r line || [[ -n $line ]]; do
            if [[ $line == "$SOURCE_BLOCK_START" ]]; then
                if ((skip)); then
                    err "Incomplete Nocturne source block markers in $target."
                    rm -f -- "$block_tmp" "$tmp"
                    return 1
                fi
                cat -- "$block_tmp" >>"$tmp"
                skip=1
                found=1
                continue
            fi
            if ((skip)); then
                [[ $line == "$SOURCE_BLOCK_END" ]] && skip=0
                continue
            fi
            printf '%s\n' "$line" >>"$tmp"
        done <"$target"
        if ((skip)); then
            err "Incomplete Nocturne source block markers in $target."
            rm -f -- "$block_tmp" "$tmp"
            return 1
        fi
        if ((found == 0)); then
            cat -- "$block_tmp" >>"$tmp"
            backup=$(source_block_backup_name "$target")
            mkdir -p -- "$SOURCE_BLOCK_BACKUP_DIR" || return 1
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
    source_block_state_record "$target" "$created" "$backup"
    info "Source block ready in $target"
}
