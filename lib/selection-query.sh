#!/usr/bin/env bash
# Selected package query helpers for Nocturne.

if [[ -n ${NOCTURNE_SELECTION_QUERY_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_SELECTION_QUERY_LOADED=1

selection_packages_by_source() {
    local source=$1 i
    catalog_load || return 1
    for ((i = 0; i < ${#CATALOG_PACKAGE_NAMES[@]}; i++)); do
        [[ ${CATALOG_PACKAGE_SOURCES[$i]} == "$source" ]] || continue
        selection_has_package "${CATALOG_PACKAGE_NAMES[$i]}" || continue
        printf '%s\n' "${CATALOG_PACKAGE_NAMES[$i]}"
    done
}

selection_join_by_source() {
    local source=$1 out="" pkg
    while IFS= read -r pkg; do
        [[ -n $pkg ]] || continue
        out+="${out:+,}$pkg"
    done < <(selection_packages_by_source "$source")
    printf '%s\n' "$out"
}

selection_join_selected() {
    local out="" pkg i
    catalog_load || return 1
    for ((i = 0; i < ${#CATALOG_PACKAGE_NAMES[@]}; i++)); do
        pkg=${CATALOG_PACKAGE_NAMES[$i]}
        selection_has_package "$pkg" || continue
        out+="${out:+,}$pkg"
    done
    printf '%s\n' "$out"
}
