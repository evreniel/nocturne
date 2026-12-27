#!/usr/bin/env bash
# Shared helpers for the Nocturne installer modules.

if [[ -n ${NOCTURNE_COMMON_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_COMMON_LOADED=1

NOCTURNE_ROOT=${NOCTURNE_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
NOCTURNE_WARNINGS=0

if [[ -t 1 && -z ${NO_COLOR:-} ]]; then
    C_RESET=$'\e[0m'
    C_BOLD=$'\e[1m'
    C_RED=$'\e[31m'
    C_GREEN=$'\e[32m'
    C_YELLOW=$'\e[33m'
else
    C_RESET=""
    C_BOLD=""
    C_RED=""
    C_GREEN=""
    C_YELLOW=""
fi

section() {
    printf '\n%s== %s ==%s\n' "$C_BOLD" "$*" "$C_RESET"
}

info() {
    printf '  %s\n' "$*"
}

ok() {
    printf '  %s%s%s\n' "$C_GREEN" "$*" "$C_RESET"
}

warn() {
    NOCTURNE_WARNINGS=$((NOCTURNE_WARNINGS + 1))
    printf '  %swarning:%s %s\n' "$C_YELLOW" "$C_RESET" "$*" >&2
}

err() {
    printf '  %serror:%s %s\n' "$C_RED" "$C_RESET" "$*" >&2
}

die() {
    err "$*"
    exit 1
}

if [[ -n ${XDG_STATE_HOME:-} ]]; then
    case "$XDG_STATE_HOME" in
        /*) ;;
        *) die "XDG_STATE_HOME must be an absolute path: $XDG_STATE_HOME" ;;
    esac
    if [[ $XDG_STATE_HOME == *$'\t'* || $XDG_STATE_HOME == *$'\n'* ||
        $XDG_STATE_HOME == *$'\r'* ]]; then
        die "XDG_STATE_HOME contains control characters."
    fi
    case "$XDG_STATE_HOME/" in
        */../*|*/./*) die "XDG_STATE_HOME must not contain dot path segments: $XDG_STATE_HOME" ;;
    esac
fi
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/nocturne"
# shellcheck disable=SC2034 # BACKUP_ROOT is used by lib/dotfiles.sh
BACKUP_ROOT="$STATE_DIR/backups"

quote_cmd() {
    local out="" arg q
    for arg in "$@"; do
        printf -v q '%q' "$arg"
        out+=" $q"
    done
    printf '%s\n' "${out# }"
}

run_cmd() {
    if ((DRY_RUN)); then
        printf '  [dry-run] %s\n' "$(quote_cmd "$@")"
        return 0
    fi
    "$@"
}

array_contains() {
    local needle=$1 item
    shift
    for item in "$@"; do
        [[ $item == "$needle" ]] && return 0
    done
    return 1
}

valid_name_token() {
    local value=$1
    [[ -n $value && $value =~ ^[A-Za-z0-9][A-Za-z0-9@._+-]*$ ]]
}

valid_name_or_dash() {
    [[ $1 == - ]] || valid_name_token "$1"
}

valid_tab_fields() {
    local line=$1 count=$2 tabs
    tabs=${line//[^$'\t']/}
    ((${#tabs} == count - 1))
}

valid_retention() { [[ $1 =~ ^[1-9][0-9]{0,5}$ ]]; }

# shellcheck disable=SC2034 # Shared global is consumed by other modules.
BACKUP_RETENTION=10

retention_set() {
    valid_retention "$1" || die "Backup retention must be a positive integer: $1"
    BACKUP_RETENTION=$1
}

retention_apply_defaults() {
    # shellcheck disable=SC2034 # Shared global is consumed by other modules.
    BACKUP_RETENTION=10
    [[ -z ${NOCTURNE_BACKUP_RETENTION:-} ]] || retention_set "$NOCTURNE_BACKUP_RETENTION"
}

snapshot_cleanup_empty() {
    local snap=$1 rest
    [[ $snap == "$BACKUP_ROOT"/* && ${snap#"$BACKUP_ROOT"/} != */* ]] || return 1
    [[ -d $snap && ! -L $snap ]] || return 1
    find "$snap" -mindepth 1 -depth -type d -empty -delete 2>/dev/null || return 1
    rest=$(find "$snap" -mindepth 1 ! -path "$snap/manifest.tsv" -print -quit 2>/dev/null) || return 1
    [[ -z $rest ]] || return 1
    rm -f -- "$snap/manifest.tsv" || return 1
    rmdir -- "$snap" 2>/dev/null
}

validate_rel_path() {
    local rel=$1 part
    local -a parts=()
    [[ -n $rel && $rel != /* && $rel != */ ]] || return 1
    [[ $rel != *$'\t'* && $rel != *$'\n'* && $rel != *$'\r'* ]] || return 1
    IFS='/' read -r -a parts <<<"$rel"
    ((${#parts[@]} > 0)) || return 1
    for part in "${parts[@]}"; do
        [[ -n $part && $part != . && $part != .. ]] || return 1
    done
    return 0
}
