#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared globals are consumed by other modules.
# Package, AUR helper, and retention selection state.

if [[ -n ${NOCTURNE_SELECTION_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_SELECTION_LOADED=1

SELECTED_PACKAGES=()
SELECTED_COMPONENTS=()
AUR_HELPER=paru
BACKUP_RETENTION=10

selection_apply_defaults() {
    catalog_load || return 1
    components_load || return 1
    SELECTED_PACKAGES=()
    SELECTED_COMPONENTS=()
    AUR_HELPER=paru
    BACKUP_RETENTION=10
    if [[ -n ${NOCTURNE_BACKUP_RETENTION:-} ]]; then
        valid_retention "$NOCTURNE_BACKUP_RETENTION" ||
            die "Backup retention must be a positive integer: $NOCTURNE_BACKUP_RETENTION"
        BACKUP_RETENTION=$NOCTURNE_BACKUP_RETENTION
    fi
    local i
    for ((i = 0; i < ${#COMPONENT_IDS[@]}; i++)); do
        [[ ${COMPONENT_GROUPS[$i]} == core ]] || continue
        SELECTED_COMPONENTS+=("${COMPONENT_IDS[$i]}")
    done
}

selection_clear_packages() { SELECTED_PACKAGES=(); }
selection_clear_components() { SELECTED_COMPONENTS=(); }

selection_has_package() { array_contains "$1" "${SELECTED_PACKAGES[@]}"; }
selection_has_component() { array_contains "$1" "${SELECTED_COMPONENTS[@]}"; }

selection_add_package() {
    local name=$1
    catalog_load || return 1
    catalog_package_exists "$name" || die "Unknown catalog package: $name"
    selection_has_package "$name" && return 0
    SELECTED_PACKAGES+=("$name")
}

selection_remove_package() {
    local name=$1 i
    local -a kept=()
    for ((i = 0; i < ${#SELECTED_PACKAGES[@]}; i++)); do
        [[ ${SELECTED_PACKAGES[$i]} == "$name" ]] && continue
        kept+=("${SELECTED_PACKAGES[$i]}")
    done
    SELECTED_PACKAGES=("${kept[@]}")
}

selection_add_packages_csv() {
    local csv=$1 item
    local -a items=()
    [[ -n $csv ]] || return 0
    IFS=',' read -r -a items <<<"$csv"
    for item in "${items[@]}"; do
        item=${item//[[:space:]]/}
        [[ -n $item ]] || continue
        selection_add_package "$item"
    done
}

selection_add_group() {
    local group=$1 pkg
    catalog_load || return 1
    catalog_group_exists "$group" || die "Unknown catalog group: $group"
    while IFS= read -r pkg; do
        selection_add_package "$pkg"
    done < <(catalog_group_packages "$group")
}

selection_add_groups_csv() {
    local csv=$1 item
    local -a items=()
    [[ -n $csv ]] || return 0
    IFS=',' read -r -a items <<<"$csv"
    for item in "${items[@]}"; do
        item=${item//[[:space:]]/}
        [[ -n $item ]] || continue
        selection_add_group "$item"
    done
}

selection_set_aur_helper() {
    local helper=$1
    case "$helper" in
        paru|yay) AUR_HELPER=$helper ;;
        *) die "Unknown AUR helper: $helper. Use paru or yay." ;;
    esac
}

selection_set_retention() {
    local keep=$1
    valid_retention "$keep" || die "Backup retention must be a positive integer: $keep"
    BACKUP_RETENTION=$keep
}
