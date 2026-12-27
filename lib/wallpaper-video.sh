#!/usr/bin/env bash
# Animated wallpaper installation and Noctalia mpvpaper default assignment.

if [[ -n ${NOCTURNE_WALLPAPER_VIDEO_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_WALLPAPER_VIDEO_LOADED=1

# shellcheck disable=SC2034 # Shared globals are consumed by other modules.
WALLPAPER_VIDEO_ASSET="$NOCTURNE_ROOT/data/wallpapers/Ellen.mp4"
WALLPAPER_VIDEO_PATH="$HOME/Pictures/Wallpapers/Ellen.mp4"
WALLPAPER_MPVPAPER_STATE="${NOCTALIA_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}}/noctalia/mpvpaper"

wallpaper_video_install() {
    local asset=$WALLPAPER_VIDEO_ASSET dest=$WALLPAPER_VIDEO_PATH dir tmp
    if [[ ! -f $asset || -L $asset ]]; then
        err "Animated wallpaper asset not found: $asset"
        return 1
    fi
    dir=${dest%/*}
    if ((DRY_RUN)); then
        info "[dry-run] install animated wallpaper to $dest"
        return 0
    fi
    if [[ -d $dest && ! -L $dest ]]; then
        err "Animated wallpaper destination is a directory: $dest"
        return 1
    fi
    if ! mkdir -p -- "$dir"; then
        err "Could not create animated wallpaper directory: $dir"
        return 1
    fi
    if ! tmp=$(mktemp "$dir/.Ellen.mp4.XXXXXX"); then
        err "Could not create a temporary animated wallpaper file under $dir."
        return 1
    fi
    if ! cp -- "$asset" "$tmp" || ! chmod 644 "$tmp"; then
        rm -f -- "$tmp"
        err "Could not copy the animated wallpaper to $dest."
        return 1
    fi
    if ! mv -f -T -- "$tmp" "$dest"; then
        rm -f -- "$tmp"
        err "Could not replace the animated wallpaper at $dest."
        return 1
    fi
    ok "Animated wallpaper installed: $dest"
    return 0
}

wallpaper_mpvpaper_assign() {
    local dir=$WALLPAPER_MPVPAPER_STATE file="$WALLPAPER_MPVPAPER_STATE/assignments.json" path tmp
    path=${WALLPAPER_VIDEO_PATH//\\/\\\\}
    path=${path//\"/\\\"}
    if ((DRY_RUN)); then
        info "[dry-run] write mpvpaper default assignment for $WALLPAPER_VIDEO_PATH"
        return 0
    fi
    if [[ -L $dir || ( -e $dir && ! -d $dir ) ]]; then
        err "mpvpaper state path is not a real directory: $dir"
        return 1
    fi
    if ! mkdir -p -- "$dir"; then
        err "Could not create mpvpaper state directory: $dir"
        return 1
    fi
    if ! tmp=$(mktemp "$dir/.assignments.json.XXXXXX"); then
        err "Could not create a temporary mpvpaper assignment file."
        return 1
    fi
    if ! printf '{\n  "assignments": {\n    "*": "%s"\n  },\n  "lastAssignments": {\n    "*": "%s"\n  },\n  "launchedAsSystemd": {}\n}\n' \
        "$path" "$path" >"$tmp" ||
        ! chmod 644 "$tmp" ||
        ! mv -fT -- "$tmp" "$file"; then
        rm -f -- "$tmp"
        err "Could not write mpvpaper assignment file: $file"
        return 1
    fi
    ok "mpvpaper animated wallpaper assigned: $WALLPAPER_VIDEO_PATH"
    return 0
}
