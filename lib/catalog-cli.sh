#!/usr/bin/env bash
# Catalog printing and search command for Nocturne.

if [[ -n ${NOCTURNE_CATALOG_CLI_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_CATALOG_CLI_LOADED=1

catalog_source_tag() {
    if catalog_is_aur "$1"; then
        printf ' [AUR]\n'
    else
        printf '\n'
    fi
}

catalog_print_package_line() {
    local name=$1 tag groups desc
    groups=$(catalog_package_groups "$name")
    desc=$(catalog_package_description "$name")
    tag=$(catalog_source_tag "$name")
    printf '  %-28s %-34s%s  %s\n' "$name" "${groups//,/, }" "$tag" "$desc"
}

catalog_print_groups() {
    local i group label desc pkg
    for ((i = 0; i < ${#CATALOG_GROUP_IDS[@]}; i++)); do
        group=${CATALOG_GROUP_IDS[$i]}
        label=${CATALOG_GROUP_LABELS[$i]}
        desc=${CATALOG_GROUP_DESCRIPTIONS[$i]}
        printf '\n%s%s%s (%s): %s\n' "$C_BOLD" "$label" "$C_RESET" "$group" "$desc"
        while IFS= read -r pkg; do
            catalog_print_package_line "$pkg"
        done < <(catalog_group_packages "$group")
    done
}

catalog_print_matches() {
    local query=$1 found=0 pkg
    while IFS= read -r pkg; do
        ((found++)) || true
        catalog_print_package_line "$pkg"
    done < <(catalog_search "$query")
    ((found > 0)) || info "No packages match: $query"
}

catalog_print_group_menu() {
    local i group label count
    for ((i = 0; i < ${#CATALOG_GROUP_IDS[@]}; i++)); do
        group=${CATALOG_GROUP_IDS[$i]}
        label=${CATALOG_GROUP_LABELS[$i]}
        count=$(catalog_group_packages "$group" | wc -l)
        printf '  [%d] %-22s %-22s %2d packages\n' "$((i + 1))" "$group" "$label" "$count"
    done
}

catalog_command() {
    (($# <= 1)) || die "Usage: ./install.sh catalog [query]"
    catalog_load || return 1
    section "Package Catalog"
    if (($# == 1)); then
        info "Packages matching \"$1\" (name or description):"
        catalog_print_matches "$1"
    else
        info "Core packages are always checked by setup. Optional packages:"
        catalog_print_groups
    fi
}
