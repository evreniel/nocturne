#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared UI state is consumed by other modules.
# Key handling for the interactive picker.

if [[ -n ${NOCTURNE_TUI_PICKER_KEYS_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_TUI_PICKER_KEYS_LOADED=1

tui_pick_handle_key() {
    local count=${#TUI_PICK_VISIBLE[@]} idx page=${TUI_LIST_HEIGHT:-1} all
    TUI_PICK_ACTION=""
    TUI_PICK_NOTE=""
    case "$TUI_KEY" in
        UP) ((count)) && tui_pick_clamp $((TUI_PICK_CURSOR - 1)) ;;
        DOWN) ((count)) && tui_pick_clamp $((TUI_PICK_CURSOR + 1)) ;;
        PGUP) ((count)) && tui_pick_clamp $((TUI_PICK_CURSOR - page)) ;;
        PGDN) ((count)) && tui_pick_clamp $((TUI_PICK_CURSOR + page)) ;;
        HOME) ((count)) && tui_pick_clamp 0 ;;
        END) ((count)) && tui_pick_clamp $((count - 1)) ;;
        SPACE)
            if ((!TUI_PICK_SINGLE && count > 0)); then
                idx=${TUI_PICK_VISIBLE[$TUI_PICK_CURSOR]}
                if [[ -n ${TUI_PICK_LOCK[$idx]} ]]; then
                    TUI_PICK_NOTE="Unavailable: ${TUI_PICK_LOCK[$idx]}"
                elif ((TUI_PICK_ON[idx])); then
                    TUI_PICK_ON[idx]=0
                else
                    TUI_PICK_ON[idx]=1
                fi
            fi
            ;;
        ALL)
            if ((!TUI_PICK_SINGLE && count > 0)); then
                all=1
                for idx in "${TUI_PICK_VISIBLE[@]}"; do
                    [[ -n ${TUI_PICK_LOCK[$idx]} ]] && continue
                    ((TUI_PICK_ON[idx])) || { all=0; break; }
                done
                for idx in "${TUI_PICK_VISIBLE[@]}"; do
                    [[ -n ${TUI_PICK_LOCK[$idx]} ]] && continue
                    TUI_PICK_ON[idx]=$((1 - all))
                done
            fi
            ;;
        ENTER)
            if ((TUI_PICK_SINGLE)); then
                if ((count > 0)); then
                    TUI_PICK_CHOICE=${TUI_PICK_VISIBLE[$TUI_PICK_CURSOR]}
                    TUI_PICK_ACTION=submit
                else
                    TUI_PICK_NOTE="Nothing to select."
                fi
            else
                TUI_PICK_ACTION=submit
            fi
            ;;
        BACKSPACE)
            if ((TUI_PICK_FILTERABLE)) && [[ -n $TUI_PICK_FILTER ]]; then
                TUI_PICK_FILTER=${TUI_PICK_FILTER%?}
                tui_pick_sync_visible 1
            fi
            ;;
        CLEAR)
            if ((TUI_PICK_FILTERABLE)) && [[ -n $TUI_PICK_FILTER ]]; then
                TUI_PICK_FILTER=""
                tui_pick_sync_visible 1
            fi
            ;;
        CHAR)
            if ((TUI_PICK_FILTERABLE)); then
                TUI_PICK_FILTER+=$TUI_CHAR
                tui_pick_sync_visible 1
            fi
            ;;
        ABORT|EOF|ESC)
            TUI_PICK_ACTION=abort
            ;;
    esac
    return 0
}
