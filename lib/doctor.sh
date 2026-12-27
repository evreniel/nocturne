#!/usr/bin/env bash
# Read-only health report for Nocturne.

if [[ -n ${NOCTURNE_DOCTOR_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_DOCTOR_LOADED=1

doctor_dotfiles() {
    section "Dotfiles"
    local xdg=${XDG_CONFIG_HOME:-}
    if [[ -n $xdg && ${xdg%/} != "$HOME/.config" ]]; then
        warn "XDG_CONFIG_HOME is set to ${xdg%/}; Nocturne supports $HOME/.config only."
        return 0
    fi
    load_managed_paths
    scan_setup_conflicts

    local rel target source
    for rel in "${MANAGED_RELS[@]}"; do
        target="$HOME/$rel"
        source=$(managed_source_for "$rel")
        if [[ -f $target && ! -L $target ]] && cmp -s -- "$target" "$source"; then
            ok "installed $rel"
        elif [[ -e $target || -L $target ]]; then
            info "not installed by this checkout: $rel"
        else
            info "not installed: $rel"
        fi
    done
    if ((${#PENDING_RELS[@]} > 0)); then
        info "Conflicts found (setup would back them up):"
        print_conflict_summary
    else
        ok "No conflicting paths."
    fi

    local count=0 latest="" dir
    while IFS= read -r dir; do
        count=$((count + 1))
        latest=$dir
    done < <(backup_snapshots_sorted)
    if ((count > 0)); then
        info "Backups: $count snapshot(s), latest $latest"
    else
        info "No backups yet."
    fi
    info "Backup retention: $BACKUP_RETENTION snapshot(s)"
}

doctor_command() {
    doctor_packages
    doctor_dotfiles
    doctor_services
    theme_show
    default_shell_report
}
