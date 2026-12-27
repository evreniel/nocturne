#!/usr/bin/env bash
# Remove legacy managed PATH and source blocks from v0.1.0 shell rc files.
if [[ -n ${NOCTURNE_SHELL_BLOCK_CLEANUP_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_SHELL_BLOCK_CLEANUP_LOADED=1
LEGACY_PATH_BLOCK_START="# >>> nocturne path >>>"
LEGACY_PATH_BLOCK_END="# <<< nocturne path <<<"
LEGACY_SOURCE_BLOCK_START="# >>> nocturne source >>>"
LEGACY_SOURCE_BLOCK_END="# <<< nocturne source <<<"
LEGACY_PATH_BLOCK_STATE="$STATE_DIR/path-blocks.tsv"
LEGACY_SOURCE_BLOCK_STATE="$STATE_DIR/source-blocks.tsv"
SBC_PATH_TARGETS=()
SBC_PATH_CREATED=()
SBC_SOURCE_TARGETS=()
SBC_SOURCE_CREATED=()
legacy_block_collect() {
    local state_file=$1 kind=$2 rel created target
    local label=${kind,,}
    local -n targets="SBC_${kind}_TARGETS"
    local -n created_targets="SBC_${kind}_CREATED"
    targets=()
    created_targets=()
    if [[ -f $state_file ]]; then
        while IFS=$'\t' read -r rel created _ || [[ -n ${rel:-} ]]; do
            [[ -n $rel ]] || continue
            if ! validate_rel_path "$rel"; then
                err "Invalid path in ${label} block state: $rel"
                return 1
            fi
            if [[ $kind == PATH ]]; then
                case "$rel" in
                    .bashrc|.zshrc|.config/fish/conf.d/nocturne-path.fish) ;;
                    *) err "Unexpected target in PATH block state: $rel"; return 1 ;;
                esac
            else
                case "$rel" in
                    .bashrc|.zshrc) ;;
                    *) err "Unexpected target in source block state: $rel"; return 1 ;;
                esac
            fi
            target="$HOME/$rel"
            array_contains "$target" "${targets[@]:-}" || targets+=("$target")
            if [[ $created == 1 ]]; then
                array_contains "$target" "${created_targets[@]:-}" || created_targets+=("$target")
            fi
        done <"$state_file"
    fi
    local -a defaults=(.bashrc .zshrc)
    [[ $kind == PATH ]] && defaults+=(.config/fish/conf.d/nocturne-path.fish)
    for rel in "${defaults[@]}"; do
        target="$HOME/$rel"
        array_contains "$target" "${targets[@]:-}" || targets+=("$target")
    done
}
legacy_block_remove_file() {
    local target=$1 start=$2 end=$3 rc=0 tmp created=0
    [[ -f $target && ! -L $target ]] || return 0
    grep -qxF -- "$start" "$target" 2>/dev/null || return 0
    if ((DRY_RUN)); then
        info "[dry-run] remove legacy shell block from $target"
        return 0
    fi
    array_contains "$target" "${SBC_PATH_CREATED[@]:-}" "${SBC_SOURCE_CREATED[@]:-}" && created=1
    rc_block_stage_remove "$target" "$start" "$end" || rc=$?
    if ((rc == 2)); then return 0; fi
    ((rc == 0)) || return 1
    tmp=$RC_BLOCK_TMP
    if ! grep -q '[^[:space:]]' "$tmp" &&
        { ((created == 1)) || [[ $target == */.config/fish/conf.d/nocturne-path.fish ]]; }; then
        rm -f -- "$tmp"
        rm -f -- "$target" || return 1
    else
        chmod --reference="$target" "$tmp" 2>/dev/null || true
        if ! mv -fT -- "$tmp" "$target"; then
            rm -f -- "$tmp"
            return 1
        fi
    fi
    info "Removed legacy shell block from $target"
}
legacy_shell_blocks_remove_all() {
    local target
    legacy_block_collect "$LEGACY_PATH_BLOCK_STATE" PATH || return 1
    legacy_block_collect "$LEGACY_SOURCE_BLOCK_STATE" SOURCE || return 1
    for target in "${SBC_PATH_TARGETS[@]}"; do
        legacy_block_remove_file "$target" "$LEGACY_PATH_BLOCK_START" "$LEGACY_PATH_BLOCK_END" || return 1
    done
    for target in "${SBC_SOURCE_TARGETS[@]}"; do
        legacy_block_remove_file "$target" "$LEGACY_SOURCE_BLOCK_START" "$LEGACY_SOURCE_BLOCK_END" || return 1
    done
    if ((!DRY_RUN)); then
        rm -f -- "$LEGACY_PATH_BLOCK_STATE" "$LEGACY_SOURCE_BLOCK_STATE"
        rm -rf -- "$STATE_DIR/shell-backups"
        rmdir --ignore-fail-on-non-empty -- "$HOME/.config/fish/conf.d" 2>/dev/null || true
    fi
    return 0
}
