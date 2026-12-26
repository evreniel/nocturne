#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared globals are consumed by other modules.
# Interactive package group and catalog pickers for the installer wizard.

if [[ -n ${NOCTURNE_WIZARD_TUI_PACKAGES_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_WIZARD_TUI_PACKAGES_LOADED=1

wizard_tui_pick_groups() {
    local i group label desc count
    tui_pick_init "Package Groups" "Choose groups to add their packages. Optional packages start unselected." "PACKAGES" multi
    for ((i = 0; i < ${#CATALOG_GROUP_IDS[@]}; i++)); do
        group=${CATALOG_GROUP_IDS[$i]}
        label=${CATALOG_GROUP_LABELS[$i]}
        desc=${CATALOG_GROUP_DESCRIPTIONS[$i]}
        count=$(catalog_group_packages "$group" | wc -l)
        count=${count//[[:space:]]/}
        tui_pick_add "$label" "$group | $count packages" "$desc" 0 ""
    done
    tui_pick_run
}

wizard_tui_apply_groups() {
    local i
    for ((i = 0; i < ${#CATALOG_GROUP_IDS[@]}; i++)); do
        if [[ -z ${TUI_PICK_LOCK[$i]} ]] && ((TUI_PICK_ON[i])); then
            selection_add_group "${CATALOG_GROUP_IDS[$i]}"
        fi
    done
}

wizard_tui_pick_catalog_packages() {
    local i pkg desc meta on
    tui_pick_init "Package Selection" "Type to filter by name or description. Space toggles a package." "PACKAGES" filter
    for ((i = 0; i < ${#CATALOG_PACKAGE_NAMES[@]}; i++)); do
        pkg=${CATALOG_PACKAGE_NAMES[$i]}
        desc=$(catalog_package_description "$pkg")
        meta=""
        if [[ ${CATALOG_PACKAGE_SOURCES[$i]} == aur ]]; then
            meta="[AUR]"
        fi
        if selection_has_package "$pkg"; then on=1; else on=0; fi
        tui_pick_add "$(printf '%-24s' "$pkg")" "$meta" "$desc" "$on" ""
    done
    tui_pick_run
}

wizard_tui_apply_packages() {
    local i
    SELECTED_PACKAGES=()
    for ((i = 0; i < ${#CATALOG_PACKAGE_NAMES[@]}; i++)); do
        if ((TUI_PICK_ON[i])); then
            SELECTED_PACKAGES+=("${CATALOG_PACKAGE_NAMES[$i]}")
        fi
    done
}

wizard_tui_select_packages() {
    if ! wizard_tui_pick_groups; then
        WIZARD_ABORTED=1
        return 0
    fi
    wizard_tui_apply_groups
    if ! wizard_tui_pick_catalog_packages; then
        WIZARD_ABORTED=1
        return 0
    fi
    wizard_tui_apply_packages
}
