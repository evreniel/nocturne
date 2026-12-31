#!/usr/bin/env bash
# Download, back up, and install mandatory Spicetify extension files.

if [[ -n ${NOCTURNE_SPICETIFY_EXTENSIONS_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_SPICETIFY_EXTENSIONS_LOADED=1

SPICETIFY_EXTENSIONS_DIR="$SPICETIFY_DIR/Extensions"
SPICETIFY_BACKUP_DIR="$STATE_DIR/spicetify-backups/Extensions"
SPICETIFY_EXTENSIONS=(adblock.js spicy-lyrics.mjs)
SPICETIFY_EXTENSION_URLS=(
    "https://raw.githubusercontent.com/rxri/spicetify-extensions/main/adblock/adblock.js"
    "https://raw.githubusercontent.com/Spikerko/spicy-lyrics/main/builds/spicy-lyrics.mjs"
)

spicetify_install_extensions() {
    local ext url dest backup staging i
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
    return 0
}
