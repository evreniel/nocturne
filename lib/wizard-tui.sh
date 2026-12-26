#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared globals are consumed by other modules.
# Interactive TUI prompts for the installer wizard.

if [[ -n ${NOCTURNE_WIZARD_TUI_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_WIZARD_TUI_LOADED=1

wizard_tui_available() {
    declare -F tui_available >/dev/null 2>&1 && tui_available
}

wizard_tui_pick_profile() {
    local name
    tui_pick_init "Install Profile" "Load a saved profile or start with a new selection." "PROFILES" single
    tui_pick_add "New selection" "start fresh" "Start with no optional packages selected." 0 ""
    for name in "$@"; do
        tui_pick_add "$name" "saved" "Load the saved install profile $name from $PROFILES_FILE." 0 ""
    done
    tui_pick_run || return 1
    if ((TUI_PICK_CHOICE <= 0)); then
        WIZARD_REPLY=""
    else
        WIZARD_REPLY=${TUI_PICK_ITEMS[$TUI_PICK_CHOICE]}
    fi
}

wizard_tui_pick_aur_helper() {
    local aur_list=$1
    tui_pick_init "AUR Helper" "Selected AUR packages: $aur_list" "AUR HELPER" single
    tui_pick_add "paru" "helper" "AUR helper written in Rust. Default choice." 0 ""
    tui_pick_add "yay" "helper" "AUR helper written in Go." 0 ""
    [[ $AUR_HELPER == yay ]] && TUI_PICK_CURSOR=1
    tui_pick_run || return 1
    WIZARD_REPLY=${TUI_PICK_ITEMS[$TUI_PICK_CHOICE]}
}

wizard_tui_confirm() {
    local prompt=$1 default=${2:-y} text
    text=${prompt%\[*\]*}
    text=${text%"${text##*[![:space:]]}"}
    tui_pick_init "Confirm" "$text" "CONFIRM" single
    tui_pick_add "Yes" "apply" "Proceed and apply this plan." 0 ""
    tui_pick_add "No" "abort" "Stop without changing anything." 0 ""
    case "$default" in
        n|N|no|No) TUI_PICK_CURSOR=1 ;;
    esac
    tui_pick_run || return 1
    ((TUI_PICK_CHOICE == 0))
}

wizard_tui_prompt_save_profile() {
    if ! tui_input_run "Install Profile" "Save this selection so it can be reused later." "PROFILE" "Profile name (blank to skip)" ""; then
        WIZARD_PROFILE_SAVE=""
        return 0
    fi
    if [[ -n $TUI_INPUT_VALUE ]]; then
        WIZARD_PROFILE_SAVE=$TUI_INPUT_VALUE
    fi
}
