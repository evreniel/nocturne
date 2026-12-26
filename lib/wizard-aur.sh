#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared globals are consumed by other modules.
# Wizard AUR helper selection and bootstrap prompt.

if [[ -n ${NOCTURNE_WIZARD_AUR_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_WIZARD_AUR_LOADED=1

wizard_select_aur_helper() {
    local -a aur=()
    local helper
    mapfile -t aur < <(selection_packages_by_source aur)
    if ((${#aur[@]} == 0)); then
        info "No AUR packages selected."
        return 0
    fi
    if wizard_tui_available; then
        if ! wizard_tui_pick_aur_helper "${aur[*]}"; then
            WIZARD_ABORTED=1
            return 0
        fi
        helper=$WIZARD_REPLY
        selection_set_aur_helper "$helper"
    else
        section "AUR Helper"
        info "Selected AUR packages: ${aur[*]}"
        while true; do
            wizard_read_line "AUR helper (paru or yay) [paru]: " "paru"
            helper=$WIZARD_REPLY
            case "$helper" in
                paru|yay) break ;;
                *) warn "Use paru or yay." ;;
            esac
        done
        selection_set_aur_helper "$helper"
    fi

    if ! is_arch; then
        info "pacman is not available; AUR packages will be skipped with a warning."
        AUR_BOOTSTRAP_ALLOWED=0
        return 0
    fi
    if aur_helper_installed "$helper"; then
        ok "AUR helper found: $helper"
        AUR_BOOTSTRAP_ALLOWED=1
        return 0
    fi
    info "AUR helper $helper is not installed."
    if ((DRY_RUN)); then
        info "Dry run: $helper would be bootstrapped from the AUR if approved."
        AUR_BOOTSTRAP_ALLOWED=1
        return 0
    fi
    if wizard_confirm "Bootstrap and install $helper from the AUR now? [Y/n]: " y; then
        AUR_BOOTSTRAP_ALLOWED=1
    else
        AUR_BOOTSTRAP_ALLOWED=0
        warn "AUR packages will be skipped because $helper is not installed."
    fi
}
