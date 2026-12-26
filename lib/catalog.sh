#!/usr/bin/env bash
# Package catalog loader and query helpers for Nocturne.

if [[ -n ${NOCTURNE_CATALOG_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_CATALOG_LOADED=1

CATALOG_LOADED=0
CATALOG_GROUP_IDS=()
CATALOG_GROUP_LABELS=()
CATALOG_GROUP_DESCRIPTIONS=()
CATALOG_PACKAGE_NAMES=()
CATALOG_PACKAGE_SOURCES=()
CATALOG_PACKAGE_GROUPS=()
CATALOG_PACKAGE_DESCRIPTIONS=()

catalog_load() {
    ((CATALOG_LOADED)) && return 0
    CATALOG_GROUP_IDS=()
    CATALOG_GROUP_LABELS=()
    CATALOG_GROUP_DESCRIPTIONS=()
    CATALOG_PACKAGE_NAMES=()
    CATALOG_PACKAGE_SOURCES=()
    CATALOG_PACKAGE_GROUPS=()
    CATALOG_PACKAGE_DESCRIPTIONS=()

    local groups_file="$NOCTURNE_ROOT/data/catalog/groups.tsv"
    local packages_file="$NOCTURNE_ROOT/data/catalog/packages.tsv"
    local line id label desc name source grps group
    local -a fields

    [[ -r $groups_file ]] || { err "Catalog groups file not found: $groups_file"; return 1; }
    [[ -r $packages_file ]] || { err "Catalog packages file not found: $packages_file"; return 1; }

    while IFS= read -r line || [[ -n $line ]]; do
        line=${line%$'\r'}
        [[ -z $line || $line == \#* ]] && continue
        if ! valid_tab_fields "$line" 3; then
            err "Invalid catalog group line: $line"
            return 1
        fi
        IFS=$'\t' read -r id label desc <<<"$line"
        if [[ -z $id || -z $label || -z $desc ]] || ! valid_name_token "$id"; then
            err "Invalid catalog group line: $line"
            return 1
        fi
        if array_contains "$id" "${CATALOG_GROUP_IDS[@]}"; then
            err "Duplicate catalog group: $id"
            return 1
        fi
        CATALOG_GROUP_IDS+=("$id")
        CATALOG_GROUP_LABELS+=("$label")
        CATALOG_GROUP_DESCRIPTIONS+=("$desc")
    done <"$groups_file"
    ((${#CATALOG_GROUP_IDS[@]} > 0)) || { err "Catalog has no groups."; return 1; }

    while IFS= read -r line || [[ -n $line ]]; do
        line=${line%$'\r'}
        [[ -z $line || $line == \#* ]] && continue
        if ! valid_tab_fields "$line" 4; then
            err "Invalid catalog package line: $line"
            return 1
        fi
        IFS=$'\t' read -r name source grps desc <<<"$line"
        if [[ -z $name || -z $source || -z $grps || -z $desc ]] ||
            ! valid_name_token "$name" ||
            [[ ! $grps =~ ^[A-Za-z0-9][A-Za-z0-9@._+-]*(,[A-Za-z0-9][A-Za-z0-9@._+-]*)*$ ]]; then
            err "Invalid catalog package line: $line"
            return 1
        fi
        if array_contains "$name" "${CATALOG_PACKAGE_NAMES[@]}"; then
            err "Duplicate catalog package: $name"
            return 1
        fi
        if [[ $source != official && $source != aur ]]; then
            err "Unknown source for catalog package $name: $source"
            return 1
        fi
        IFS=',' read -r -a fields <<<"$grps"
        for group in "${fields[@]}"; do
            array_contains "$group" "${CATALOG_GROUP_IDS[@]}" || {
                err "Catalog package $name references unknown group: $group"
                return 1
            }
        done
        CATALOG_PACKAGE_NAMES+=("$name")
        CATALOG_PACKAGE_SOURCES+=("$source")
        CATALOG_PACKAGE_GROUPS+=("$grps")
        CATALOG_PACKAGE_DESCRIPTIONS+=("$desc")
    done <"$packages_file"
    ((${#CATALOG_PACKAGE_NAMES[@]} > 0)) || { err "Catalog has no packages."; return 1; }
    CATALOG_LOADED=1
}
