#!/usr/bin/env bash
# Noctalia runtime synchronization and theme application for Nocturne.

if [[ -n ${NOCTURNE_THEME_RUNTIME_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_THEME_RUNTIME_LOADED=1

theme_noctalia_msg() {
    local output
    if ! output=$(noctalia msg "$@" 2>&1); then
        return 1
    fi
    case "$output" in
        error:*|*$'\n'error:*) return 1 ;;
    esac
    printf '%s\n' "$output"
}

theme_noctalia_reachable() {
    command -v noctalia >/dev/null 2>&1 || return 1
    noctalia msg color-scheme-get >/dev/null 2>&1
}

theme_noctalia_apply() {
    local profile=$1 mode=$2 palette output
    palette=$(theme_palette_name "$profile") || return 1
    THEME_NOCTALIA_RESOLVED=""

    theme_noctalia_msg color-scheme-set custom "$palette" >/dev/null || return 1
    theme_noctalia_msg theme-mode-set "$mode" >/dev/null || return 1
    if [[ $mode == auto ]]; then
        output=$(theme_noctalia_msg theme-mode-get) || return 1
        output=${output//$'\n'/}
        if [[ $output == dark || $output == light ]]; then
            THEME_NOCTALIA_RESOLVED=$output
        fi
    fi
    return 0
}

theme_apply() {
    local profile=$1 mode=$2
    local resolved noctalia_reachable=0 noctalia_synced=0

    if [[ $mode == auto ]]; then
        if ((DRY_RUN)); then
            if ((THEME_STATE_PRESENT)) && [[ $THEME_STATE_MODE == auto && $THEME_STATE_PROFILE == "$profile" ]]; then
                resolved=$THEME_STATE_RESOLVED
            else
                resolved=$(theme_time_fallback)
            fi
        elif theme_noctalia_reachable; then
            noctalia_reachable=1
            if theme_noctalia_apply "$profile" auto && [[ -n $THEME_NOCTALIA_RESOLVED ]]; then
                resolved=$THEME_NOCTALIA_RESOLVED
                noctalia_synced=1
            else
                resolved=$(theme_time_fallback)
                warn "Noctalia did not resolve auto mode; using the local fallback ($resolved) for generated theme files."
            fi
        else
            resolved=$(theme_time_fallback)
            warn "Noctalia is not running; auto uses the local fallback ($resolved) for generated theme files."
        fi
    else
        resolved=$mode
    fi

    if ! theme_write_state_files "$profile" "$mode" "$resolved"; then
        err "Could not write theme files under $THEME_STATE_DIR."
        return 1
    fi
    if ! gtk_theme_install; then
        err "Could not install GTK and Thunar theme files."
        return 1
    fi

    if ((DRY_RUN)); then
        info "[dry-run] apply palette $(theme_palette_name "$profile") and mode $mode to Noctalia if running"
        info "[dry-run] theme would be set to $profile ($mode, resolved $resolved)"
        return 0
    fi

    if [[ $mode != auto ]]; then
        if theme_noctalia_reachable; then
            noctalia_reachable=1
            if theme_noctalia_apply "$profile" "$mode"; then
                noctalia_synced=1
            else
                warn "Could not update the Noctalia runtime palette. Check that the palette files are installed and rerun."
            fi
        fi
    fi

    ok "Theme set to $profile ($mode, resolved $resolved)."
    if ((noctalia_synced)); then
        ok "Noctalia palette updated: $(theme_palette_name "$profile"), mode $mode."
    elif ((noctalia_reachable)); then
        warn "Noctalia runtime was not updated; generated theme files are ready."
    else
        warn "Noctalia is not running; only generated theme files were updated. Rerun this command inside the session to update Noctalia."
    fi
    if [[ $mode == auto ]]; then
        info "Auto mode: Noctalia follows its day/night schedule. Generated theme files use the resolved $resolved palette; rerun ./install.sh theme mode auto after a schedule change to refresh them."
    fi
    return 0
}
