#!/usr/bin/env bash
# Build the LD_PRELOAD shim and install the per-user Spotify launcher override.

if [[ -n ${NOCTURNE_SPOTIFY_NOFRAME_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_SPOTIFY_NOFRAME_LOADED=1

SPOTIFY_NOFRAME_SOURCE="$NOCTURNE_ROOT/data/integration/cef-noframe.c"
SPOTIFY_NOFRAME_LIB="$HOME/.local/lib/nocturne/cef-noframe.so"
SPOTIFY_DESKTOP_SOURCE="$NOCTURNE_ROOT/data/integration/spotify.desktop"
SPOTIFY_DESKTOP_TARGET="$HOME/.local/share/applications/spotify.desktop"
SPOTIFY_DESKTOP_BACKUP_DIR="$STATE_DIR/spotify-backups"
SPOTIFY_DESKTOP_BACKUP="$SPOTIFY_DESKTOP_BACKUP_DIR/spotify.desktop"

spotify_desktop_owned() {
    [[ -f $1 && ! -L $1 ]] && grep -qxF 'X-Nocturne-Spotify-Noframe=true' "$1" 2>/dev/null
}

spotify_noframe_build() {
    local compiler libdir tmp
    if [[ ! -f $SPOTIFY_NOFRAME_SOURCE ]]; then
        err "Missing Spotify no-titlebar shim source: $SPOTIFY_NOFRAME_SOURCE"
        return 1
    fi
    compiler=$(command -v gcc || command -v cc || command -v clang || true)
    if [[ -z $compiler ]]; then
        err "C compiler (gcc or cc) is required to build the Spotify no-titlebar shim."
        return 1
    fi
    libdir=${SPOTIFY_NOFRAME_LIB%/*}
    if ! (umask 077 && mkdir -p -- "$libdir"); then
        err "Could not create Spotify shim directory: $libdir"
        return 1
    fi
    tmp=$(mktemp -- "$libdir/.cef-noframe.XXXXXX") || {
        err "Could not create Spotify shim staging file."
        return 1
    }
    if ! "$compiler" -shared -fPIC -O2 -Wall -Wextra -o "$tmp" \
        "$SPOTIFY_NOFRAME_SOURCE" -ldl; then
        rm -f -- "$tmp"
        err "Could not build Spotify no-titlebar shim."
        return 1
    fi
    if ! chmod 644 -- "$tmp" || ! mv -fT -- "$tmp" "$SPOTIFY_NOFRAME_LIB"; then
        rm -f -- "$tmp"
        err "Could not install Spotify no-titlebar shim: $SPOTIFY_NOFRAME_LIB"
        return 1
    fi
    return 0
}

spotify_desktop_install() {
    local dir tmp
    if [[ ! -f $SPOTIFY_DESKTOP_SOURCE ]]; then
        err "Missing Spotify desktop entry source: $SPOTIFY_DESKTOP_SOURCE"
        return 1
    fi
    if [[ -d $SPOTIFY_DESKTOP_TARGET && ! -L $SPOTIFY_DESKTOP_TARGET ]]; then
        err "Spotify desktop entry path is a directory: $SPOTIFY_DESKTOP_TARGET"
        return 1
    fi
    if [[ -e $SPOTIFY_DESKTOP_TARGET || -L $SPOTIFY_DESKTOP_TARGET ]] &&
        ! spotify_desktop_owned "$SPOTIFY_DESKTOP_TARGET" &&
        [[ ! -e $SPOTIFY_DESKTOP_BACKUP && ! -L $SPOTIFY_DESKTOP_BACKUP ]]; then
        tmp="$SPOTIFY_DESKTOP_BACKUP.nocturne-new"
        if ! (umask 077 && mkdir -p -- "$SPOTIFY_DESKTOP_BACKUP_DIR") ||
            ! rm -f -- "$tmp" ||
            ! cp -a -- "$SPOTIFY_DESKTOP_TARGET" "$tmp" ||
            ! mv -fT -- "$tmp" "$SPOTIFY_DESKTOP_BACKUP"; then
            rm -f -- "$tmp"
            err "Could not back up existing Spotify desktop entry: $SPOTIFY_DESKTOP_TARGET"
            return 1
        fi
    fi
    dir=${SPOTIFY_DESKTOP_TARGET%/*}
    if ! mkdir -p -- "$dir"; then
        err "Could not create Spotify desktop entry directory: $dir"
        return 1
    fi
    tmp=$(mktemp -- "$dir/.nocturne-spotify.XXXXXX") || {
        err "Could not create Spotify desktop entry staging file."
        return 1
    }
    if ! cp -- "$SPOTIFY_DESKTOP_SOURCE" "$tmp" ||
        ! chmod 644 -- "$tmp" ||
        ! mv -fT -- "$tmp" "$SPOTIFY_DESKTOP_TARGET"; then
        rm -f -- "$tmp"
        err "Could not install Spotify desktop entry: $SPOTIFY_DESKTOP_TARGET"
        return 1
    fi
    return 0
}

spotify_noframe_setup() {
    spotify_noframe_build || return 1
    spotify_desktop_install || return 1
}

spotify_noframe_remove() {
    local dir restore=0
    if ((DRY_RUN)); then
        if spotify_desktop_owned "$SPOTIFY_DESKTOP_TARGET"; then
            info "[dry-run] remove $SPOTIFY_DESKTOP_TARGET"
        fi
        if [[ -e $SPOTIFY_DESKTOP_BACKUP || -L $SPOTIFY_DESKTOP_BACKUP ]]; then
            info "[dry-run] restore backed-up Spotify desktop entry"
        fi
        if [[ -e $SPOTIFY_NOFRAME_LIB || -L $SPOTIFY_NOFRAME_LIB ]]; then
            info "[dry-run] remove $SPOTIFY_NOFRAME_LIB"
        fi
        return 0
    fi
    if spotify_desktop_owned "$SPOTIFY_DESKTOP_TARGET"; then
        rm -f -- "$SPOTIFY_DESKTOP_TARGET" || return 1
        restore=1
    elif [[ ! -e $SPOTIFY_DESKTOP_TARGET && ! -L $SPOTIFY_DESKTOP_TARGET ]]; then
        restore=1
    fi
    if ((restore)) && [[ -e $SPOTIFY_DESKTOP_BACKUP || -L $SPOTIFY_DESKTOP_BACKUP ]]; then
        dir=${SPOTIFY_DESKTOP_TARGET%/*}
        if ! mkdir -p -- "$dir" ||
            ! cp -a -- "$SPOTIFY_DESKTOP_BACKUP" "$SPOTIFY_DESKTOP_TARGET"; then
            err "Could not restore Spotify desktop entry: $SPOTIFY_DESKTOP_TARGET"
            return 1
        fi
        rm -f -- "$SPOTIFY_DESKTOP_BACKUP"
        rmdir -- "$SPOTIFY_DESKTOP_BACKUP_DIR" 2>/dev/null || true
    fi
    if [[ -e $SPOTIFY_NOFRAME_LIB || -L $SPOTIFY_NOFRAME_LIB ]]; then
        rm -f -- "$SPOTIFY_NOFRAME_LIB" || return 1
        rmdir -- "${SPOTIFY_NOFRAME_LIB%/*}" 2>/dev/null || true
    fi
    return 0
}
