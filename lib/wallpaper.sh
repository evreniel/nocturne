#!/usr/bin/env bash
# Default wallpaper installation and Noctalia synchronization for setup.

if [[ -n ${NOCTURNE_WALLPAPER_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_WALLPAPER_LOADED=1

# shellcheck disable=SC2034 # Shared globals are consumed by other modules.
WALLPAPER_ASSET="$NOCTURNE_ROOT/data/wallpapers/Ellen.png"
WALLPAPER_PATH="$HOME/Pictures/Wallpapers/Ellen.png"

wallpaper_install() {
    section "Wallpaper"
    local asset=$WALLPAPER_ASSET dest=$WALLPAPER_PATH dir tmp
    if [[ ! -f $asset || -L $asset ]]; then
        err "Default wallpaper asset not found: $asset"
        return 1
    fi
    dir=${dest%/*}
    if ((DRY_RUN)); then
        info "[dry-run] install default wallpaper to $dest"
        return 0
    fi
    if [[ -d $dest && ! -L $dest ]]; then
        err "Wallpaper destination is a directory: $dest"
        return 1
    fi
    if ! mkdir -p -- "$dir"; then
        err "Could not create wallpaper directory: $dir"
        return 1
    fi
    if ! tmp=$(mktemp "$dir/.Ellen.png.XXXXXX"); then
        err "Could not create a temporary wallpaper file under $dir."
        return 1
    fi
    if ! cp -- "$asset" "$tmp" || ! chmod 644 "$tmp"; then
        rm -f -- "$tmp"
        err "Could not copy the default wallpaper to $dest."
        return 1
    fi
    if ! mv -f -T -- "$tmp" "$dest"; then
        rm -f -- "$tmp"
        err "Could not replace the wallpaper at $dest."
        return 1
    fi
    ok "Default wallpaper installed: $dest"
    return 0
}

wallpaper_sync_noctalia_after_setup() {
    local applied=0 has_noctalia=0
    if ((DRY_RUN)); then
        info "[dry-run] set Noctalia default wallpaper to $WALLPAPER_PATH"
        return 0
    fi
    if command -v noctalia >/dev/null 2>&1; then
        has_noctalia=1
        if noctalia msg wallpaper-set "$WALLPAPER_PATH" >/dev/null 2>&1; then
            applied=1
        fi
    fi
    if ((applied)); then
        ok "Noctalia wallpaper applied: $WALLPAPER_PATH."
    elif ((has_noctalia)); then
        info "Noctalia is not running or did not accept wallpaper-set; default wallpaper applies on the next start."
    else
        info "Noctalia command not found; default wallpaper applies when Noctalia is installed."
    fi
    return 0
}
