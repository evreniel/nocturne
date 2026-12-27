#!/usr/bin/env bash
# Setup and uninstall commands for the Nocturne SDDM login theme.

if [[ -n ${NOCTURNE_SDDM_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_SDDM_LOADED=1

sddm_setup() {
    section "Display Manager"
    sddm_sources_valid || return 1
    if ((DRY_RUN)); then
        info "[dry-run] install SDDM theme to $SDDM_THEME_DIR"
        info "[dry-run] write SDDM theme selection to $SDDM_CONFIG_FILE"
        info "[dry-run] systemctl enable $SDDM_SERVICE"
        return 0
    fi
    local priv rb theme_existed=0 config_existed=0
    priv=$(privilege_command) || {
        err "Neither sudo nor doas is available. SDDM theme and service could not be installed."
        return 1
    }
    mkdir -p -- "$STATE_DIR" || return 1
    rb=$(mktemp -d -- "$STATE_DIR/.sddm.XXXXXX") || return 1
    if [[ -e $SDDM_THEME_DIR || -L $SDDM_THEME_DIR ]]; then
        cp -a -- "$SDDM_THEME_DIR" "$rb/theme" || { rm -rf -- "$rb"; return 1; }
        theme_existed=1
    fi
    if [[ -e $SDDM_CONFIG_FILE || -L $SDDM_CONFIG_FILE ]]; then
        cp -a -- "$SDDM_CONFIG_FILE" "$rb/config" || { rm -rf -- "$rb"; return 1; }
        config_existed=1
    fi
    # shellcheck disable=SC2034 # Shared global is consumed by lib/sddm-system.sh.
    SDDM_BACKUP_CREATED=""
    if ! sddm_backup_existing; then
        sddm_discard_backup
        rm -rf -- "$rb"
        return 1
    fi
    printf 'Nocturne SDDM theme\n' >"$rb/marker"
    printf '# Managed by Nocturne.\n[Theme]\nCurrent=nocturne\n' >"$rb/new-config"
    if ! sddm_install_files "$priv" "$rb"; then
        err "Could not install the SDDM theme or enable $SDDM_SERVICE. Rolling back."
        sddm_rollback "$priv" "$rb" "$theme_existed" "$config_existed"
        sddm_discard_backup
        return 1
    fi
    rm -rf -- "$rb"
    ok "SDDM theme installed: $SDDM_THEME_DIR"
    ok "SDDM service enabled: $SDDM_SERVICE"
    return 0
}

sddm_remove() {
    local priv snap
    if ((DRY_RUN)); then
        if sddm_theme_owned || sddm_config_owned || [[ -f $SDDM_BACKUP_POINTER ]]; then
            info "[dry-run] remove Nocturne SDDM theme and configuration"
        fi
        return 0
    fi
    if ! sddm_theme_owned && ! sddm_config_owned && [[ ! -f $SDDM_BACKUP_POINTER ]]; then
        return 0
    fi
    priv=$(privilege_command) || {
        warn "Neither sudo nor doas is available; SDDM theme and configuration were left in place."
        return 0
    }
    sddm_config_owned && { "$priv" rm -f -- "$SDDM_CONFIG_FILE" || return 1; }
    sddm_theme_owned && { "$priv" rm -rf -- "$SDDM_THEME_DIR" || return 1; }
    if [[ -f $SDDM_BACKUP_POINTER ]]; then
        snap=$(cat -- "$SDDM_BACKUP_POINTER" 2>/dev/null || true)
        if [[ -n $snap && -d $snap && ! -L $snap ]]; then
            if [[ -e $snap/theme || -L $snap/theme ]] &&
                [[ ! -e $SDDM_THEME_DIR && ! -L $SDDM_THEME_DIR ]]; then
                "$priv" install -d -m 755 -- "${SDDM_THEME_DIR%/*}" || return 1
                "$priv" cp -a -- "$snap/theme" "$SDDM_THEME_DIR" || return 1
            fi
            if [[ -e $snap/99-nocturne.conf || -L $snap/99-nocturne.conf ]] &&
                [[ ! -e $SDDM_CONFIG_FILE && ! -L $SDDM_CONFIG_FILE ]]; then
                "$priv" install -d -m 755 -- "$SDDM_CONFIG_DIR" || return 1
                "$priv" cp -a -- "$snap/99-nocturne.conf" "$SDDM_CONFIG_FILE" || return 1
            fi
            rm -rf -- "$snap"
        fi
        rm -f -- "$SDDM_BACKUP_POINTER"
        rmdir -- "$SDDM_BACKUP_ROOT" 2>/dev/null || true
    fi
    ok "Removed Nocturne SDDM theme and configuration."
    return 0
}
