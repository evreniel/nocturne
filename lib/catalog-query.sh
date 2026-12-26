#!/usr/bin/env bash
# Query helpers for the loaded Nocturne package catalog.

if [[ -n ${NOCTURNE_CATALOG_QUERY_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_CATALOG_QUERY_LOADED=1

catalog_group_index() {
    local needle=$1 i
    for ((i = 0; i < ${#CATALOG_GROUP_IDS[@]}; i++)); do
        if [[ ${CATALOG_GROUP_IDS[$i]} == "$needle" ]]; then
            printf '%d\n' "$((i + 1))"
            return 0
        fi
    done
    return 1
}

catalog_package_index() {
    local needle=$1 i
    for ((i = 0; i < ${#CATALOG_PACKAGE_NAMES[@]}; i++)); do
        if [[ ${CATALOG_PACKAGE_NAMES[$i]} == "$needle" ]]; then
            printf '%d\n' "$((i + 1))"
            return 0
        fi
    done
    return 1
}

catalog_package_exists() { catalog_package_index "$1" >/dev/null 2>&1; }
catalog_group_exists() { catalog_group_index "$1" >/dev/null 2>&1; }

catalog_package_field() {
    local field=$1 name=$2 index
    index=$(catalog_package_index "$name") || return 1
    case "$field" in
        source) printf '%s\n' "${CATALOG_PACKAGE_SOURCES[$((index - 1))]}" ;;
        groups) printf '%s\n' "${CATALOG_PACKAGE_GROUPS[$((index - 1))]}" ;;
        description) printf '%s\n' "${CATALOG_PACKAGE_DESCRIPTIONS[$((index - 1))]}" ;;
        *) return 1 ;;
    esac
}

catalog_package_source() { catalog_package_field source "$1"; }
catalog_package_groups() { catalog_package_field groups "$1"; }
catalog_package_description() { catalog_package_field description "$1"; }

catalog_is_aur() {
    [[ $(catalog_package_source "$1") == aur ]]
}

catalog_group_packages() {
    local group=$1 i
    local -a tags
    for ((i = 0; i < ${#CATALOG_PACKAGE_NAMES[@]}; i++)); do
        IFS=',' read -r -a tags <<<"${CATALOG_PACKAGE_GROUPS[$i]}"
        array_contains "$group" "${tags[@]}" || continue
        printf '%s\n' "${CATALOG_PACKAGE_NAMES[$i]}"
    done
}

catalog_search() {
    local query=${1,,} lower_name lower_desc i
    for ((i = 0; i < ${#CATALOG_PACKAGE_NAMES[@]}; i++)); do
        lower_name=${CATALOG_PACKAGE_NAMES[$i],,}
        lower_desc=${CATALOG_PACKAGE_DESCRIPTIONS[$i],,}
        [[ $lower_name == *"$query"* || $lower_desc == *"$query"* ]] || continue
        printf '%s\n' "${CATALOG_PACKAGE_NAMES[$i]}"
    done
}

catalog_aur_packages() {
    local i
    for ((i = 0; i < ${#CATALOG_PACKAGE_NAMES[@]}; i++)); do
        [[ ${CATALOG_PACKAGE_SOURCES[$i]} == aur ]] || continue
        printf '%s\n' "${CATALOG_PACKAGE_NAMES[$i]}"
    done
}
