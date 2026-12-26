#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared UI state is consumed by other modules.
# Single-line text input for the interactive installer.

if [[ -n ${NOCTURNE_TUI_INPUT_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_TUI_INPUT_LOADED=1

TUI_INPUT_TITLE=""
TUI_INPUT_SUBTITLE=""
TUI_INPUT_TAG=""
TUI_INPUT_LABEL=""
TUI_INPUT_VALUE=""
TUI_INPUT_CURSOR=0

tui_input_apply_key() {
    local before after
    case "$TUI_KEY" in
        LEFT) ((TUI_INPUT_CURSOR > 0)) && TUI_INPUT_CURSOR=$((TUI_INPUT_CURSOR - 1)) ;;
        RIGHT)
            if ((TUI_INPUT_CURSOR < ${#TUI_INPUT_VALUE})); then
                TUI_INPUT_CURSOR=$((TUI_INPUT_CURSOR + 1))
            fi
            ;;
        HOME) TUI_INPUT_CURSOR=0 ;;
        END) TUI_INPUT_CURSOR=${#TUI_INPUT_VALUE} ;;
        BACKSPACE)
            if ((TUI_INPUT_CURSOR > 0)); then
                before=${TUI_INPUT_VALUE:0:TUI_INPUT_CURSOR-1}
                after=${TUI_INPUT_VALUE:TUI_INPUT_CURSOR}
                TUI_INPUT_VALUE="${before}${after}"
                TUI_INPUT_CURSOR=$((TUI_INPUT_CURSOR - 1))
            fi
            ;;
        CLEAR)
            TUI_INPUT_VALUE=""
            TUI_INPUT_CURSOR=0
            ;;
        CHAR)
            before=${TUI_INPUT_VALUE:0:TUI_INPUT_CURSOR}
            after=${TUI_INPUT_VALUE:TUI_INPUT_CURSOR}
            TUI_INPUT_VALUE="${before}${TUI_CHAR}${after}"
            TUI_INPUT_CURSOR=$((TUI_INPUT_CURSOR + 1))
            ;;
    esac
    return 0
}

tui_input_draw() {
    local width=$((TUI_COLS - 9)) before after cursor_char after_rest text_len gap pad row=8
    tui_banner "$TUI_INPUT_TITLE" "$TUI_INPUT_SUBTITLE" "$TUI_INPUT_TAG"
    tui_row 7 "    ${TUI_MUTED}${TUI_INPUT_LABEL}${TUI_RESET}"
    before=${TUI_INPUT_VALUE:0:TUI_INPUT_CURSOR}
    after=${TUI_INPUT_VALUE:TUI_INPUT_CURSOR}
    while ((${#before} + ${#after} > width - 1)); do
        before=${before:1}
    done
    cursor_char=${after:0:1}
    after_rest=${after:1}
    [[ -n $cursor_char ]] || cursor_char=" "
    text_len=$((9 + ${#before} + 1 + ${#after_rest}))
    gap=$((TUI_COLS - 1 - text_len))
    ((gap < 0)) && gap=0
    printf -v pad '%*s' "$gap" ''
    tui_row "$row" "${TUI_SURFACE}  > ${TUI_IVORY}${before}${TUI_RESET}${TUI_SURFACE}${TUI_CRIMSON}${TUI_REVERSE}${cursor_char}${TUI_UNREVERSE}${TUI_IVORY}${after_rest}${TUI_SURFACE}${pad}${TUI_RESET}"
    tui_row 9 "    ${TUI_MUTED}Blank name skips saving.${TUI_RESET}"
    tui_footer input
}

tui_input_run() {
    TUI_INPUT_TITLE=$1
    TUI_INPUT_SUBTITLE=$2
    TUI_INPUT_TAG=$3
    TUI_INPUT_LABEL=$4
    TUI_INPUT_VALUE=${5:-}
    TUI_INPUT_CURSOR=${#TUI_INPUT_VALUE}
    tui_begin || return 1
    tui_size
    tui_clear
    while true; do
        tui_size
        tui_input_draw
        tui_read_key text
        case "$TUI_KEY" in
            ENTER)
                tui_end
                return 0
                ;;
            ABORT|EOF|ESC)
                tui_end
                return 1
                ;;
            *)
                tui_input_apply_key
                ;;
        esac
    done
}
