#!/usr/bin/env bash
# Dotfile rollback, config validation, and next-step reporting.

if [[ -n ${NOCTURNE_DOTFILES_SUPPORT_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_DOTFILES_SUPPORT_LOADED=1

rollback_setup() {
    local snap=${1:-}
    info "Rolling back changes..."
    if ! rollback_installed_files; then
        err "Could not remove installed files during rollback."
    fi
    prune_empty_dirs
    if [[ -n $snap && -d $snap ]]; then
        if move_pending_entries_back "$snap" "${#PENDING_RELS[@]}"; then
            if snapshot_cleanup_empty "$snap"; then
                info "Previous configs restored from backup."
            else
                err "Previous configs restored from backup. Backup kept at $snap"
            fi
        else
            err "Could not restore every backup entry. Backup kept at $snap"
        fi
    fi
}

validate_installed_configs() {
    local output failed=0
    local niri_config="$HOME/.config/nocturne/niri/config.kdl"
    local noctalia_config="$HOME/.config/nocturne/noctalia/config.toml"

    if [[ -f $niri_config ]]; then
        if command -v niri >/dev/null 2>&1; then
            if output=$(niri validate -c "$niri_config" 2>&1); then
                ok "niri config is valid."
            else
                err "niri validate failed:"
                printf '%s\n' "$output" >&2
                failed=1
            fi
        else
            warn "niri not found; skipping config validation."
        fi
    fi
    if [[ -f $noctalia_config ]]; then
        if command -v noctalia >/dev/null 2>&1; then
            if output=$(noctalia config validate "$noctalia_config" 2>&1); then
                ok "noctalia config is valid."
            else
                err "noctalia config validation failed:"
                printf '%s\n' "$output" >&2
                failed=1
            fi
        else
            warn "noctalia not found; skipping config validation."
        fi
    fi
    return "$failed"
}

print_next_steps() {
    info "Configs installed into $HOME/.config/nocturne."
    if [[ -n ${NIRI_SOCKET:-} ]]; then
        info "Inside a Niri session: Noctalia hot reloads. Restart the session for startup or Niri config changes."
    elif [[ -n ${WAYLAND_DISPLAY:-} ]]; then
        info "Log out of the current session, choose Niri, and log in."
    elif command -v uwsm >/dev/null 2>&1; then
        info "Start Niri from a TTY with: uwsm start niri-session"
    else
        info "Start Niri from a TTY with: niri-session"
    fi
}
