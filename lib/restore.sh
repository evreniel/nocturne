#!/usr/bin/env bash
# Backup snapshot resolution and dotfile restore logic for Nocturne.

if [[ -n ${NOCTURNE_RESTORE_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_RESTORE_LOADED=1

resolve_snapshot() {
    local requested=${1:-} candidate latest="" root_real candidate_real rel
    if [[ -n $requested ]]; then
        if [[ $requested == */* ]]; then
            candidate=$requested
        else
            valid_name_token "$requested" || die "Invalid backup snapshot name: $requested"
            candidate="$BACKUP_ROOT/$requested"
        fi
        [[ -d $BACKUP_ROOT && ! -L $BACKUP_ROOT ]] || die "Backup snapshot not found: $requested"
        root_real=$(readlink -f -- "$BACKUP_ROOT") || die "Cannot resolve $BACKUP_ROOT"
        candidate_real=$(readlink -f -- "$candidate" 2>/dev/null) ||
            die "Backup snapshot not found: $requested"
        rel=${candidate_real#"$root_real"/}
        if [[ $candidate_real != "$root_real"/* || -z $rel || $rel == */* ||
            -L $candidate || ! -d $candidate || ! -f $candidate/manifest.tsv ||
            -L $candidate/manifest.tsv ]]; then
            die "Backup snapshot must be a snapshot directory inside $BACKUP_ROOT: $requested"
        fi
        printf '%s\n' "$BACKUP_ROOT/$rel"
        return 0
    fi
    if latest=$(backup_latest_normal); then
        printf '%s\n' "$latest"
        return 0
    fi
    die "No backup snapshots found in $BACKUP_ROOT."
}

restore_config_targets_valid() {
    local rel
    local -a roots=(.config .local)
    if [[ ! -w $HOME ]]; then
        die "$HOME is not writable. Fix permissions and rerun restore."
    fi
    for rel in "${roots[@]}"; do
        if [[ -L $HOME/$rel || ( -e $HOME/$rel && ! -d $HOME/$rel ) ||
            ( -d $HOME/$rel && ! -w $HOME/$rel ) ]]; then
            die "$HOME/$rel must be a writable real directory. Fix it before restoring."
        fi
    done
}

restore_dotfiles() {
    local requested=${1:-} snap pre_snap="" copied=0 had_links
    section "Restore"
    check_xdg_config_home
    load_managed_paths
    snap=$(resolve_snapshot "$requested")
    load_restore_snapshot "$snap"

    info "Snapshot: $snap"
    local i rel target source dest
    if ((DRY_RUN)); then
        for ((i = 0; i < ${#RESTORE_RELS[@]}; i++)); do
            rel=${RESTORE_RELS[$i]}
            target="$HOME/$rel"
            if [[ -L $target ]] && is_owned_link "$target" "$(managed_source_for "$rel")"; then
                info "[dry-run] replace managed link $target with snapshot/$rel"
            elif [[ -e $target || -L $target ]]; then
                info "[dry-run] back up current $target, then restore snapshot/$rel"
            else
                info "[dry-run] restore snapshot/$rel -> $target"
            fi
        done
        return 0
    fi

    restore_config_targets_valid
    if ! remove_owned_links 0; then
        die "Could not remove current Nocturne symlinks."
    fi
    had_links=$REMOVED_COUNT
    prune_empty_dirs
    scan_restore_displacements
    check_target_writability

    if ((${#PENDING_RELS[@]} > 0)); then
        info "Current files at restore targets will be preserved:"
        print_conflict_summary
        pre_snap=$(next_snapshot_path "-pre-restore") || die "Could not prepare a pre-restore backup."
        if ! write_pending_manifest "$pre_snap"; then
            rm -f -- "$pre_snap/manifest.tsv" 2>/dev/null || true
            rmdir -- "$pre_snap" 2>/dev/null || true
            die "Could not write the pre-restore manifest."
        fi
        if ! move_pending_entries "$pre_snap"; then
            die "Could not move current files into the pre-restore backup. Snapshot kept at $pre_snap"
        fi
        ok "Current files backed up to $pre_snap"
    fi

    for ((i = 0; i < ${#RESTORE_RELS[@]}; i++)); do
        rel=${RESTORE_RELS[$i]}
        source="$snap/$rel"
        dest="$HOME/$rel"
        mkdir -p -- "$(dirname -- "$dest")" || break
        cp -aT -- "$source" "$dest" || break
        copied=$((copied + 1))
    done

    if ((copied != ${#RESTORE_RELS[@]})); then
        err "Restore failed after $copied of ${#RESTORE_RELS[@]} entries. Rolling back."
        local j removed_target
        for ((j = copied - 1; j >= 0; j--)); do
            removed_target="$HOME/${RESTORE_RELS[$j]}"
            rm -rf -- "$removed_target"
        done
        prune_empty_dirs
        if [[ -n $pre_snap ]]; then
            if move_pending_entries_back "$pre_snap" "${#PENDING_RELS[@]}"; then
                if snapshot_cleanup_empty "$pre_snap"; then
                    info "Current files restored from pre-restore backup."
                else
                    err "Current files restored. Pre-restore backup kept at $pre_snap"
                fi
            else
                err "Could not restore current files. Pre-restore backup kept at $pre_snap"
            fi
        fi
        if ((had_links > 0 && ${#DOTFILES_PACKAGES[@]} > 0)) &&
            stow --no-folding -d "$NOCTURNE_ROOT/stow" -t "$HOME" -R "${DOTFILES_PACKAGES[@]}" >/dev/null 2>&1 &&
            link_extra_managed >/dev/null 2>&1; then
            info "Nocturne symlinks restored."
        fi
        exit 1
    fi

    ok "Restored ${#RESTORE_RELS[@]} entry/entries from $snap"
    if [[ -n $pre_snap ]]; then
        info "Previous files at those paths are kept at $pre_snap"
    fi
    local -a protected=("$snap")
    [[ -n $pre_snap ]] && protected+=("$pre_snap")
    prune_backups "$BACKUP_RETENTION" "${protected[@]}" || warn "Could not rotate old backup snapshots."
}
