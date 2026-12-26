#!/usr/bin/env bash
# Wizard catalog search, browse, and package toggle helpers.

if [[ -n ${NOCTURNE_WIZARD_SEARCH_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_WIZARD_SEARCH_LOADED=1

wizard_parse_picks() {
    local csv=$1 total=$2
    local token number from to j
    local -a tokens=()
    IFS=',' read -r -a tokens <<<"$csv"
    for token in "${tokens[@]}"; do
        token=${token//[[:space:]]/}
        [[ -n $token ]] || continue
        if [[ $token == all ]]; then
            for ((j = 1; j <= total; j++)); do
                printf '%d\n' "$j"
            done
        elif [[ $token =~ ^([0-9]{1,6})-([0-9]{1,6})$ ]]; then
            from=$((10#${BASH_REMATCH[1]}))
            to=$((10#${BASH_REMATCH[2]}))
            if ((from < 1 || to < from)); then
                warn "Ignoring invalid selection: $token" >&2
                continue
            fi
            ((to > total)) && to=$total
            for ((j = from; j <= to; j++)); do
                printf '%d\n' "$j"
            done
        elif number=$(wizard_parse_number "$token"); then
            printf '%d\n' "$number"
        else
            warn "Ignoring invalid selection: $token" >&2
        fi
    done
}

wizard_add_result_tokens() {
    local csv=$1
    shift
    local -a results=("$@")
    local index
    while IFS= read -r index; do
        if ((index < 1 || index > ${#results[@]})); then
            warn "Ignoring out-of-range search selection: $index"
            continue
        fi
        selection_add_package "${results[$((index - 1))]}"
    done < <(wizard_parse_picks "$csv" "${#results[@]}")
}

wizard_print_numbered_packages() {
    local i pkg tag desc
    local -a results=("$@")
    for ((i = 0; i < ${#results[@]}; i++)); do
        pkg=${results[$i]}
        desc=$(catalog_package_description "$pkg")
        if catalog_is_aur "$pkg"; then tag=" [AUR]"; else tag=""; fi
        if selection_has_package "$pkg"; then tag+=" [selected]"; fi
        printf '  [%d] %-24s%s  %s\n' "$((i + 1))" "$pkg" "$tag" "$desc"
    done
}

wizard_search_packages() {
    local query=$1
    local -a results=()
    query=${query#"${query%%[![:space:]]*}"}
    query=${query%"${query##*[![:space:]]}"}
    if [[ -z $query ]]; then
        warn "Usage: search <text>"
        return 0
    fi
    mapfile -t results < <(catalog_search "$query")
    if ((${#results[@]} == 0)); then
        info "No packages match: $query"
        return 0
    fi
    info "Matches for \"$query\":"
    wizard_print_numbered_packages "${results[@]}"
    wizard_read_line "Add results (numbers/ranges, 'all', or blank for none): " ""
    [[ -n $WIZARD_REPLY ]] || return 0
    wizard_add_result_tokens "$WIZARD_REPLY" "${results[@]}"
}

wizard_toggle_catalog_results() {
    local csv=$1
    shift
    local -a results=("$@")
    local index pkg
    while IFS= read -r index; do
        if ((index < 1 || index > ${#results[@]})); then
            warn "Ignoring out-of-range package number: $index"
            continue
        fi
        pkg=${results[$((index - 1))]}
        if selection_has_package "$pkg"; then
            selection_remove_package "$pkg"
        else
            selection_add_package "$pkg"
        fi
    done < <(wizard_parse_picks "$csv" "${#results[@]}")
}

wizard_browse_packages() {
    local group=$1
    local -a results=()
    if [[ -n $group ]]; then
        if ! catalog_group_exists "$group"; then
            warn "Unknown catalog group: $group"
            return 0
        fi
        mapfile -t results < <(catalog_group_packages "$group")
        info "Catalog packages in group $group:"
    else
        results=("${CATALOG_PACKAGE_NAMES[@]}")
        info "Catalog packages (all groups):"
    fi
    wizard_print_numbered_packages "${results[@]}"
    wizard_read_line "Toggle numbers/ranges (comma-separated, or blank for none): " ""
    [[ -n $WIZARD_REPLY ]] || return 0
    wizard_toggle_catalog_results "$WIZARD_REPLY" "${results[@]}"
}

wizard_toggle_selected_numbers() {
    local csv=$1
    local -a remove=()
    local number index count=${#SELECTED_PACKAGES[@]}
    while IFS= read -r number; do
        if ((number < 1 || number > count)); then
            warn "Ignoring out-of-range package number: $number"
            continue
        fi
        remove+=("$number")
    done < <(wizard_parse_picks "$csv" "$count")

    local -a keep=()
    for ((index = 1; index <= count; index++)); do
        if ! array_contains "$index" "${remove[@]:-}"; then
            keep+=("${SELECTED_PACKAGES[$((index - 1))]}")
        fi
    done
    SELECTED_PACKAGES=("${keep[@]}")
}
