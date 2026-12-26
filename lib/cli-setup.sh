#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared globals are consumed by other modules.
# Setup command orchestration for the Nocturne CLI.

if [[ -n ${NOCTURNE_CLI_SETUP_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_CLI_SETUP_LOADED=1

setup_should_use_wizard() {
    ((WIZARD_FORCE)) && return 0
    ((WIZARD_DISABLE)) && return 1
    ((SKIP_PACKAGES)) && return 1
    ((HAS_PACKAGES || HAS_GROUPS || HAS_COMPONENTS || HAS_PROFILE ||
        HAS_SAVE_PROFILE || HAS_AUR_HELPER || HAS_RETENTION)) && return 1
    [[ -t 0 && -t 1 ]]
}

setup_validate_flags() {
    local use_wizard=$1
    if ((use_wizard)); then
        if ((HAS_PROFILE)); then
            die "--wizard cannot be combined with --profile."
        fi
        if ((HAS_PACKAGES || HAS_GROUPS || HAS_COMPONENTS || HAS_AUR_HELPER || HAS_RETENTION)); then
            die "--wizard cannot be combined with package, component, helper, or retention flags."
        fi
    fi
    if ((SKIP_PACKAGES && (HAS_PACKAGES || HAS_GROUPS || HAS_AUR_HELPER))); then
        die "--skip-packages cannot be combined with package or AUR helper selection."
    fi
}

setup_apply_headless_selection() {
    if ((HAS_PROFILE)); then
        profile_load "$FLAG_PROFILE"
    fi
    if ((HAS_GROUPS)); then
        selection_add_groups_csv "$FLAG_GROUPS"
    fi
    if ((HAS_PACKAGES)); then
        selection_add_packages_csv "$FLAG_PACKAGES"
    fi
    if ((HAS_AUR_HELPER)); then
        selection_set_aur_helper "$FLAG_AUR_HELPER"
    fi
    if ((HAS_COMPONENTS)); then
        selection_set_components_csv "$FLAG_COMPONENTS"
    fi
    if ((HAS_RETENTION)); then
        selection_set_retention "$FLAG_BACKUP_RETENTION"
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
    selection_apply_defaults || die "Could not load the Nocturne catalog."

    local use_wizard=0
    if setup_should_use_wizard; then use_wizard=1; fi
    setup_validate_flags "$use_wizard"

    if ((use_wizard)); then
        SAVE_PROFILE_NAME=${FLAG_SAVE_PROFILE:-}
        wizard_run
        if ((WIZARD_ABORTED)); then
            info "Aborted. No changes made."
            return 0
        fi
        if [[ -n ${WIZARD_PROFILE_SAVE:-} ]]; then
            profile_save "$WIZARD_PROFILE_SAVE" || die "Could not save install profile $WIZARD_PROFILE_SAVE."
        fi
    else
        setup_apply_headless_selection
    fi

    selection_set_dotfiles_packages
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
