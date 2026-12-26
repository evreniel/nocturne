#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared UI state is consumed by other modules.
# List rendering for the interactive picker.

if [[ -n ${NOCTURNE_TUI_PICKER_DRAW_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_TUI_PICKER_DRAW_LOADED=1

tui_pick_draw() {
    local count=${#TUI_PICK_VISIBLE[@]} height=$TUI_LIST_HEIGHT pos row i idx label meta lock box
    local selected_count range first last left desc pad bg prefix label_style meta_style box_style
    local avail mlen maxlabel text_len gap
    tui_banner "$TUI_PICK_TITLE" "$TUI_PICK_SUBTITLE" "$TUI_PICK_TAG"
    selected_count=$(tui_pick_selected_count)
    range=""
    if ((count > 0)); then
        first=$((TUI_PICK_SCROLL + 1))
        last=$((TUI_PICK_SCROLL + height))
        ((last > count)) && last=$count
        range="${first}-${last} of ${count}"
    fi
    if [[ -n $TUI_PICK_NOTE ]]; then
        left=$(tui_fit "  ${TUI_PICK_NOTE}" $((TUI_COLS - 2)))
        tui_row 7 "${TUI_YELLOW}${left}${TUI_RESET}"
    elif ((TUI_PICK_FILTERABLE)); then
        if [[ -n $TUI_PICK_FILTER ]]; then
            left="  Filter: ${TUI_PICK_FILTER} (${selected_count} selected)"
        else
            left="  Type to filter packages"
        fi
        left=$(tui_fit "$left" $((TUI_COLS - ${#range} - 4)))
        tui_row 7 "${TUI_MUTED}${left}${TUI_RESET}  ${TUI_TEAL}${range}${TUI_RESET}"
    elif ((TUI_PICK_SINGLE)); then
        tui_row 7 "  ${TUI_TEAL}${range}${TUI_RESET}"
    else
        tui_row 7 "  ${TUI_IVORY}${selected_count} selected${TUI_RESET}  ${TUI_TEAL}${range}${TUI_RESET}"
    fi
    for ((pos = 0; pos < height; pos++)); do
        row=$((TUI_LIST_TOP + pos))
        i=$((TUI_PICK_SCROLL + pos))
        if ((i >= count)); then
            tui_row "$row" ""
            continue
        fi
        idx=${TUI_PICK_VISIBLE[$i]}
        label=${TUI_PICK_ITEMS[$idx]}
        meta=${TUI_PICK_META[$idx]}
        lock=${TUI_PICK_LOCK[$idx]}
        if ((TUI_PICK_SINGLE)); then
            if ((i == TUI_PICK_CURSOR)); then box="(o)"; else box="( )"; fi
        elif [[ -n $lock ]]; then
            box="[-]"
        elif ((TUI_PICK_ON[idx])); then
            box="[x]"
        else
            box="[ ]"
        fi
        avail=$((TUI_COLS - 9))
        mlen=0
        [[ -n $meta ]] && mlen=${#meta}
        maxlabel=$((avail - mlen - 2))
        ((maxlabel < 4)) && maxlabel=4
        label=$(tui_fit "$label" "$maxlabel")
        if [[ -n $meta ]]; then
            meta=$(tui_fit "$meta" $((avail - ${#label} - 2)))
        fi
        text_len=$((8 + ${#label}))
        [[ -n $meta ]] && text_len=$((text_len + 2 + ${#meta}))
        gap=$((TUI_COLS - text_len - 1))
        ((gap < 0)) && gap=0
        printf -v pad '%*s' "$gap" ''
        if ((i == TUI_PICK_CURSOR)); then
            bg=$TUI_HOVER
            prefix="  > "
            label_style="${TUI_IVORY}${TUI_BOLD}"
            box_style=$TUI_CRIMSON
        else
            bg=""
            prefix="    "
            label_style=$TUI_FG
            box_style=$TUI_MUTED
        fi
        if [[ -n $lock ]]; then
            box_style=$TUI_DIM
            label_style=$TUI_DIM
            meta_style=$TUI_DIM
        elif [[ $meta == *AUR* ]]; then
            meta_style=$TUI_YELLOW
        else
            meta_style=$TUI_TEAL
        fi
        tui_row "$row" "${bg}${prefix}${box_style}${box}${label_style} ${label}${bg}${pad}${meta:+  }${meta_style}${meta}${TUI_RESET}"
    done
    desc=""
    if ((count > 0)) && ((TUI_PICK_CURSOR < count)); then
        idx=${TUI_PICK_VISIBLE[$TUI_PICK_CURSOR]}
        if [[ -n ${TUI_PICK_LOCK[$idx]} ]]; then
            desc="Unavailable: ${TUI_PICK_LOCK[$idx]}"
        else
            desc=${TUI_PICK_DESC[$idx]}
        fi
    elif ((count == 0)); then
        desc=$TUI_PICK_EMPTY
    fi
    desc=$(tui_fit "$desc" $((TUI_COLS - 5)))
    tui_row $((TUI_ROWS - 2)) "    ${TUI_MUTED}${desc}${TUI_RESET}"
    tui_row $((TUI_ROWS - 1)) ""
    if ((TUI_PICK_FILTERABLE)); then
        tui_footer filter
    elif ((TUI_PICK_SINGLE)); then
        tui_footer single
    else
        tui_footer multi
    fi
}
