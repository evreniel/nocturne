#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared UI state is consumed by other modules.
# Raw terminal key decoding for the interactive installer.

if [[ -n ${NOCTURNE_TUI_KEYS_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_TUI_KEYS_LOADED=1

tui_read_key() {
    local mode=${1:-nav} key seq rest
    TUI_KEY=""
    TUI_CHAR=""
    if ! IFS= read -rsn1 -d '' key; then
        TUI_KEY=EOF
        return 0
    fi
    if [[ $key == $'\e' ]]; then
        seq=""
        IFS= read -rsn2 -t 0.05 -d '' seq || true
        case "$seq" in
            '[A'|'OA') TUI_KEY=UP ;;
            '[B'|'OB') TUI_KEY=DOWN ;;
            '[C'|'OC') TUI_KEY=RIGHT ;;
            '[D'|'OD') TUI_KEY=LEFT ;;
            '[H'|'OH') TUI_KEY=HOME ;;
            '[F'|'OF') TUI_KEY=END ;;
            '[5'|'[6'|'[1'|'[4'|'[3')
                rest=""
                IFS= read -rsn1 -t 0.05 -d '' rest || true
                case "${seq}${rest}" in
                    '[5~') TUI_KEY=PGUP ;;
                    '[6~') TUI_KEY=PGDN ;;
                    '[1~') TUI_KEY=HOME ;;
                    '[4~') TUI_KEY=END ;;
                    '[3~') TUI_KEY=DELETE ;;
                    *) TUI_KEY=UNKNOWN ;;
                esac
                ;;
            '') TUI_KEY=ESC ;;
            *) TUI_KEY=UNKNOWN ;;
        esac
        return 0
    fi
    case "$key" in
        ' ') TUI_KEY=SPACE ;;
        $'\r'|$'\n') TUI_KEY=ENTER ;;
        $'\x7f'|$'\b') TUI_KEY=BACKSPACE ;;
        $'\x03'|$'\x04'|$'\x07') TUI_KEY=ABORT ;;
        $'\x15') TUI_KEY=CLEAR ;;
        *)
            if [[ $mode == nav ]]; then
                case "$key" in
                    k|K) TUI_KEY=UP ;;
                    j|J) TUI_KEY=DOWN ;;
                    a|A) TUI_KEY=ALL ;;
                    q|Q) TUI_KEY=ABORT ;;
                    *) TUI_KEY=CHAR; TUI_CHAR=$key ;;
                esac
            else
                TUI_KEY=CHAR
                TUI_CHAR=$key
            fi
            ;;
    esac
}
