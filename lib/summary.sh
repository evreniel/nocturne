#!/usr/bin/env bash
# Selection and post-install summaries for Nocturne.

if [[ -n ${NOCTURNE_SUMMARY_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_SUMMARY_LOADED=1

summary_join_components() {
    if ((${#SELECTED_COMPONENTS[@]} == 0)); then
        printf 'none\n'
    else
        selection_components_csv
    fi
}

selection_print_summary() {
    local title=${1:-Install Summary} official aur helper helper_state
    section "$title"
    official=$(selection_join_by_source official)
    aur=$(selection_join_by_source aur)
    info "Core packages: always checked (${CORE_PACKAGES[*]})"
    info "Optional official packages: ${official:-none}"
    info "Optional AUR packages: ${aur:-none}"
    if [[ -n $aur ]]; then
        helper=$(aur_resolve_helper)
        if aur_helper_installed "$helper"; then
            helper_state="installed"
        else
            helper_state="not installed; will be installed automatically"
        fi
        info "AUR helper: $helper ($helper_state)"
    fi
    info "Dotfile components: $(summary_join_components)"
    info "Backup retention: $BACKUP_RETENTION snapshot(s)"
    info "CLI wrapper: $HOME/.local/bin/nocturne with managed PATH block"
}

print_setup_summary() {
    local official aur theme_summary targets
    section "Summary"
    official=$(selection_join_by_source official)
    aur=$(selection_join_by_source aur)
    info "Selected official packages: ${official:-none}"
    info "Selected AUR packages: ${aur:-none}"
    info "Selected components: $(summary_join_components)"
    if [[ -n ${SNAPSHOT_DIR:-} ]]; then
        info "Backup path: $SNAPSHOT_DIR"
    else
        info "Backup path: no new snapshot this run ($BACKUP_ROOT)"
    fi
    info "Backup retention: $BACKUP_RETENTION snapshot(s)"
    local rc=0
    theme_read_state || rc=$?
    theme_summary="$THEME_STATE_PROFILE ($THEME_STATE_MODE, resolved $THEME_STATE_RESOLVED)"
    ((rc == 1)) && theme_summary+=" [default]"
    info "Theme: $theme_summary"
    if ((${#PATH_BLOCK_TARGETS[@]} > 0)); then
        targets=${PATH_BLOCK_TARGETS[*]}
    else
        targets="none"
    fi
    info "PATH block targets: $targets"
    info "CLI wrapper: $HOME/.local/bin/nocturne"
    if ((NOCTURNE_WARNINGS > 0)); then
        info "Warnings: $NOCTURNE_WARNINGS (see messages above)"
    else
        info "Warnings: none"
    fi
    info "Next steps:"
    info "  Open a new shell or source your shell config to pick up ~/.local/bin."
    info "  Run: nocturne doctor"
    info "  Switch theme later with: nocturne theme set <profile> <mode>"
}
