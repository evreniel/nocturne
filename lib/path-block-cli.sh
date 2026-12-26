#!/usr/bin/env bash
# Apply, remove, and report Nocturne PATH blocks.

if [[ -n ${NOCTURNE_PATH_BLOCK_CLI_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_PATH_BLOCK_CLI_LOADED=1

PATH_BLOCK_TARGETS=()

path_block_apply_all() {
    section "Shell PATH"
    PATH_BLOCK_TARGETS=()
    local shell target
    while IFS=$'\t' read -r shell target; do
        PATH_BLOCK_TARGETS+=("$target")
        path_block_apply_file "$shell" "$target" || return 1
    done < <(path_block_shell_targets)
    ((DRY_RUN)) || ok "Managed PATH block is in place for ~/.local/bin."
}

path_block_remove_all() {
    local verbose=${1:-0} target line_rel
    local -a targets=()
    if [[ -f $PATH_BLOCK_STATE ]]; then
        while IFS=$'\t' read -r line_rel _; do
            [[ -n $line_rel ]] || continue
            if ! validate_rel_path "$line_rel"; then
                err "Invalid path in PATH block state: $line_rel"
                return 1
            fi
            case "$line_rel" in
                .bashrc|.zshrc|.config/fish/conf.d/nocturne-path.fish) ;;
                *)
                    err "Unexpected target in PATH block state: $line_rel"
                    return 1
                    ;;
            esac
            targets+=("$HOME/$line_rel")
        done <"$PATH_BLOCK_STATE"
    fi
    for target in "$HOME/.bashrc" "$HOME/.zshrc" \
        "$HOME/.config/fish/conf.d/nocturne-path.fish"; do
        array_contains "$target" "${targets[@]:-}" || targets+=("$target")
    done
    for target in "${targets[@]}"; do
        path_block_remove_file "$target" "$verbose" || return 1
        if ((!DRY_RUN)); then
            rmdir --ignore-fail-on-non-empty -- "$(dirname -- "$target")" 2>/dev/null || true
        fi
    done
    if ((!DRY_RUN)) && [[ -f $PATH_BLOCK_STATE ]]; then
        rm -f -- "$PATH_BLOCK_STATE"
    fi
    return 0
}

path_block_report() {
    local shell target
    section "Shell PATH"
    while IFS=$'\t' read -r shell target; do
        if [[ -f $target && ! -L $target ]] && grep -qxF -- "$PATH_BLOCK_START" "$target" 2>/dev/null; then
            ok "PATH block present: $target"
        elif [[ -L $target ]]; then
            info "PATH block target is a symlink, left untouched: $target"
        else
            info "PATH block missing: $target"
        fi
    done < <(path_block_shell_targets)
    if command -v nocturne >/dev/null 2>&1; then
        ok "nocturne CLI is on PATH: $(command -v nocturne)"
    else
        warn "nocturne CLI is not on PATH; open a new shell or source your shell config."
    fi
    if [[ -d $PATH_BLOCK_BACKUP_DIR ]]; then
        local count
        count=$(find "$PATH_BLOCK_BACKUP_DIR" -maxdepth 1 -type f | wc -l)
        info "Shell rc backups: $count under $PATH_BLOCK_BACKUP_DIR"
    fi
}
