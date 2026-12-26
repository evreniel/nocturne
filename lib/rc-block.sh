#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared globals are consumed by other modules.
# Atomic, marker-aware rewrites for managed shell rc blocks.

if [[ -n ${NOCTURNE_RC_BLOCK_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_RC_BLOCK_LOADED=1

RC_BLOCK_TMP=""
RC_BLOCK_FOUND=0

rc_block_tmp_for() {
    local target=$1 dir base
    dir=$(dirname -- "$target") || return 1
    base=$(basename -- "$target") || return 1
    mktemp -- "$dir/.${base}.nocturne.XXXXXX"
}

rc_block_stage_apply() {
    local target=$1 block=$2 start=$3 end=$4
    local line skip=0 found=0 tmp
    tmp=$(rc_block_tmp_for "$target") || return 1
    if [[ -f $target ]]; then
        while IFS= read -r line || [[ -n $line ]]; do
            if [[ $line == "$start" ]]; then
                if ((skip)); then
                    err "Incomplete Nocturne block markers in $target."
                    rm -f -- "$tmp"
                    return 1
                fi
                printf '%s\n' "$block" >>"$tmp" || { rm -f -- "$tmp"; return 1; }
                skip=1
                found=1
                continue
            fi
            if ((skip)); then
                if [[ $line == "$end" ]]; then skip=0; fi
                continue
            fi
            if [[ $line == "$end" ]]; then
                err "Unexpected Nocturne block end marker in $target."
                rm -f -- "$tmp"
                return 1
            fi
            printf '%s\n' "$line" >>"$tmp" || { rm -f -- "$tmp"; return 1; }
        done <"$target" || { rm -f -- "$tmp"; return 1; }
        if ((skip)); then
            err "Incomplete Nocturne block markers in $target."
            rm -f -- "$tmp"
            return 1
        fi
        if ((found == 0)); then
            printf '%s\n' "$block" >>"$tmp" || { rm -f -- "$tmp"; return 1; }
        fi
    else
        printf '%s\n' "$block" >"$tmp" || { rm -f -- "$tmp"; return 1; }
    fi
    RC_BLOCK_TMP=$tmp
    RC_BLOCK_FOUND=$found
    return 0
}

rc_block_stage_remove() {
    local target=$1 start=$2 end=$3
    local line skip=0 found=0 tmp
    tmp=$(rc_block_tmp_for "$target") || return 1
    while IFS= read -r line || [[ -n $line ]]; do
        if [[ $line == "$start" ]]; then
            if ((skip)); then
                err "Incomplete Nocturne block markers in $target."
                rm -f -- "$tmp"
                return 1
            fi
            skip=1
            found=1
            continue
        fi
        if [[ $line == "$end" ]]; then
            if ((skip == 0)); then
                err "Unexpected Nocturne block end marker in $target."
                rm -f -- "$tmp"
                return 1
            fi
            skip=0
            continue
        fi
        ((skip)) && continue
        printf '%s\n' "$line" >>"$tmp" || { rm -f -- "$tmp"; return 1; }
    done <"$target" || { rm -f -- "$tmp"; return 1; }
    if ((skip)); then
        err "Incomplete Nocturne block markers in $target."
        rm -f -- "$tmp"
        return 1
    fi
    if ((found == 0)); then
        rm -f -- "$tmp"
        RC_BLOCK_TMP=""
        return 2
    fi
    RC_BLOCK_TMP=$tmp
    return 0
}
