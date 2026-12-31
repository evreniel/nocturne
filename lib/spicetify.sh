#!/usr/bin/env bash
# Spicetify extension, theme, and Spotify no-titlebar setup orchestration.

if [[ -n ${NOCTURNE_SPICETIFY_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_SPICETIFY_LOADED=1

SPICETIFY_DIR="${SPICETIFY_CONFIG:-$HOME/.config/spicetify}"

spicetify_backup_ready() {
    local dir=${SPICETIFY_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/spicetify/Backup}
    [[ -d $dir ]] || return 1
    find "$dir" -mindepth 1 -print -quit 2>/dev/null | grep -q .
}

spicetify_prefs_path() {
    local line value=""
    if [[ -f $SPICETIFY_DIR/config-xpui.ini ]]; then
        while IFS= read -r line; do
            [[ $line =~ ^[[:space:]]*prefs_path[[:space:]]*=[[:space:]]*(.*)$ ]] || continue
            value=${BASH_REMATCH[1]}
            value=${value%"${value##*[![:space:]]}"}
            break
        done <"$SPICETIFY_DIR/config-xpui.ini"
    fi
    if [[ -z $value ]]; then
        printf '%s\n' "${XDG_CONFIG_HOME:-$HOME/.config}/spotify/prefs"
    else
        printf '%s\n' "${value//\$HOME/$HOME}"
    fi
}

setup_spicetify() {
    section "Spicetify"
    local ext configured actual prefs
    local -a config_args
    if ((DRY_RUN)); then
        local cmd="spicetify -n config"
        for ext in "${SPICETIFY_EXTENSIONS[@]}"; do
            info "[dry-run] download and install Spicetify extension $ext to $SPICETIFY_EXTENSIONS_DIR/$ext"
            cmd+=" extensions $ext"
        done
        info "[dry-run] install Spicetify theme $SPICETIFY_THEME_NAME to $SPICETIFY_THEME_DIR"
        info "[dry-run] compile Spotify no-titlebar shim to $SPOTIFY_NOFRAME_LIB"
        info "[dry-run] install Spotify launcher override at $SPOTIFY_DESKTOP_TARGET"
        cmd+=" current_theme $SPICETIFY_THEME_NAME color_scheme $SPICETIFY_THEME_SCHEME inject_css 1 inject_theme_js 0 replace_colors 1"
        info "[dry-run] $cmd"
        if spicetify_backup_ready; then
            info "[dry-run] spicetify -n apply"
        else
            info "[dry-run] spicetify -n backup apply"
        fi
        return 0
    fi
    if ! command -v spicetify >/dev/null 2>&1; then
        if ((SKIP_PACKAGES)) || ! is_arch; then
            warn "spicetify is not installed; skipping Spicetify setup."
            return 0
        fi
        err "spicetify command is not available after package installation."
        return 1
    fi
    if ! command -v curl >/dev/null 2>&1; then
        err "curl is required to download Spicetify extensions."
        return 1
    fi
    spicetify_install_extensions || return 1
    spicetify_install_theme || return 1
    spotify_noframe_setup || return 1
    config_args=(config)
    for ext in "${SPICETIFY_EXTENSIONS[@]}"; do config_args+=(extensions "$ext"); done
    config_args+=(
        current_theme "$SPICETIFY_THEME_NAME"
        color_scheme "$SPICETIFY_THEME_SCHEME"
        inject_css 1
        inject_theme_js 0
        replace_colors 1
    )
    if ! spicetify -n "${config_args[@]}" >/dev/null; then
        err "Could not configure Spicetify."
        return 1
    fi
    if ! configured=$(spicetify config extensions 2>/dev/null); then
        err "Could not read Spicetify extension configuration."
        return 1
    fi
    for ext in "${SPICETIFY_EXTENSIONS[@]}"; do
        if ! grep -qxF -- "$ext" <<<"$configured"; then
            err "Spicetify configuration is missing extension: $ext"
            return 1
        fi
    done
    if ! actual=$(spicetify config current_theme 2>/dev/null) ||
        [[ $actual != "$SPICETIFY_THEME_NAME" ]]; then
        err "Spicetify current_theme is not set to $SPICETIFY_THEME_NAME."
        return 1
    fi
    if ! actual=$(spicetify config color_scheme 2>/dev/null) ||
        [[ $actual != "$SPICETIFY_THEME_SCHEME" ]]; then
        err "Spicetify color_scheme is not set to $SPICETIFY_THEME_SCHEME."
        return 1
    fi
    prefs=$(spicetify_prefs_path)
    if [[ -z $prefs || ! -f $prefs ]]; then
        warn "Spotify has not been launched yet; Spicetify extensions and theme are configured but not applied. Launch Spotify, quit it, then rerun setup."
        return 0
    fi
    if spicetify_backup_ready; then
        if ! spicetify -n apply; then
            err "Spicetify apply failed."
            return 1
        fi
    elif ! spicetify -n backup apply; then
        err "Spicetify backup and apply failed."
        return 1
    fi
    ok "Spicetify extensions ready: ${SPICETIFY_EXTENSIONS[*]}"
    ok "Spicetify theme ready: $SPICETIFY_THEME_NAME"
    ok "Spotify no-titlebar shim ready: $SPOTIFY_NOFRAME_LIB"
    ok "Spotify launcher override ready: $SPOTIFY_DESKTOP_TARGET"
    return 0
}
