#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared globals are consumed by other modules.
# Dotfile component catalog, availability, and selection helpers.

if [[ -n ${NOCTURNE_COMPONENTS_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_COMPONENTS_LOADED=1

COMPONENTS_LOADED=0
COMPONENT_IDS=()
COMPONENT_GROUPS=()
COMPONENT_LABELS=()
COMPONENT_DIRS=()
COMPONENT_PACKAGES=()
COMPONENT_COMMANDS=()
COMPONENT_AVAIL_REASON=""

components_load() {
    ((COMPONENTS_LOADED)) && return 0
    COMPONENT_IDS=()
    COMPONENT_GROUPS=()
    COMPONENT_LABELS=()
    COMPONENT_DIRS=()
    COMPONENT_PACKAGES=()
    COMPONENT_COMMANDS=()
    local file="$NOCTURNE_ROOT/data/catalog/components.tsv" line
    [[ -r $file ]] || { err "Component catalog not found: $file"; return 1; }
    while IFS= read -r line || [[ -n $line ]]; do
        line=${line%$'\r'}
        [[ -z $line || $line == \#* ]] && continue
        local id group label dir pkg cmd
        if ! valid_tab_fields "$line" 6; then
            err "Invalid component catalog line: $line"
            return 1
        fi
        IFS=$'\t' read -r id group label dir pkg cmd <<<"$line"
        if [[ -z $label ]] || ! valid_name_token "$id" ||
            ! valid_name_token "$group" || ! valid_name_token "$dir" ||
            ! valid_name_or_dash "$pkg" || ! valid_name_or_dash "$cmd"; then
            err "Invalid component catalog line: $line"
            return 1
        fi
        if array_contains "$id" "${COMPONENT_IDS[@]}"; then
            err "Duplicate component: $id"
            return 1
        fi
        COMPONENT_IDS+=("$id")
        COMPONENT_GROUPS+=("$group")
        COMPONENT_LABELS+=("$label")
        COMPONENT_DIRS+=("$dir")
        COMPONENT_PACKAGES+=("$pkg")
        COMPONENT_COMMANDS+=("$cmd")
    done <"$file"
    ((${#COMPONENT_IDS[@]} > 0)) || { err "Component catalog is empty."; return 1; }
    COMPONENTS_LOADED=1
}

component_index() {
    local needle=$1 i
    for ((i = 0; i < ${#COMPONENT_IDS[@]}; i++)); do
        if [[ ${COMPONENT_IDS[$i]} == "$needle" ]]; then
            printf '%d\n' "$((i + 1))"
            return 0
        fi
    done
    return 1
}

component_exists() { component_index "$1" >/dev/null 2>&1; }

component_field() {
    local field=$1 id=$2 index
    index=$(component_index "$id") || return 1
    case "$field" in
        group) printf '%s\n' "${COMPONENT_GROUPS[$((index - 1))]}" ;;
        label) printf '%s\n' "${COMPONENT_LABELS[$((index - 1))]}" ;;
        dir) printf '%s\n' "${COMPONENT_DIRS[$((index - 1))]}" ;;
        package) printf '%s\n' "${COMPONENT_PACKAGES[$((index - 1))]}" ;;
        command) printf '%s\n' "${COMPONENT_COMMANDS[$((index - 1))]}" ;;
        *) return 1 ;;
    esac
}

component_available() {
    local id=$1 index group dir pkg cmd
    COMPONENT_AVAIL_REASON=""
    index=$(component_index "$id") || {
        COMPONENT_AVAIL_REASON="unknown component"
        return 1
    }
    group=${COMPONENT_GROUPS[$((index - 1))]}
    dir=${COMPONENT_DIRS[$((index - 1))]}
    pkg=${COMPONENT_PACKAGES[$((index - 1))]}
    cmd=${COMPONENT_COMMANDS[$((index - 1))]}

    if [[ ! -d "$NOCTURNE_ROOT/stow/$dir" || -L "$NOCTURNE_ROOT/stow/$dir" ]]; then
        COMPONENT_AVAIL_REASON="config files are not shipped yet"
        return 1
    fi
    [[ $group == core ]] && return 0

    if [[ $pkg != - ]]; then
        if array_contains "$pkg" "${SELECTED_PACKAGES[@]}" || package_satisfied "$pkg"; then
            return 0
        fi
        if [[ $cmd != - ]] && command -v "$cmd" >/dev/null 2>&1; then
            return 0
        fi
        COMPONENT_AVAIL_REASON="package $pkg is not installed or selected"
        return 1
    fi
    if [[ $cmd != - ]] && ! command -v "$cmd" >/dev/null 2>&1; then
        COMPONENT_AVAIL_REASON="command $cmd is not installed"
        return 1
    fi
    return 0
}

component_group_ids() {
    local i id
    for ((i = 0; i < ${#COMPONENT_IDS[@]}; i++)); do
        id=${COMPONENT_GROUPS[$i]}
        if ! array_contains "$id" "${_seen_groups[@]:-}"; then
            _seen_groups+=("$id")
            printf '%s\n' "$id"
        fi
    done
    unset _seen_groups
}

component_group_label() {
    case "$1" in
        core) printf 'Core desktop\n' ;;
        terminals) printf 'Other terminals\n' ;;
        shells) printf 'Shells\n' ;;
        cli-tools) printf 'Shell tool configs\n' ;;
        editors) printf 'Editor app configs\n' ;;
        *) printf '%s\n' "$1" ;;
    esac
}

component_ids_available() {
    local i
    for ((i = 0; i < ${#COMPONENT_IDS[@]}; i++)); do
        component_available "${COMPONENT_IDS[$i]}" && printf '%s\n' "${COMPONENT_IDS[$i]}"
    done
}
