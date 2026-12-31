#!/usr/bin/env bash
# Spicetify extension installation, config merge, and apply.

if [[ -n ${NOCTURNE_SPICETIFY_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_SPICETIFY_LOADED=1

SPICETIFY_DIR="${SPICETIFY_CONFIG:-$HOME/.config/spicetify}"
SPICETIFY_EXTENSIONS_DIR="$SPICETIFY_DIR/Extensions"
SPICETIFY_BACKUP_DIR="$STATE_DIR/spicetify-backups/Extensions"
SPICETIFY_EXTENSIONS=(adblock.js spicy-lyrics.mjs)
SPICETIFY_EXTENSION_URLS=(
    "https://raw.githubusercontent.com/rxri/spicetify-extensions/main/adblock/adblock.js"
    "https://raw.githubusercontent.com/Spikerko/spicy-lyrics/main/builds/spicy-lyrics.mjs"
)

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
    local ext url dest backup staging prefs configured i
    if ((DRY_RUN)); then
        local cmd="spicetify -n config"
        for ext in "${SPICETIFY_EXTENSIONS[@]}"; do
            info "[dry-run] download and install Spicetify extension $ext to $SPICETIFY_EXTENSIONS_DIR/$ext"
            cmd+=" extensions $ext"
        done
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
            warn "spicetify is not installed; skipping Spicetify extension setup."
            return 0
        fi
        err "spicetify command is not available after package installation."
        return 1
    fi
    if ! command -v curl >/dev/null 2>&1; then
        err "curl is required to download Spicetify extensions."
        return 1
    fi
    if ! (umask 077 && mkdir -p -- "$SPICETIFY_EXTENSIONS_DIR"); then
        err "Could not create Spicetify extension directory: $SPICETIFY_EXTENSIONS_DIR"
        return 1
    fi
    staging=$(mktemp -d -- "$SPICETIFY_EXTENSIONS_DIR/.nocturne.XXXXXX") || {
        err "Could not create Spicetify staging directory."
        return 1
    }
    for i in "${!SPICETIFY_EXTENSIONS[@]}"; do
        ext=${SPICETIFY_EXTENSIONS[$i]}
        url=${SPICETIFY_EXTENSION_URLS[$i]}
        if ! curl --fail --silent --show-error --location --proto '=https' \
            --tlsv1.2 --output "$staging/$ext" "$url" || [[ ! -s $staging/$ext ]]; then
            rm -rf -- "$staging"
            err "Could not download Spicetify extension $ext from $url."
            return 1
        fi
    done
    for ext in "${SPICETIFY_EXTENSIONS[@]}"; do
        dest="$SPICETIFY_EXTENSIONS_DIR/$ext"
        if [[ -d $dest && ! -L $dest ]]; then
            rm -rf -- "$staging"
            err "Spicetify extension path is a directory: $dest"
            return 1
        fi
        backup="$SPICETIFY_BACKUP_DIR/$ext"
        if [[ -e $dest || -L $dest ]] && [[ ! -e $backup && ! -L $backup ]]; then
            if ! mkdir -p -- "$SPICETIFY_BACKUP_DIR" || ! cp -a -- "$dest" "$backup"; then
                rm -rf -- "$staging"
                err "Could not back up Spicetify extension: $dest"
                return 1
            fi
        fi
    done
    for ext in "${SPICETIFY_EXTENSIONS[@]}"; do
        dest="$SPICETIFY_EXTENSIONS_DIR/$ext"
        if ! chmod 644 -- "$staging/$ext" || ! mv -fT -- "$staging/$ext" "$dest"; then
            rm -rf -- "$staging"
            err "Could not install Spicetify extension: $dest"
            return 1
        fi
    done
    rm -rf -- "$staging"
    local -a config_args=(config)
    for ext in "${SPICETIFY_EXTENSIONS[@]}"; do config_args+=(extensions "$ext"); done
    if ! spicetify -n "${config_args[@]}" >/dev/null; then
        err "Could not enable Spicetify extensions."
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
    prefs=$(spicetify_prefs_path)
    if [[ -z $prefs || ! -f $prefs ]]; then
        warn "Spotify has not been launched yet; extensions are configured but not applied. Launch Spotify, quit it, then rerun setup."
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
    return 0
}
