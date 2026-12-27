#!/usr/bin/env bash
# Installed state and ownership checks for Nocturne managed files.

if [[ -n ${NOCTURNE_MANAGED_STATE_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_MANAGED_STATE_LOADED=1

MANAGED_STATE_FILE="$STATE_DIR/managed-files.tsv"
INSTALL_ROOT_FILE="$STATE_DIR/root"

file_sha256() {
    local output
    output=$(sha256sum -- "$1") || return 1
    printf '%s\n' "${output%% *}"
}

managed_state_hash() {
    local rel=$1 key hash
    [[ -f $MANAGED_STATE_FILE && ! -L $MANAGED_STATE_FILE ]] || return 1
    while IFS=$'\t' read -r key hash; do
        if [[ $key == "$rel" ]]; then
            printf '%s\n' "$hash"
            return 0
        fi
    done <"$MANAGED_STATE_FILE"
    return 1
}

managed_file_owned() {
    local rel=$1 target=$2 source stored current
    [[ -f $target && ! -L $target ]] || return 1
    source=$(managed_source_for "$rel") || return 1
    cmp -s -- "$target" "$source" && return 0
    stored=$(managed_state_hash "$rel") || return 1
    current=$(file_sha256 "$target") || return 1
    [[ $current == "$stored" ]]
}

managed_parents_real() {
    local rel=$1 prefix="" segment
    local -a parts=()
    IFS='/' read -r -a parts <<<"${rel%/*}"
    for segment in "${parts[@]}"; do
        if [[ -z $prefix ]]; then prefix=$segment; else prefix="$prefix/$segment"; fi
        [[ -L $HOME/$prefix ]] && return 1
    done
    return 0
}

write_state_file() {
    local dest=$1 content=$2 tmp
    tmp=$(mktemp -- "$STATE_DIR/.state.XXXXXX") || return 1
    if ! printf '%s\n' "$content" >"$tmp" ||
        ! chmod 644 -- "$tmp" ||
        ! mv -fT -- "$tmp" "$dest"; then
        rm -f -- "$tmp"
        return 1
    fi
}

managed_write_state() {
    local rel source hash content=""
    ((DRY_RUN)) && return 0
    mkdir -p -- "$STATE_DIR" || return 1
    for rel in "${MANAGED_RELS[@]}"; do
        source=$(managed_source_for "$rel") || return 1
        hash=$(file_sha256 "$source") || return 1
        content+="$rel"$'\t'"$hash"$'\n'
    done
    write_state_file "$MANAGED_STATE_FILE" "${content%$'\n'}" || return 1
    write_state_file "$INSTALL_ROOT_FILE" "$NOCTURNE_ROOT"
}

managed_state_clear() {
    ((DRY_RUN)) && return 0
    rm -f -- "$MANAGED_STATE_FILE"
}

managed_root_clear() {
    ((DRY_RUN)) && return 0
    rm -f -- "$INSTALL_ROOT_FILE"
}
