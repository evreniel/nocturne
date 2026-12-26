#!/usr/bin/env bash
# Apply, remove, and report managed shell source blocks.

if [[ -n ${NOCTURNE_SOURCE_BLOCK_CLI_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_SOURCE_BLOCK_CLI_LOADED=1

source_block_state_record() {
    local target=$1 created=$2 backup=$3 rel tmp
    ((DRY_RUN)) && return 0
    [[ $target == "$HOME/"* ]] || return 1
    rel=${target#"$HOME/"}
    validate_rel_path "$rel" || return 1
    case "$created" in 0|1) ;; *) return 1 ;; esac
    [[ -n $backup && $backup != *$'\t'* && $backup != *$'\n'* ]] || return 1
    mkdir -p -- "$STATE_DIR" || return 1
    tmp=$(mktemp -- "$STATE_DIR/.source-state.XXXXXX") || return 1
    if [[ -f $SOURCE_STATE_FILE ]]; then
        while IFS=$'\t' read -r line_rel line_created line_backup; do
            [[ $line_rel == "$rel" ]] && continue
            validate_rel_path "$line_rel" || continue
            [[ $line_created == 0 || $line_created == 1 ]] || continue
            [[ -n $line_backup && $line_backup != *$'\t'* ]] || line_backup="-"
            printf '%s\t%s\t%s\n' "$line_rel" "$line_created" "$line_backup" >>"$tmp" ||
                { rm -f -- "$tmp"; return 1; }
        done <"$SOURCE_STATE_FILE" || { rm -f -- "$tmp"; return 1; }
    fi
    if ! printf '%s\t%s\t%s\n' "$rel" "$created" "$backup" >>"$tmp" ||
        ! mv -fT -- "$tmp" "$SOURCE_STATE_FILE"; then
        rm -f -- "$tmp"
        return 1
    fi
}

source_block_state_field() {
    local target=$1 field=$2 rel=${1#"$HOME/"} line_rel line_created line_backup
    if [[ -f $SOURCE_STATE_FILE ]]; then
        while IFS=$'\t' read -r line_rel line_created line_backup; do
            validate_rel_path "$line_rel" || continue
            if [[ $line_rel == "$rel" ]]; then
                case "$field" in
                    created)
                        if [[ $line_created == 1 ]]; then printf '1\n'; else printf '0\n'; fi
                        ;;
                    backup)
                        [[ -n $line_backup && $line_backup != *$'\t'* ]] || line_backup="-"
                        printf '%s\n' "$line_backup"
                        ;;
                esac
                return 0
            fi
        done <"$SOURCE_STATE_FILE"
    fi
    case "$field" in
        created) printf '0\n' ;;
        backup) printf '-\n' ;;
    esac
}

SOURCE_STATE_FILE="$STATE_DIR/source-blocks.tsv"

SOURCE_BLOCK_TARGETS=()

source_block_apply_all() {
    SOURCE_BLOCK_TARGETS=()
    local shell target applied=0
    while IFS=$'\t' read -r shell target; do
        SOURCE_BLOCK_TARGETS+=("$target")
        source_block_apply_file "$shell" "$target" || return 1
        applied=1
    done < <(source_block_shell_targets)
    if ((!DRY_RUN && applied)); then
        ok "Managed shell source blocks are in place."
    fi
    return 0
}

source_block_remove_file() {
    local target=$1 verbose=${2:-0} rc=0 tmp created
    [[ -f $target && ! -L $target ]] || return 0
    grep -qxF -- "$SOURCE_BLOCK_START" "$target" 2>/dev/null || return 0
    if ((DRY_RUN)); then
        ((verbose)) && info "[dry-run] remove source block from $target"
        return 0
    fi
    rc_block_stage_remove "$target" "$SOURCE_BLOCK_START" "$SOURCE_BLOCK_END" || rc=$?
    ((rc == 0)) || return 1
    tmp=$RC_BLOCK_TMP
    created=$(source_block_state_field "$target" created)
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
    info "Removed source block from $target"
}

source_block_remove_all() {
    local verbose=${1:-0} target line_rel
    local -a targets=()
    if [[ -f $SOURCE_STATE_FILE ]]; then
        while IFS=$'\t' read -r line_rel _; do
            [[ -n $line_rel ]] || continue
            if ! validate_rel_path "$line_rel"; then
                err "Invalid path in source block state: $line_rel"
                return 1
            fi
            case "$line_rel" in
                .bashrc|.zshrc) ;;
                *)
                    err "Unexpected target in source block state: $line_rel"
                    return 1
                    ;;
            esac
            targets+=("$HOME/$line_rel")
        done <"$SOURCE_STATE_FILE"
    fi
    for target in "$HOME/.bashrc" "$HOME/.zshrc"; do
        array_contains "$target" "${targets[@]:-}" || targets+=("$target")
    done
    for target in "${targets[@]}"; do
        source_block_remove_file "$target" "$verbose" || return 1
    done
    if ((!DRY_RUN)) && [[ -f $SOURCE_STATE_FILE ]]; then
        rm -f -- "$SOURCE_STATE_FILE"
    fi
    return 0
}

source_block_report() {
    section "Shell Config"
    local shell target
    while IFS=$'\t' read -r shell target; do
        if [[ -f $target && ! -L $target ]] && grep -qxF -- "$SOURCE_BLOCK_START" "$target" 2>/dev/null; then
            ok "source block present: $target"
        elif [[ -L $target ]]; then
            info "source block target is a symlink, left untouched: $target"
        else
            info "source block missing: $target"
        fi
    done < <(source_block_shell_targets)
}
