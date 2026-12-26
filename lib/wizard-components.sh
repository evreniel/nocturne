#!/usr/bin/env bash
# Wizard component picker for dotfile components.

if [[ -n ${NOCTURNE_WIZARD_COMPONENTS_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_WIZARD_COMPONENTS_LOADED=1

wizard_print_component_menu() {
    local i id group last="" status
    for ((i = 0; i < ${#COMPONENT_IDS[@]}; i++)); do
        id=${COMPONENT_IDS[$i]}
        group=${COMPONENT_GROUPS[$i]}
        if [[ $group != "$last" ]]; then
            printf '\n  %s:\n' "$(component_group_label "$group")"
            last=$group
        fi
        if component_available "$id"; then
            status="ready"
        else
            status="disabled: $COMPONENT_AVAIL_REASON"
        fi
        printf '    [%d] %-18s %-14s %s\n' "$((i + 1))" "${COMPONENT_LABELS[$i]}" "$id" "$status"
    done
}

wizard_add_component_checked() {
    local id=$1
    if ! component_exists "$id"; then
        warn "Unknown component: $id"
        return 0
    fi
    if ! component_available "$id"; then
        warn "Skipping component $id: $COMPONENT_AVAIL_REASON"
        return 0
    fi
    selection_has_component "$id" && return 0
    SELECTED_COMPONENTS+=("$id")
}

wizard_select_components() {
    if wizard_tui_available; then
        wizard_tui_select_components
        return 0
    fi
    section "Dotfile Components"
    wizard_print_component_menu
    wizard_read_line "Select components (numbers/IDs, comma-separated, 'all', 'core', 'none'; blank = all available): " "all"
    SELECTED_COMPONENTS=()

    local choice=$WIZARD_REPLY token i id number
    local -a tokens=()
    IFS=',' read -r -a tokens <<<"$choice"
    for token in "${tokens[@]}"; do
        token=${token//[[:space:]]/}
        [[ -n $token ]] || continue
        case "$token" in
            all)
                while IFS= read -r id; do
                    wizard_add_component_checked "$id"
                done < <(component_ids_available)
                ;;
            core)
                for ((i = 0; i < ${#COMPONENT_IDS[@]}; i++)); do
                    [[ ${COMPONENT_GROUPS[$i]} == core ]] || continue
                    wizard_add_component_checked "${COMPONENT_IDS[$i]}"
                done
                ;;
            none)
                SELECTED_COMPONENTS=()
                ;;
            *)
                if number=$(wizard_parse_number "$token"); then
                    if ((number < 1 || number > ${#COMPONENT_IDS[@]})); then
                        warn "Unknown component number: $token"
                    else
                        wizard_add_component_checked "${COMPONENT_IDS[$((number - 1))]}"
                    fi
                else
                    wizard_add_component_checked "$token"
                fi
                ;;
        esac
    done
}
