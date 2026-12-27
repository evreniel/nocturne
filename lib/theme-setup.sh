#!/usr/bin/env bash
# Theme generation and Noctalia synchronization hooks for setup.

if [[ -n ${NOCTURNE_THEME_SETUP_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_THEME_SETUP_LOADED=1

theme_prepare_for_setup() {
    section "Theme"
    local profile=$THEME_DEFAULT_PROFILE
    local mode=$THEME_DEFAULT_MODE
    local resolved=dark
    info "Resetting theme to default $profile ($mode)."
    if ! theme_write_state_files "$profile" "$mode" "$resolved"; then
        err "Could not write theme files under $THEME_STATE_DIR."
        return 1
    fi
    if ! gtk_theme_install; then
        err "Could not install GTK and Thunar theme files."
        return 1
    fi
    ((DRY_RUN)) && return 0
    ok "Theme files ready: $profile ($mode, resolved $resolved)."
    return 0
}

theme_sync_noctalia_after_setup() {
    ((DRY_RUN)) && return 0
    local rc=0
    theme_read_state || rc=$?
    ((rc == 0)) || return 0

    local profile=$THEME_STATE_PROFILE mode=$THEME_STATE_MODE resolved=$THEME_STATE_RESOLVED
    if ! theme_noctalia_reachable; then
        if [[ $profile != "$THEME_DEFAULT_PROFILE" || $mode != "$THEME_DEFAULT_MODE" ]]; then
            warn "Noctalia is not running; saved theme $profile ($mode) could not be applied to it. Rerun ./install.sh theme set $profile $mode inside the session."
        fi
        return 0
    fi

    if ! theme_noctalia_apply "$profile" "$mode"; then
        warn "Noctalia runtime theme could not be updated. Check that the palette files are installed, then rerun ./install.sh theme set $profile $mode."
        return 0
    fi

    if [[ $mode == auto && -n $THEME_NOCTALIA_RESOLVED && $THEME_NOCTALIA_RESOLVED != "$resolved" ]]; then
        if theme_write_state_files "$profile" "$mode" "$THEME_NOCTALIA_RESOLVED"; then
            if gtk_theme_install; then
                ok "Auto mode resolved to $THEME_NOCTALIA_RESOLVED; generated colors refreshed."
            else
                warn "Could not refresh GTK and Thunar theme files for resolved auto mode $THEME_NOCTALIA_RESOLVED."
            fi
        else
            warn "Could not refresh generated colors for resolved auto mode $THEME_NOCTALIA_RESOLVED."
        fi
    fi
    ok "Noctalia theme applied: $(theme_palette_name "$profile"), mode $mode."
    return 0
}
