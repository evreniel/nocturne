#!/usr/bin/env bash
# Apply, remove, and report managed shell source blocks.

if [[ -n ${NOCTURNE_SOURCE_BLOCK_CLI_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_SOURCE_BLOCK_CLI_LOADED=1

source_block_state_record() {
    local target=$1 created=$2 backup=$3 rel=${1#"$HOME/"} tmp
    ((DRY_RUN)) && return 0
    mkdir -p -- "$STATE_DIR" || return 1
    tmp=$(mktemp "$STATE_DIR/.source-state.XXXXXX") || return 1
    if [[ -f $SOURCE_STATE_FILE ]]; then
        while IFS=$'\t' read -r line_rel line_created line_backup; do
            [[ $line_rel == "$rel" ]] && continue
            printf '%s\t%s\t%s\n' "$line_rel" "$line_created" "$line_backup" >>"$tmp"
        done <"$SOURCE_STATE_FILE"
    fi
    printf '%s\t%s\t%s\n' "$rel" "$created" "$backup" >>"$tmp"
    mv -f -- "$tmp" "$SOURCE_STATE_FILE"
}

source_block_state_field() {
    local target=$1 field=$2 rel=${1#"$HOME/"} line_rel line_created line_backup
    if [[ -f $SOURCE_STATE_FILE ]]; then
        while IFS=$'\t' read -r line_rel line_created line_backup; do
            if [[ $line_rel == "$rel" ]]; then
                case "$field" in
                    created) printf '%s\n' "$line_created" ;;
                    backup) printf '%s\n' "$line_backup" ;;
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
    local target=$1 verbose=${2:-0} tmp line skip=0 created
    [[ -f $target && ! -L $target ]] || return 0
    grep -qxF -- "$SOURCE_BLOCK_START" "$target" 2>/dev/null || return 0
    if ((DRY_RUN)); then
        ((verbose)) && info "[dry-run] remove source block from $target"
        return 0
    fi
    tmp=$(mktemp) || return 1
    while IFS= read -r line || [[ -n $line ]]; do
        if [[ $line == "$SOURCE_BLOCK_START" ]]; then
            skip=1
            continue
        fi
        if ((skip)); then
            [[ $line == "$SOURCE_BLOCK_END" ]] && skip=0
            continue
        fi
        printf '%s\n' "$line" >>"$tmp"
    done <"$target"
    created=$(source_block_state_field "$target" created)
    if ((created == 1)) && ! grep -q '[^[:space:]]' "$tmp"; then
        rm -f -- "$tmp" "$target"
    else
        chmod --reference="$target" "$tmp" 2>/dev/null || true
        mv -f -- "$tmp" "$target"
    fi
    info "Removed source block from $target"
}

source_block_remove_all() {
    local verbose=${1:-0} target line_rel
    local -a targets=()
    if [[ -f $SOURCE_STATE_FILE ]]; then
        while IFS=$'\t' read -r line_rel _; do
            [[ -n $line_rel ]] || continue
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
