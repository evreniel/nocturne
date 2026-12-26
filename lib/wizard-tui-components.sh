#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared globals are consumed by other modules.
# Interactive dotfile component picker for the installer wizard.

if [[ -n ${NOCTURNE_WIZARD_TUI_COMPONENTS_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_WIZARD_TUI_COMPONENTS_LOADED=1

wizard_tui_select_components() {
    local i id label group desc lock on
    tui_pick_init "Dotfile Components" "Toggle components to install. Modules need their package selected first." "COMPONENTS" multi
    for ((i = 0; i < ${#COMPONENT_IDS[@]}; i++)); do
        id=${COMPONENT_IDS[$i]}
        label="${COMPONENT_LABELS[$i]} ($id)"
        group=${COMPONENT_GROUPS[$i]}
        desc="Config tree stow/${COMPONENT_DIRS[$i]}."
        if component_available "$id"; then
            lock=""
            on=1
        else
            lock=$COMPONENT_AVAIL_REASON
            on=0
        fi
        tui_pick_add "$label" "$group" "$desc" "$on" "$lock"
    done
    if ! tui_pick_run; then
        WIZARD_ABORTED=1
        return 0
    fi
    SELECTED_COMPONENTS=()
    for ((i = 0; i < ${#COMPONENT_IDS[@]}; i++)); do
        if [[ -z ${TUI_PICK_LOCK[$i]} ]] && ((TUI_PICK_ON[i])); then
            SELECTED_COMPONENTS+=("${COMPONENT_IDS[$i]}")
        fi
    done
}
