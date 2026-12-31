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
        info "Existing configs to back up before installing:"
        print_conflict_summary
    else
        info "No conflicting files found."
    fi

    if ((DRY_RUN)); then
        if ((${#PENDING_RELS[@]} > 0)); then
            printf '  [dry-run] backup snapshot under %s\n' "$BACKUP_ROOT/<timestamp>"
        fi
        ensure_parent_dirs
        install_managed_files
        info "[dry-run] validate installed configs with niri and noctalia"
        return 0
    fi

    SNAPSHOT_DIR=""
    if ((${#PENDING_RELS[@]} > 0)); then
        if ! SNAPSHOT_DIR=$(backup_pending_conflicts); then
            SNAPSHOT_DIR=""
            die "Could not back up existing configs. Nothing was installed."
        fi
        ok "Backed up existing configs to $SNAPSHOT_DIR"
    fi

    if ! ensure_parent_dirs; then
        rollback_setup "$SNAPSHOT_DIR"
        die "Could not create config directories."
    fi
    if ! install_managed_files; then
        rollback_setup "$SNAPSHOT_DIR"
        die "Could not install managed configs. Previous configs were restored."
    fi
    if ! verify_managed_files; then
        rollback_setup "$SNAPSHOT_DIR"
        die "Installed files did not match the expected content. Previous configs were restored."
    fi
    if ! validate_installed_configs; then
        rollback_setup "$SNAPSHOT_DIR"
        die "Config validation failed. Previous configs were restored."
    fi
    if ! managed_write_state; then
        rollback_setup "$SNAPSHOT_DIR"
        die "Could not record the installed file state. Previous configs were restored."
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
        info "[dry-run] remove Nocturne managed files from $HOME"
        remove_managed_files 1
        spotify_noframe_remove || true
        gtk_theme_remove
        sddm_remove
        default_shell_restore || true
        return 0
    fi

    if ! remove_managed_files 0; then
        die "Could not remove some managed files."
    fi
    if ((REMOVED_COUNT == 0)); then
        info "No Nocturne managed files found."
    else
        prune_empty_dirs
        ok "Removed $REMOVED_COUNT Nocturne managed file(s)."
    fi
    managed_state_clear
    managed_root_clear
    if ! spotify_noframe_remove; then
        warn "Could not fully remove the Spotify launcher override or no-titlebar shim."
    fi
    gtk_theme_remove
    if ! sddm_remove; then
        warn "Could not fully remove the Nocturne SDDM theme or restore its backup."
    fi
    if ! default_shell_restore; then
        warn "Could not restore the login shell."
    fi
    info "User files and backups in $BACKUP_ROOT were left untouched."
}
