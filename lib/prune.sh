#!/usr/bin/env bash
# Backup snapshot rotation and prune command for Nocturne.

if [[ -n ${NOCTURNE_PRUNE_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_PRUNE_LOADED=1

prune_backups() {
    local keep=$1
    shift || true
    local -a protected=("$@")
    local -a snaps=()
    local total cutoff i snap

    valid_retention "$keep" || {
        err "Backup retention must be a positive integer: $keep"
        return 1
    }
    mapfile -t snaps < <(backup_snapshots_sorted)
    total=${#snaps[@]}
    ((total > keep)) || return 0
    cutoff=$((total - keep))

    for ((i = 0; i < cutoff; i++)); do
        snap=${snaps[$i]}
        if ((${#protected[@]} > 0)); then
            local skip=0 protected_snap
            for protected_snap in "${protected[@]}"; do
                [[ $snap == "$protected_snap" ]] && skip=1 && break
            done
            ((skip)) && continue
        fi
        [[ -n $snap && $snap == "$BACKUP_ROOT"/* ]] || continue
        [[ -d $snap && ! -L $snap && -f $snap/manifest.tsv && ! -L $snap/manifest.tsv ]] || continue
        if ((DRY_RUN)); then
            info "[dry-run] prune backup snapshot $snap"
        else
            if ! rm -rf -- "$snap"; then
                err "Could not prune backup snapshot: $snap"
                return 1
            fi
            info "Pruned backup snapshot: $snap"
        fi
    done
    return 0
}

prune_command() {
    local keep=${BACKUP_RETENTION:-10}
    if (($# > 1)); then
        die "Usage: ./install.sh prune [keep]"
    fi
    if (($# == 1)); then
        keep=$1
    fi
    section "Prune Backups"
    info "Retention: latest $keep snapshot(s)."
    if ! prune_backups "$keep"; then
        return 1
    fi
    ok "Backup rotation complete."
}
