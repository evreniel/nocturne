#!/usr/bin/env bash
# Post-install summary for Nocturne.

if [[ -n ${NOCTURNE_SUMMARY_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_SUMMARY_LOADED=1

print_setup_summary() {
    local theme_summary helper helper_state rc=0 current_shell target_shell
    section "Summary"
    info "Official packages: ${#OFFICIAL_PACKAGES[@]} required"
    info "AUR packages: ${AUR_PACKAGES[*]}"
    helper=$(aur_resolve_helper)
    if aur_helper_installed "$helper"; then
        helper_state="installed"
    else
        helper_state="not installed; installed automatically when needed"
    fi
    info "AUR helper: $helper ($helper_state)"
    info "Dotfile components: ${DOTFILES_PACKAGES[*]}"
    if [[ -n ${SNAPSHOT_DIR:-} ]]; then
        info "Backup path: $SNAPSHOT_DIR"
    else
        info "Backup path: no new snapshot this run ($BACKUP_ROOT)"
    fi
    info "Backup retention: $BACKUP_RETENTION snapshot(s)"
    theme_read_state || rc=$?
    theme_summary="$THEME_STATE_PROFILE ($THEME_STATE_MODE, resolved $THEME_STATE_RESOLVED)"
    ((rc == 1)) && theme_summary+=" [default]"
    info "Theme: $theme_summary"
    info "Wallpaper: $WALLPAPER_PATH"
    info "Animated wallpaper: $WALLPAPER_VIDEO_PATH"
    current_shell=$(default_shell_current 2>/dev/null) || current_shell="unknown"
    target_shell=$(default_shell_target 2>/dev/null) || target_shell="missing"
    info "Login shell: $current_shell (fish: $target_shell)"
    info "Harness: OpenCode, Caveman, RTK, Ponytail"
    info "Harness skills: ${#HARNESS_SKILLS_ALL[@]} required"
    info "Spicetify extensions: ${SPICETIFY_EXTENSIONS[*]}"
    info "Spicetify theme: $SPICETIFY_THEME_NAME"
    info "Spotify no-titlebar shim: $SPOTIFY_NOFRAME_LIB"
    info "CLI wrapper: $HOME/.local/bin/nocturne"
    if ((NOCTURNE_WARNINGS > 0)); then
        info "Warnings: $NOCTURNE_WARNINGS (see messages above)"
    else
        info "Warnings: none"
    fi
    info "Next steps:"
    info "  Start a new Fish session to pick up ~/.local/bin."
    info "  Run: nocturne doctor"
    info "  Switch theme later with: nocturne theme set <profile> <mode>"
}
