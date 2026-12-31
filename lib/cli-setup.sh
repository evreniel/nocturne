#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared globals are consumed by other modules.
# Setup command orchestration for the Nocturne CLI.

if [[ -n ${NOCTURNE_CLI_SETUP_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_CLI_SETUP_LOADED=1

setup_apply_options() {
    if ((HAS_PROFILE)); then
        profile_load "$FLAG_PROFILE"
    fi
    if ((HAS_RETENTION)); then
        retention_set "$FLAG_BACKUP_RETENTION"
    fi
    if ((HAS_SAVE_PROFILE)); then
        profile_save "$FLAG_SAVE_PROFILE" || die "Could not save install profile $FLAG_SAVE_PROFILE."
    fi
}

cmd_setup() {
    (($# == 0)) || die "unexpected argument: ${1}"
    if ((EUID == 0)); then
        die "Do not run setup as root. Run it as your user; sudo is used only for packages."
    fi
    check_xdg_config_home
    retention_apply_defaults
    setup_apply_options

    setup_packages
    if ((!SKIP_PACKAGES)); then
        setup_aur
    fi
    setup_dotfiles
    if ! setup_harness; then
        die "Harness setup failed. Dotfiles are installed, but OpenCode, Caveman, RTK, Ponytail, or mandatory skills could not be configured."
    fi
    if ! setup_spicetify; then
        die "Spicetify setup failed. Dotfiles and harness are installed, but extensions, the Nocturne theme, or Spotify titlebar removal could not be configured."
    fi
    if ! theme_prepare_for_setup; then
        die "Theme setup failed. Dotfiles are installed, but generated theme files could not be written."
    fi
    theme_sync_noctalia_after_setup
    if ! wallpaper_install; then
        die "Default wallpaper installation failed. Dotfiles and theme are installed, but $WALLPAPER_PATH could not be written."
    fi
    if ! wallpaper_video_install; then
        die "Animated wallpaper installation failed. Dotfiles and theme are installed, but $WALLPAPER_VIDEO_PATH could not be written."
    fi
    wallpaper_sync_noctalia_after_setup
    if ! noctalia_clear_state_overrides; then
        warn "Saved Noctalia overrides could not be cleared; shipped config still applies to fresh sessions."
    fi
    if ! wallpaper_mpvpaper_assign; then
        die "Animated wallpaper assignment failed. Wallpapers are installed, but $WALLPAPER_MPVPAPER_STATE/assignments.json could not be written."
    fi
    if command -v sddm >/dev/null 2>&1; then
        if ! sddm_setup; then
            die "SDDM setup failed. Dotfiles, theme, and wallpaper are installed, but the SDDM theme or service could not be applied."
        fi
    else
        section "Display Manager"
        info "SDDM not installed; skipping SDDM theme setup."
    fi
    default_shell_apply
    print_setup_summary
}
