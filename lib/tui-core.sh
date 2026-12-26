#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared UI state is consumed by other modules.
# Terminal lifecycle and palette for the interactive installer.

if [[ -n ${NOCTURNE_TUI_CORE_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_TUI_CORE_LOADED=1

TUI_ACTIVE=0
TUI_ROWS=24
TUI_COLS=80
TUI_LIST_TOP=8
TUI_LIST_HEIGHT=14
TUI_STTY=""
TUI_PREV_EXIT=""
TUI_PREV_INT=""
TUI_PREV_TERM=""
TUI_KEY=""
TUI_CHAR=""

TUI_RESET=$'\e[0m'
TUI_BOLD=$'\e[1m'
TUI_REVERSE=$'\e[7m'
TUI_UNREVERSE=$'\e[27m'
TUI_BG=$'\e[48;2;11;14;19m'
TUI_SURFACE=$'\e[48;2;20;25;34m'
TUI_HOVER=$'\e[48;2;28;34;44m'
TUI_FG=$'\e[38;2;232;228;221m'
TUI_IVORY=$'\e[38;2;247;244;238m'
TUI_CRIMSON=$'\e[38;2;234;83;103m'
TUI_TEAL=$'\e[38;2;63;167;178m'
TUI_MUTED=$'\e[38;2;154;163;178m'
TUI_DIM=$'\e[38;2;59;68;84m'
TUI_YELLOW=$'\e[38;2;217;181;109m'

tui_available() {
    [[ -t 0 && -t 1 && ${TERM:-dumb} != dumb && -z ${NO_COLOR:-} ]]
}

tui_restore_term() {
    ((TUI_ACTIVE)) || return 0
    TUI_ACTIVE=0
    stty "$TUI_STTY" <&0 2>/dev/null || true
    printf '\e[0m\e[?25h\e[?1049l'
}

tui_restore_traps() {
    if [[ -n $TUI_PREV_EXIT ]]; then eval "$TUI_PREV_EXIT"; else trap - EXIT; fi
    if [[ -n $TUI_PREV_INT ]]; then eval "$TUI_PREV_INT"; else trap - INT; fi
    if [[ -n $TUI_PREV_TERM ]]; then eval "$TUI_PREV_TERM"; else trap - TERM; fi
    TUI_PREV_EXIT=""
    TUI_PREV_INT=""
    TUI_PREV_TERM=""
}

tui_end() {
    ((TUI_ACTIVE)) || return 0
    tui_restore_term
    tui_restore_traps
}

tui_signal_exit() {
    tui_end
    exit 130
}

tui_begin() {
    ((TUI_ACTIVE)) && return 0
    TUI_STTY=$(stty -g <&0 2>/dev/null) || return 1
    stty -echo -icanon -isig -icrnl -ixon min 1 time 0 <&0 2>/dev/null || return 1
    TUI_PREV_EXIT=$(trap -p EXIT || true)
    TUI_PREV_INT=$(trap -p INT || true)
    TUI_PREV_TERM=$(trap -p TERM || true)
    trap 'tui_restore_term' EXIT
    trap 'tui_signal_exit' INT TERM
    TUI_ACTIVE=1
    printf '\e[?1049h\e[?25l'
    tui_size
    return 0
}

tui_size() {
    local rows cols
    if read -r rows cols < <(stty size <&0 2>/dev/null); then
        if [[ $rows =~ ^[0-9]+$ && $cols =~ ^[0-9]+$ ]]; then
            TUI_ROWS=$rows
            TUI_COLS=$cols
        fi
    fi
    ((TUI_ROWS < 12)) && TUI_ROWS=12
    ((TUI_COLS < 40)) && TUI_COLS=40
    TUI_LIST_TOP=8
    TUI_LIST_HEIGHT=$((TUI_ROWS - 10))
    ((TUI_LIST_HEIGHT < 1)) && TUI_LIST_HEIGHT=1
    return 0
}

tui_clear() {
    printf '\e[H%s\e[2J' "$TUI_BG"
}
