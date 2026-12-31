#!/usr/bin/env bash
# Install the mandatory Nocturne Spicetify theme and back up conflicts once.

if [[ -n ${NOCTURNE_SPICETIFY_THEME_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_SPICETIFY_THEME_LOADED=1

SPICETIFY_THEME_NAME=Nocturne
# shellcheck disable=SC2034 # Shared global is consumed by lib/spicetify.sh.
SPICETIFY_THEME_SCHEME=Nocturne
SPICETIFY_THEME_SOURCE="$NOCTURNE_ROOT/data/spicetify/nocturne"
SPICETIFY_THEMES_DIR="$SPICETIFY_DIR/Themes"
SPICETIFY_THEME_DIR="$SPICETIFY_THEMES_DIR/$SPICETIFY_THEME_NAME"
SPICETIFY_THEME_BACKUP_DIR="$STATE_DIR/spicetify-backups/Themes"
SPICETIFY_THEME_BACKUP="$SPICETIFY_THEME_BACKUP_DIR/$SPICETIFY_THEME_NAME"

spicetify_theme_owned() {
    [[ -d $1 && ! -L $1 && -f $1/.nocturne && ! -L $1/.nocturne ]]
}

spicetify_install_theme() {
    local file staging backup
    for file in color.ini user.css; do
        if [[ ! -f $SPICETIFY_THEME_SOURCE/$file ]]; then
            err "Missing Spicetify theme asset: $SPICETIFY_THEME_SOURCE/$file"
            return 1
        fi
    done
    if ! mkdir -p -- "$SPICETIFY_THEMES_DIR"; then
        err "Could not create Spicetify theme directory: $SPICETIFY_THEMES_DIR"
        return 1
    fi
    staging=$(mktemp -d -- "$SPICETIFY_THEMES_DIR/.nocturne.XXXXXX") || {
        err "Could not create Spicetify theme staging directory."
        return 1
    }
    if ! cp -- "$SPICETIFY_THEME_SOURCE/color.ini" "$SPICETIFY_THEME_SOURCE/user.css" "$staging/" ||
        ! printf '%s\n' "$SPICETIFY_THEME_NAME" >"$staging/.nocturne" ||
        ! chmod 644 -- "$staging/color.ini" "$staging/user.css" "$staging/.nocturne" ||
        ! chmod 755 -- "$staging"; then
        rm -rf -- "$staging"
        err "Could not stage Spicetify theme $SPICETIFY_THEME_NAME."
        return 1
    fi
    if [[ -e $SPICETIFY_THEME_DIR || -L $SPICETIFY_THEME_DIR ]]; then
        backup="$SPICETIFY_THEME_BACKUP"
        if ! spicetify_theme_owned "$SPICETIFY_THEME_DIR" &&
            [[ ! -e $backup && ! -L $backup ]]; then
            if ! mkdir -p -- "$SPICETIFY_THEME_BACKUP_DIR" ||
                ! cp -a -- "$SPICETIFY_THEME_DIR" "$backup"; then
                rm -rf -- "$staging"
                err "Could not back up Spicetify theme: $SPICETIFY_THEME_DIR"
                return 1
            fi
        fi
    fi
    if ! rm -rf -- "$SPICETIFY_THEME_DIR" || ! mv -- "$staging" "$SPICETIFY_THEME_DIR"; then
        rm -rf -- "$staging"
        err "Could not install Spicetify theme: $SPICETIFY_THEME_DIR"
        return 1
    fi
    return 0
}
