#!/usr/bin/env bash
# Component selection and Stow package mapping for Nocturne.

if [[ -n ${NOCTURNE_SELECTION_COMPONENTS_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_SELECTION_COMPONENTS_LOADED=1

selection_add_component() {
    local id=$1
    components_load || return 1
    component_exists "$id" || die "Unknown component: $id"
    if ! component_available "$id"; then
        die "Component $id is not available: $COMPONENT_AVAIL_REASON"
    fi
    selection_has_component "$id" && return 0
    SELECTED_COMPONENTS+=("$id")
}

selection_set_components_csv() {
    local csv=$1 item i
    local -a items=()
    components_load || return 1
    SELECTED_COMPONENTS=()
    case "$csv" in
        ""|none) return 0 ;;
        core)
            for ((i = 0; i < ${#COMPONENT_IDS[@]}; i++)); do
                [[ ${COMPONENT_GROUPS[$i]} == core ]] || continue
                SELECTED_COMPONENTS+=("${COMPONENT_IDS[$i]}")
            done
            return 0
            ;;
        all)
            while IFS= read -r item; do
                SELECTED_COMPONENTS+=("$item")
            done < <(component_ids_available)
            return 0
            ;;
    esac
    IFS=',' read -r -a items <<<"$csv"
    for item in "${items[@]}"; do
        item=${item//[[:space:]]/}
        [[ -n $item ]] || continue
        selection_add_component "$item"
    done
}

selection_components_csv() {
    local IFS=,
    printf '%s\n' "${SELECTED_COMPONENTS[*]}"
}

selection_append_dotfiles_package() {
    local dir=$1
    if ((${#DOTFILES_PACKAGES[@]} > 0)) && array_contains "$dir" "${DOTFILES_PACKAGES[@]}"; then
        return 0
    fi
    DOTFILES_PACKAGES+=("$dir")
}

selection_set_dotfiles_packages() {
    DOTFILES_PACKAGES=()
    local id dir
    for id in "${SELECTED_COMPONENTS[@]}"; do
        dir=$(component_field dir "$id") || continue
        selection_append_dotfiles_package "$dir"
    done
}

selection_set_maintenance_packages() {
    components_load || return 1
    DOTFILES_PACKAGES=()
    local i dir
    for ((i = 0; i < ${#COMPONENT_IDS[@]}; i++)); do
        dir=${COMPONENT_DIRS[$i]}
        [[ -d "$NOCTURNE_ROOT/stow/$dir" && ! -L "$NOCTURNE_ROOT/stow/$dir" ]] || continue
        selection_append_dotfiles_package "$dir"
    done
}
