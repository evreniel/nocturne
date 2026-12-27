#!/usr/bin/env bash
# Shared SDDM paths, ownership, backup, and file installation helpers.

if [[ -n ${NOCTURNE_SDDM_SYSTEM_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_SDDM_SYSTEM_LOADED=1

SDDM_THEME_SOURCE="$NOCTURNE_ROOT/data/sddm/nocturne"
SDDM_THEME_DIR="${NOCTURNE_SDDM_THEME_DIR:-/usr/share/sddm/themes/nocturne}"
SDDM_CONFIG_DIR="${NOCTURNE_SDDM_CONFIG_DIR:-/etc/sddm.conf.d}"
SDDM_CONFIG_FILE="${NOCTURNE_SDDM_CONFIG_FILE:-$SDDM_CONFIG_DIR/99-nocturne.conf}"
SDDM_WALLPAPER_SOURCE="$NOCTURNE_ROOT/data/wallpapers/Ellen.png"
SDDM_BACKUP_ROOT="$STATE_DIR/sddm-backups"
SDDM_BACKUP_POINTER="$STATE_DIR/sddm-system.backup"
SDDM_BACKUP_CREATED=""
SDDM_SERVICE="sddm.service"
SDDM_THEME_FILES=(metadata.desktop Main.qml theme.conf)

sddm_theme_owned() {
    [[ -d $SDDM_THEME_DIR && ! -L $SDDM_THEME_DIR && -f $SDDM_THEME_DIR/.nocturne-theme && ! -L $SDDM_THEME_DIR/.nocturne-theme ]]
}

sddm_config_owned() {
    [[ -f $SDDM_CONFIG_FILE && ! -L $SDDM_CONFIG_FILE ]] &&
        grep -q '^# Managed by Nocturne\.$' "$SDDM_CONFIG_FILE" 2>/dev/null
}

sddm_discard_backup() {
    [[ -n $SDDM_BACKUP_CREATED ]] || return 0
    rm -rf -- "$SDDM_BACKUP_CREATED"
    rmdir -- "$SDDM_BACKUP_ROOT" 2>/dev/null || true
    rm -f -- "$SDDM_BACKUP_POINTER"
    SDDM_BACKUP_CREATED=""
}

sddm_sources_valid() {
    local file
    for file in "${SDDM_THEME_FILES[@]}"; do
        [[ -f $SDDM_THEME_SOURCE/$file && ! -L $SDDM_THEME_SOURCE/$file ]] ||
            { err "SDDM theme source is missing: $SDDM_THEME_SOURCE/$file"; return 1; }
    done
    [[ -f $SDDM_WALLPAPER_SOURCE && ! -L $SDDM_WALLPAPER_SOURCE ]] ||
        { err "SDDM wallpaper source is missing: $SDDM_WALLPAPER_SOURCE"; return 1; }
}

sddm_store_theme_backup() {
    local backup=$1 tmp="$1.nocturne-new" old="$1.nocturne-old"
    if ! rm -rf -- "$tmp" "$old" || ! cp -a -- "$SDDM_THEME_DIR" "$tmp"; then
        err "Could not back up existing SDDM theme: $SDDM_THEME_DIR"
        return 1
    fi
    if [[ -e $backup || -L $backup ]] && ! mv -T -- "$backup" "$old"; then
        rm -rf -- "$tmp"
        err "Could not rotate existing SDDM theme backup: $backup"
        return 1
    fi
    if ! mv -T -- "$tmp" "$backup"; then
        [[ -e $old || -L $old ]] && mv -T -- "$old" "$backup" 2>/dev/null || true
        rm -rf -- "$tmp"
        err "Could not store SDDM theme backup: $backup"
        return 1
    fi
    rm -rf -- "$old"
}

sddm_store_file_backup() {
    local source=$1 backup=$2 tmp="$2.nocturne-new"
    if ! rm -rf -- "$tmp" || ! cp -a -- "$source" "$tmp" ||
        ! mv -fT -- "$tmp" "$backup"; then
        rm -rf -- "$tmp"
        err "Could not back up existing SDDM configuration: $source"
        return 1
    fi
}

sddm_backup_existing() {
    local snap="" conflict=0 n=1 base
    { [[ -e $SDDM_THEME_DIR || -L $SDDM_THEME_DIR ]] && ! sddm_theme_owned; } && conflict=1
    { [[ -e $SDDM_CONFIG_FILE || -L $SDDM_CONFIG_FILE ]] && ! sddm_config_owned; } && conflict=1
    ((conflict)) || return 0
    [[ -f $SDDM_BACKUP_POINTER ]] && snap=$(cat -- "$SDDM_BACKUP_POINTER" 2>/dev/null || true)
    [[ -n $snap && -d $snap && ! -L $snap ]] || snap=""
    if [[ -z $snap ]]; then
        snap="$SDDM_BACKUP_ROOT/$(date +%Y%m%d-%H%M%S)"
        base=$snap
        while [[ -e $snap || -L $snap ]]; do snap="$base-$n"; n=$((n + 1)); done
        mkdir -p -- "$snap" || return 1
        SDDM_BACKUP_CREATED=$snap
        printf '%s\n' "$snap" >"$SDDM_BACKUP_POINTER" || return 1
    fi
    if [[ -e $SDDM_THEME_DIR || -L $SDDM_THEME_DIR ]] && ! sddm_theme_owned; then
        sddm_store_theme_backup "$snap/theme" || return 1
    fi
    if [[ -e $SDDM_CONFIG_FILE || -L $SDDM_CONFIG_FILE ]] && ! sddm_config_owned; then
        sddm_store_file_backup "$SDDM_CONFIG_FILE" "$snap/99-nocturne.conf" || return 1
    fi
    ok "Backed up existing SDDM files to $snap"
    return 0
}

sddm_rollback() {
    local priv=$1 rb=$2 theme_existed=$3 config_existed=$4
    "$priv" rm -rf -- "$SDDM_THEME_DIR" 2>/dev/null || true
    ((theme_existed)) && [[ -e $rb/theme || -L $rb/theme ]] &&
        "$priv" cp -a -- "$rb/theme" "$SDDM_THEME_DIR" 2>/dev/null || true
    "$priv" rm -f -- "$SDDM_CONFIG_FILE" 2>/dev/null || true
    ((config_existed)) && [[ -e $rb/config || -L $rb/config ]] &&
        "$priv" cp -a -- "$rb/config" "$SDDM_CONFIG_FILE" 2>/dev/null || true
    rm -rf -- "$rb"
}

sddm_install_files() {
    local priv=$1 rb=$2 file ok=1
    "$priv" rm -rf -- "$SDDM_THEME_DIR" || ok=0
    ((ok)) && { "$priv" install -d -m 755 -- "$SDDM_THEME_DIR" || ok=0; }
    for file in "${SDDM_THEME_FILES[@]}"; do
        ((ok)) && { "$priv" install -m 644 -- "$SDDM_THEME_SOURCE/$file" "$SDDM_THEME_DIR/$file" || ok=0; }
    done
    ((ok)) && { "$priv" install -m 644 -- "$SDDM_WALLPAPER_SOURCE" "$SDDM_THEME_DIR/Ellen.png" || ok=0; }
    ((ok)) && { "$priv" install -m 644 -- "$rb/marker" "$SDDM_THEME_DIR/.nocturne-theme" || ok=0; }
    ((ok)) && { "$priv" install -d -m 755 -- "$SDDM_CONFIG_DIR" || ok=0; }
    ((ok)) && { "$priv" install -m 644 -- "$rb/new-config" "$SDDM_CONFIG_FILE" || ok=0; }
    ((ok)) && { "$priv" systemctl enable "$SDDM_SERVICE" || ok=0; }
    ((ok))
}
