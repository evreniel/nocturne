#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared UI state is consumed by other modules.
# Selection state and run loop for the interactive picker.

if [[ -n ${NOCTURNE_TUI_PICKER_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_TUI_PICKER_LOADED=1

TUI_PICK_TITLE=""
TUI_PICK_SUBTITLE=""
TUI_PICK_TAG=""
TUI_PICK_ITEMS=()
TUI_PICK_META=()
TUI_PICK_DESC=()
TUI_PICK_ON=()
TUI_PICK_LOCK=()
TUI_PICK_VISIBLE=()
TUI_PICK_CURSOR=0
TUI_PICK_SCROLL=0
TUI_PICK_SINGLE=0
TUI_PICK_FILTERABLE=0
TUI_PICK_FILTER=""
TUI_PICK_NOTE=""
TUI_PICK_EMPTY="No items."
TUI_PICK_ACTION=""
TUI_PICK_CHOICE=-1

tui_pick_init() {
    TUI_PICK_TITLE=$1
    TUI_PICK_SUBTITLE=${2:-}
    TUI_PICK_TAG=${3:-}
    TUI_PICK_SINGLE=0
    TUI_PICK_FILTERABLE=0
    case "${4:-multi}" in
        single) TUI_PICK_SINGLE=1 ;;
        filter) TUI_PICK_FILTERABLE=1 ;;
    esac
    TUI_PICK_ITEMS=()
    TUI_PICK_META=()
    TUI_PICK_DESC=()
    TUI_PICK_ON=()
    TUI_PICK_LOCK=()
    TUI_PICK_VISIBLE=()
    TUI_PICK_CURSOR=0
    TUI_PICK_SCROLL=0
    TUI_PICK_FILTER=""
    TUI_PICK_NOTE=""
    TUI_PICK_EMPTY="No items."
    TUI_PICK_ACTION=""
    TUI_PICK_CHOICE=-1
}

tui_pick_add() {
    TUI_PICK_ITEMS+=("$1")
    TUI_PICK_META+=("${2:-}")
    TUI_PICK_DESC+=("${3:-}")
    TUI_PICK_ON+=("${4:-0}")
    TUI_PICK_LOCK+=("${5:-}")
}

tui_pick_sync_visible() {
    local reset_cursor=${1:-0} needle=${TUI_PICK_FILTER,,} i
    TUI_PICK_VISIBLE=()
    for ((i = 0; i < ${#TUI_PICK_ITEMS[@]}; i++)); do
        if [[ -z $needle || ${TUI_PICK_ITEMS[$i],,} == *"$needle"* ||
            ${TUI_PICK_DESC[$i],,} == *"$needle"* || ${TUI_PICK_META[$i],,} == *"$needle"* ]]; then
            TUI_PICK_VISIBLE+=("$i")
        fi
    done
    if ((reset_cursor)); then
        TUI_PICK_CURSOR=0
        TUI_PICK_SCROLL=0
    fi
}

tui_pick_selected_count() {
    local i count=0
    for ((i = 0; i < ${#TUI_PICK_ITEMS[@]}; i++)); do
        if [[ -z ${TUI_PICK_LOCK[$i]} ]] && ((TUI_PICK_ON[i])); then
            count=$((count + 1))
        fi
    done
    printf '%d' "$count"
}

tui_pick_clamp() {
    local pos=$1 count=${#TUI_PICK_VISIBLE[@]}
    if ((count == 0)); then
        TUI_PICK_CURSOR=0
        TUI_PICK_SCROLL=0
        return 0
    fi
    ((pos < 0)) && pos=0
    ((pos >= count)) && pos=$((count - 1))
    TUI_PICK_CURSOR=$pos
}

tui_pick_scroll_fix() {
    local count=${#TUI_PICK_VISIBLE[@]} height=${TUI_LIST_HEIGHT:-1}
    if ((count == 0)); then
        TUI_PICK_CURSOR=0
        TUI_PICK_SCROLL=0
        return 0
    fi
    ((TUI_PICK_CURSOR >= count)) && TUI_PICK_CURSOR=$((count - 1))
    if ((TUI_PICK_CURSOR < TUI_PICK_SCROLL)); then
        TUI_PICK_SCROLL=$TUI_PICK_CURSOR
    elif ((TUI_PICK_CURSOR >= TUI_PICK_SCROLL + height)); then
        TUI_PICK_SCROLL=$((TUI_PICK_CURSOR - height + 1))
    fi
    ((TUI_PICK_SCROLL < 0)) && TUI_PICK_SCROLL=0
    return 0
}

tui_pick_run() {
    local key_mode=nav
    ((TUI_PICK_FILTERABLE)) && key_mode=text
    tui_begin || return 1
    if ((TUI_PICK_FILTERABLE)); then
        tui_pick_sync_visible 1
    else
        tui_pick_sync_visible 0
    fi
    tui_size
    tui_clear
    while true; do
        tui_size
        tui_pick_scroll_fix
        tui_pick_draw
        tui_read_key "$key_mode"
        tui_pick_handle_key
        case "$TUI_PICK_ACTION" in
            submit) tui_end; return 0 ;;
            abort) tui_end; return 1 ;;
        esac
    done
}
