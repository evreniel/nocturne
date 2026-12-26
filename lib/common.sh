#!/usr/bin/env bash
# Shared helpers for the Nocturne installer modules.

if [[ -n ${NOCTURNE_COMMON_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_COMMON_LOADED=1

NOCTURNE_ROOT=${NOCTURNE_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/nocturne"
NOCTURNE_WARNINGS=0
# shellcheck disable=SC2034 # BACKUP_ROOT is used by lib/dotfiles.sh
BACKUP_ROOT="$STATE_DIR/backups"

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
