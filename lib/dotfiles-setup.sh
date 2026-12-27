#!/usr/bin/env bash
# Dotfile setup and uninstall orchestration.

if [[ -n ${NOCTURNE_DOTFILES_SETUP_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_DOTFILES_SETUP_LOADED=1

setup_dotfiles() {
    section "Dotfiles"
    check_xdg_config_home
    load_managed_paths
    legacy_migrate || die "Could not remove legacy Nocturne links."
    scan_setup_conflicts
    check_target_writability

    if ((${#PENDING_RELS[@]} > 0)); then
        info "Existing configs to back up before linking:"
        print_conflict_summary
    else
        info "No conflicting files found."
    fi

    if ((DRY_RUN)); then
        if ((${#PENDING_RELS[@]} > 0)); then
            printf '  [dry-run] backup snapshot under %s\n' "$BACKUP_ROOT/<timestamp>"
        fi
        ensure_parent_dirs
        stow_apply
        link_extra_managed
        info "[dry-run] validate installed configs with niri and noctalia"
        return 0
    fi

    if ((${#DOTFILES_PACKAGES[@]} > 0)) && ! command -v stow >/dev/null 2>&1; then
        die "GNU Stow is required to install the dotfiles."
    fi

    SNAPSHOT_DIR=""
    if ((${#PENDING_RELS[@]} > 0)); then
        if ! SNAPSHOT_DIR=$(backup_pending_conflicts); then
            SNAPSHOT_DIR=""
            die "Could not back up existing configs. Nothing was linked."
        fi
        ok "Backed up existing configs to $SNAPSHOT_DIR"
    fi

    if ! ensure_parent_dirs; then
        rollback_setup "$SNAPSHOT_DIR"
        die "Could not create config directories."
    fi
    if ! stow_apply; then
        rollback_setup "$SNAPSHOT_DIR"
        die "stow failed. Previous configs were restored."
    fi
    if ! link_extra_managed; then
        rollback_setup "$SNAPSHOT_DIR"
        die "Could not install Nocturne CLI links. Previous configs were restored."
    fi
    if ! verify_managed_links; then
        rollback_setup "$SNAPSHOT_DIR"
        die "Nocturne did not create the expected symlinks. Previous configs were restored."
    fi
    if ! validate_installed_configs; then
        rollback_setup "$SNAPSHOT_DIR"
        die "Config validation failed. Previous configs were restored."
    fi

    if [[ -n $SNAPSHOT_DIR ]]; then
        prune_backups "$BACKUP_RETENTION" "$SNAPSHOT_DIR" || warn "Could not rotate old backup snapshots."
    fi
    ok "Dotfiles installed."
    print_next_steps
}

uninstall_dotfiles() {
    section "Uninstall"
    check_xdg_config_home
    load_managed_paths
    legacy_migrate || die "Could not remove legacy Nocturne links."

    if ((DRY_RUN)); then
        info "[dry-run] remove Nocturne symlinks from $HOME"
        remove_owned_links 1
        path_block_remove_all 1
        source_block_remove_all 1
        gtk_theme_remove
        sddm_remove
        return 0
    fi

    if ! remove_owned_links 0; then
        die "Could not remove some symlinks."
    fi
    if ((REMOVED_COUNT == 0)); then
        info "No Nocturne symlinks found."
    else
        prune_empty_dirs
        ok "Removed $REMOVED_COUNT Nocturne symlink(s)."
    fi
    path_block_remove_all 0 || die "Could not remove some shell PATH blocks."
    source_block_remove_all 0 || die "Could not remove some shell source blocks."
    gtk_theme_remove
    if ! sddm_remove; then
        warn "Could not fully remove the Nocturne SDDM theme or restore its backup."
    fi
    info "User files and backups in $BACKUP_ROOT were left untouched."
}
