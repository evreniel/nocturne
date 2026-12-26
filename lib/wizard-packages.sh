#!/usr/bin/env bash
# Wizard package group selection and main package selection loop.

if [[ -n ${NOCTURNE_WIZARD_PACKAGES_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_WIZARD_PACKAGES_LOADED=1

wizard_add_group_token() {
    local token=$1 number group
    case "$token" in
        all)
            for group in "${CATALOG_GROUP_IDS[@]}"; do
                selection_add_group "$group"
            done
            ;;
        *)
            if number=$(wizard_parse_number "$token"); then
                if ((number < 1 || number > ${#CATALOG_GROUP_IDS[@]})); then
                    warn "Unknown group number: $token"
                    return 0
                fi
                selection_add_group "${CATALOG_GROUP_IDS[$((number - 1))]}"
            elif catalog_group_exists "$token"; then
                selection_add_group "$token"
            else
                warn "Unknown catalog group: $token"
            fi
            ;;
    esac
}

wizard_apply_group_tokens() {
    local csv=$1 token
    local -a tokens=()
    IFS=',' read -r -a tokens <<<"$csv"
    for token in "${tokens[@]}"; do
        token=${token//[[:space:]]/}
        [[ -n $token ]] || continue
        wizard_add_group_token "$token"
    done
}

wizard_print_selected_packages() {
    local i pkg tag
    if ((${#SELECTED_PACKAGES[@]} == 0)); then
        info "No optional packages selected."
        return 0
    fi
    for ((i = 0; i < ${#SELECTED_PACKAGES[@]}; i++)); do
        pkg=${SELECTED_PACKAGES[$i]}
        if catalog_is_aur "$pkg"; then tag=" [AUR]"; else tag=""; fi
        printf '  [%d] %s%s\n' "$((i + 1))" "$pkg" "$tag"
    done
}

wizard_select_packages() {
    if wizard_tui_available; then
        wizard_tui_select_packages
        return 0
    fi
    section "Package Groups"
    catalog_print_group_menu
    wizard_read_line "Select groups (numbers or IDs, comma-separated, 'all', or blank for none): " ""
    [[ -n $WIZARD_REPLY ]] && wizard_apply_group_tokens "$WIZARD_REPLY"

    local cmd name query group
    while true; do
        section "Package Selection"
        wizard_print_selected_packages
        wizard_read_line "Toggle: numbers (remove), +package, -package, browse [group], search <text>, groups, done: " ""
        cmd=$WIZARD_REPLY
        cmd=${cmd#"${cmd%%[![:space:]]*}"}
        cmd=${cmd%"${cmd##*[![:space:]]}"}
        case "$cmd" in
            ""|done) break ;;
            groups)
                catalog_print_group_menu
                wizard_read_line "Add groups (numbers or IDs, comma-separated, or blank): " ""
                [[ -n $WIZARD_REPLY ]] && wizard_apply_group_tokens "$WIZARD_REPLY"
                ;;
            browse)
                wizard_browse_packages ""
                ;;
            browse\ *)
                group=${cmd#browse}
                wizard_browse_packages "$group"
                ;;
            search*)
                query=${cmd#search}
                wizard_search_packages "$query"
                ;;
            +*)
                name=${cmd#+}
                name=${name//[[:space:]]/}
                if catalog_package_exists "$name"; then
                    selection_add_package "$name"
                else
                    warn "Unknown catalog package: $name"
                fi
                ;;
            -*)
                name=${cmd#-}
                name=${name//[[:space:]]/}
                selection_remove_package "$name"
                ;;
            *)
                wizard_toggle_selected_numbers "$cmd"
                ;;
        esac
    done
}
