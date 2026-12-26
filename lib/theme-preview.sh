#!/usr/bin/env bash
# Theme status, listing, and preview output for Nocturne.

if [[ -n ${NOCTURNE_THEME_PREVIEW_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_THEME_PREVIEW_LOADED=1

theme_print_swatch() {
    local key=$1 label=${1//_/ } value=${THEME_TOKENS[$1]}
    if [[ -n ${NO_COLOR:-} ]]; then
        printf '  %-22s %s\n' "$label" "$value"
        return 0
    fi
    local hex=${value#\#} r g b
    r=$((16#${hex:0:2}))
    g=$((16#${hex:2:2}))
    b=$((16#${hex:4:2}))
    printf '  %-22s %s  \033[48;2;%d;%d;%dm      \033[0m\n' "$label" "$value" "$r" "$g" "$b"
}

theme_preview_section() {
    local title=$1
    shift
    info "$title"
    local key
    for key in "$@"; do
        theme_print_swatch "$key"
    done
}

theme_show() {
    section "Theme"
    local rc=0
    theme_read_state || rc=$?
    local profile=$THEME_STATE_PROFILE mode=$THEME_STATE_MODE resolved=$THEME_STATE_RESOLVED
    local palette
    palette=$(theme_palette_name "$profile") || palette="unknown"

    if ((rc == 1)); then
        info "No saved theme state. Defaults: $profile ($mode)."
    elif ((rc == 2)); then
        warn "Theme state is invalid: $THEME_STATE_FILE. Defaults would be used."
    fi
    info "Profile: $profile ($(theme_profile_label "$profile"))"
    if [[ $mode == auto ]]; then
        info "Mode: auto (resolved $resolved)"
    else
        info "Mode: $mode"
    fi
    info "Noctalia palette: $palette"
    if [[ -f $THEME_STATE_FILE ]]; then
        info "State: $THEME_STATE_FILE"
    else
        info "State: not generated ($THEME_STATE_FILE)"
    fi
    local entry label file
    for entry in \
        "Niri colors=$THEME_NIRI_FILE" \
        "Alacritty colors=$THEME_ALACRITTY_FILE" \
        "Kitty colors=$THEME_KITTY_FILE" \
        "Ghostty colors=$THEME_GHOSTTY_FILE" \
        "Foot colors=$THEME_FOOT_FILE" \
        "WezTerm colors=$THEME_WEZTERM_FILE" \
        "Neovim colors=$THEME_NVIM_FILE" \
        "Vim colors=$THEME_VIM_FILE"; do
        label=${entry%%=*}
        file=${entry#*=}
        if [[ -f $file ]]; then
            info "$label: $file"
        else
            info "$label: not generated ($file)"
        fi
    done

    if command -v noctalia >/dev/null 2>&1; then
        local scheme
        if scheme=$(noctalia msg color-scheme-get 2>/dev/null); then
            info "Noctalia runtime: ${scheme:-reachable}"
        else
            info "Noctalia runtime: not reachable"
        fi
    else
        info "Noctalia runtime: noctalia command not found"
    fi
}

theme_list() {
    section "Theme Profiles"
    info "nocturne-crimson     Ink, ivory, cool grey, crimson, and shark teal (default)"
    info "nocturne-monochrome  Neutral greys with no chromatic accent"
    info "Modes: dark, light, auto"
}

theme_preview() {
    local profile=${1:-} mode=${2:-}
    if [[ -n $profile ]] && ! theme_is_profile "$profile"; then
        die "Unknown theme profile: $profile. Available: ${THEME_PROFILES[*]}"
    fi
    if [[ -n $mode ]] && ! theme_is_mode "$mode"; then
        die "Unknown theme mode: $mode. Use dark, light, or auto."
    fi

    local rc=0
    theme_read_state || rc=$?
    [[ -n $profile ]] || profile=$THEME_STATE_PROFILE
    if [[ -z $mode ]]; then
        mode=$THEME_STATE_MODE
    fi

    local resolved
    if [[ $mode == auto ]]; then
        if ((rc == 0)) && [[ $THEME_STATE_MODE == auto ]]; then
            resolved=$THEME_STATE_RESOLVED
        else
            resolved=$(theme_time_fallback)
        fi
    else
        resolved=$mode
    fi

    theme_load_tokens "$NOCTURNE_ROOT/data/themes/$profile/$resolved.theme" || return 1
    section "Theme Preview"
    info "$(theme_profile_label "$profile") ($profile, resolved $resolved)"
    theme_preview_section "Interface" \
        primary on_primary secondary on_secondary tertiary on_tertiary \
        error on_error surface on_surface surface_container on_surface_variant \
        outline_variant hover on_hover shadow
    theme_preview_section "Terminal" \
        term_background term_foreground term_cursor term_cursor_text \
        term_selection_bg term_selection_fg \
        ansi_black ansi_red ansi_green ansi_yellow ansi_blue ansi_magenta \
        ansi_cyan ansi_white \
        bright_black bright_red bright_green bright_yellow bright_blue \
        bright_magenta bright_cyan bright_white
    return 0
}
