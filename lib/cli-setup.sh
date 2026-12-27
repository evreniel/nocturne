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
    if ! theme_prepare_for_setup; then
        die "Theme setup failed. Dotfiles are installed, but generated theme files could not be written."
    fi
    theme_sync_noctalia_after_setup
    if ! source_block_apply_all; then
        die "Could not update the managed shell source blocks."
    fi
    if ! path_block_apply_all; then
        die "Could not update the managed shell PATH block."
    fi
    print_setup_summary
}
