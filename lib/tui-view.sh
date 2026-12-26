#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared UI state is consumed by other modules.
# Framed banner, rows, and footer for the installer TUI.

if [[ -n ${NOCTURNE_TUI_VIEW_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_TUI_VIEW_LOADED=1

tui_row() {
    local row=$1 content=${2:-}
    printf '\e[%d;1H%s\e[2K%s%s%s' "$row" "$TUI_BG" "$TUI_FG" "$content" "$TUI_RESET"
}

tui_fit() {
    local text=$1 width=$2
    if ((width <= 0)); then
        return 0
    fi
    if ((${#text} <= width)); then
        printf '%s' "$text"
        return 0
    fi
    if ((width == 1)); then
        printf '%s' "${text:0:1}"
        return 0
    fi
    printf '%s..' "${text:0:width-2}"
}

tui_repeat_char() {
    local char=$1 count=$2 out
    if ((count <= 0)); then
        return 0
    fi
    printf -v out '%*s' "$count" ''
    printf '%s' "${out// /$char}"
}

tui_banner() {
    local title=$1 subtitle=$2 tag=${3:-} line left_plain gap
    title=$(tui_fit "$title" $((TUI_COLS - 14)))
    subtitle=$(tui_fit "$subtitle" $((TUI_COLS - 6)))
    if ((TUI_COLS < 60)); then
        line="  ${TUI_CRIMSON}${TUI_BOLD}/\\${TUI_RESET}  ${TUI_IVORY}${TUI_BOLD}NOCTURNE${TUI_RESET}"
        tui_row 1 "$line"
        line="  ${TUI_CRIMSON}${TUI_BOLD}/  \\${TUI_RESET} ${TUI_MUTED}crimson tide${TUI_RESET}"
        tui_row 2 "$line"
    else
        line="    ${TUI_CRIMSON}${TUI_BOLD}/\\${TUI_RESET}     ${TUI_IVORY}${TUI_BOLD}N O C T U R N E${TUI_RESET}  ${TUI_DIM}//${TUI_RESET}  ${TUI_TEAL}CRIMSON TIDE INSTALLER${TUI_RESET}"
        tui_row 1 "$line"
        line="   ${TUI_CRIMSON}${TUI_BOLD}/  \\${TUI_RESET}    ${TUI_MUTED}shark-fin service${TUI_RESET}  ${TUI_DIM}/${TUI_RESET}  ${TUI_TEAL}Ellen Joe inspired${TUI_RESET}"
        tui_row 2 "$line"
    fi
    line="  ${TUI_TEAL}$(tui_repeat_char '~' $((TUI_COLS - 3)))${TUI_RESET}"
    tui_row 3 "$line"
    left_plain="  > $title"
    gap=$((TUI_COLS - ${#left_plain} - ${#tag} - 4))
    if [[ -n $tag ]] && ((gap >= 1)); then
        printf -v line '%*s' "$gap" ''
        tui_row 4 "  ${TUI_CRIMSON}${TUI_BOLD}>${TUI_RESET} ${TUI_IVORY}${TUI_BOLD}${title}${TUI_RESET}${line}${TUI_TEAL}${tag}${TUI_RESET}"
    else
        tui_row 4 "  ${TUI_CRIMSON}${TUI_BOLD}>${TUI_RESET} ${TUI_IVORY}${TUI_BOLD}${title}${TUI_RESET}"
    fi
    tui_row 5 "    ${TUI_MUTED}${subtitle}${TUI_RESET}"
    tui_row 6 ""
}

tui_footer() {
    local mode=$1 plain styled pad width row=$TUI_ROWS
    case "$mode" in
        multi)
            plain="  SPACE toggle   ENTER confirm   UP/DOWN move   A all   Q quit"
            styled="  ${TUI_CRIMSON}SPACE${TUI_MUTED} toggle   ${TUI_CRIMSON}ENTER${TUI_MUTED} confirm   ${TUI_CRIMSON}UP/DOWN${TUI_MUTED} move   ${TUI_CRIMSON}A${TUI_MUTED} all   ${TUI_CRIMSON}Q${TUI_MUTED} quit"
            if ((${#plain} > TUI_COLS - 2)); then
                plain="  SPACE toggle  ENTER confirm  UP/DOWN move  Q quit"
                styled="  ${TUI_CRIMSON}SPACE${TUI_MUTED} toggle  ${TUI_CRIMSON}ENTER${TUI_MUTED} confirm  ${TUI_CRIMSON}UP/DOWN${TUI_MUTED} move  ${TUI_CRIMSON}Q${TUI_MUTED} quit"
            fi
            if ((${#plain} > TUI_COLS - 2)); then
                plain="  SPACE=toggle  ENTER=ok  Q=quit"
                styled="  ${TUI_CRIMSON}SPACE${TUI_MUTED}=toggle  ${TUI_CRIMSON}ENTER${TUI_MUTED}=ok  ${TUI_CRIMSON}Q${TUI_MUTED}=quit"
            fi
            ;;
        single)
            plain="  ENTER confirm   UP/DOWN move   Q quit"
            styled="  ${TUI_CRIMSON}ENTER${TUI_MUTED} confirm   ${TUI_CRIMSON}UP/DOWN${TUI_MUTED} move   ${TUI_CRIMSON}Q${TUI_MUTED} quit"
            if ((${#plain} > TUI_COLS - 2)); then
                plain="  ENTER=ok  Q=quit"
                styled="  ${TUI_CRIMSON}ENTER${TUI_MUTED}=ok  ${TUI_CRIMSON}Q${TUI_MUTED}=quit"
            fi
            ;;
        filter)
            plain="  TYPE filter   SPACE toggle   ENTER confirm   UP/DOWN move   ESC cancel"
            styled="  ${TUI_CRIMSON}TYPE${TUI_MUTED} filter   ${TUI_CRIMSON}SPACE${TUI_MUTED} toggle   ${TUI_CRIMSON}ENTER${TUI_MUTED} confirm   ${TUI_CRIMSON}UP/DOWN${TUI_MUTED} move   ${TUI_CRIMSON}ESC${TUI_MUTED} cancel"
            if ((${#plain} > TUI_COLS - 2)); then
                plain="  TYPE filter  SPACE toggle  ENTER confirm  ESC cancel"
                styled="  ${TUI_CRIMSON}TYPE${TUI_MUTED} filter  ${TUI_CRIMSON}SPACE${TUI_MUTED} toggle  ${TUI_CRIMSON}ENTER${TUI_MUTED} confirm  ${TUI_CRIMSON}ESC${TUI_MUTED} cancel"
            fi
            if ((${#plain} > TUI_COLS - 2)); then
                plain="  SPACE=toggle  ENTER=ok  ESC=quit"
                styled="  ${TUI_CRIMSON}SPACE${TUI_MUTED}=toggle  ${TUI_CRIMSON}ENTER${TUI_MUTED}=ok  ${TUI_CRIMSON}ESC${TUI_MUTED}=quit"
            fi
            ;;
        *)
            plain="  ENTER confirm   ESC skip   BACKSPACE delete   LEFT/RIGHT move"
            styled="  ${TUI_CRIMSON}ENTER${TUI_MUTED} confirm   ${TUI_CRIMSON}ESC${TUI_MUTED} skip   ${TUI_CRIMSON}BACKSPACE${TUI_MUTED} delete   ${TUI_CRIMSON}LEFT/RIGHT${TUI_MUTED} move"
            if ((${#plain} > TUI_COLS - 2)); then
                plain="  ENTER confirm  ESC skip  BACKSPACE delete"
                styled="  ${TUI_CRIMSON}ENTER${TUI_MUTED} confirm  ${TUI_CRIMSON}ESC${TUI_MUTED} skip  ${TUI_CRIMSON}BACKSPACE${TUI_MUTED} delete"
            fi
            if ((${#plain} > TUI_COLS - 2)); then
                plain="  ENTER=ok  ESC=skip"
                styled="  ${TUI_CRIMSON}ENTER${TUI_MUTED}=ok  ${TUI_CRIMSON}ESC${TUI_MUTED}=skip"
            fi
            ;;
    esac
    width=$((TUI_COLS - 1 - ${#plain}))
    ((width < 0)) && width=0
    printf -v pad '%*s' "$width" ''
    tui_row "$row" "${TUI_SURFACE}${styled}${pad}${TUI_RESET}"
}
