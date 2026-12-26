#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared globals are consumed by other modules.
# Interactive installer wizard flow and prompts for Nocturne.

if [[ -n ${NOCTURNE_WIZARD_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_WIZARD_LOADED=1

WIZARD_REPLY=""
WIZARD_EOF=0
WIZARD_ABORTED=0
WIZARD_PROFILE_SAVE=""

wizard_parse_number() {
    local token=$1
    [[ $token =~ ^[0-9]{1,6}$ ]] || return 1
    printf '%d\n' "$((10#$token))"
}

wizard_read_line() {
    local prompt=$1 default=${2:-} value=""
    WIZARD_EOF=0
    printf '%s' "$prompt"
    if ! IFS= read -r value; then
        [[ -n $value ]] || WIZARD_EOF=1
    fi
    if [[ ! -t 0 ]]; then
        printf '\n'
    fi
    if [[ -z $value && -n $default ]]; then
        value=$default
    fi
    WIZARD_REPLY=$value
}

wizard_confirm() {
    local prompt=$1 default=${2:-y} answer
    while true; do
        wizard_read_line "$prompt" "$default"
        if ((WIZARD_EOF)); then
            return 1
        fi
        answer=${WIZARD_REPLY,,}
        case "$answer" in
            y|yes) return 0 ;;
            n|no) return 1 ;;
            *) warn "Please answer yes or no." ;;
        esac
    done
}

wizard_maybe_load_profile() {
    local names=() name line
    [[ -r $PROFILES_FILE ]] || return 0
    while IFS= read -r line || [[ -n $line ]]; do
        line=${line%$'\r'}
        if [[ $line =~ ^\[profile\ ([^]]+)\]$ ]]; then
            profile_valid_name "${BASH_REMATCH[1]}" && names+=("${BASH_REMATCH[1]}")
        fi
    done <"$PROFILES_FILE"
    ((${#names[@]} > 0)) || return 0

    info "Saved install profiles: ${names[*]}"
    wizard_read_line "Load an install profile (name, or blank for new selection): " ""
    [[ -n $WIZARD_REPLY ]] || return 0
    name=$WIZARD_REPLY
    profile_load "$name"
    ok "Loaded install profile: $name"
    WIZARD_LOADED_PROFILE=$name
}

wizard_run() {
    WIZARD_ABORTED=0
    WIZARD_LOADED_PROFILE=""
    WIZARD_PROFILE_SAVE=${SAVE_PROFILE_NAME:-}
    selection_apply_defaults

    section "Nocturne Installer Wizard"
    info "Core packages are always checked. Optional packages start unselected."
    wizard_maybe_load_profile
    if [[ -z $WIZARD_LOADED_PROFILE ]]; then
        selection_clear_packages
        selection_clear_components
        wizard_select_packages
        wizard_select_components
        wizard_select_aur_helper
    fi

    if [[ -z ${SAVE_PROFILE_NAME:-} ]]; then
        wizard_read_line "Save selection as install profile (name, blank to skip): " ""
        if [[ -n $WIZARD_REPLY ]]; then
            WIZARD_PROFILE_SAVE=$WIZARD_REPLY
        fi
    fi
    if [[ -n $WIZARD_PROFILE_SAVE ]]; then
        profile_valid_name "$WIZARD_PROFILE_SAVE" || die "Invalid profile name: $WIZARD_PROFILE_SAVE"
    fi

    selection_print_summary "Install Summary"
    if [[ -n $WIZARD_PROFILE_SAVE ]]; then
        info "Profile to save: $WIZARD_PROFILE_SAVE ($PROFILES_FILE)"
    fi
    if ((DRY_RUN)); then
        info "Dry run: no packages, files, or profiles will be changed."
    fi
    if wizard_confirm "Proceed with this plan? [Y/n]: " y; then
        return 0
    fi
    WIZARD_ABORTED=1
    return 0
}
