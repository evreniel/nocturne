#!/usr/bin/env bash
# Install profile CLI commands for Nocturne.

if [[ -n ${NOCTURNE_PROFILES_COMMAND_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_PROFILES_COMMAND_LOADED=1

profile_list() {
    local line name count=0
    section "Install Profiles"
    if [[ -r $PROFILES_FILE ]]; then
        while IFS= read -r line || [[ -n $line ]]; do
            line=${line%$'\r'}
            if [[ $line =~ ^\[profile\ ([^]]+)\]$ ]]; then
                name=${BASH_REMATCH[1]}
                profile_valid_name "$name" || continue
                count=$((count + 1))
                info "$name"
            fi
        done <"$PROFILES_FILE"
    fi
    ((count > 0)) || info "No install profiles saved ($PROFILES_FILE)."
}

profile_show() {
    local name=$1
    profile_valid_name "$name" || die "Invalid profile name: $name"
    profile_read "$name" || die "Install profile not found: $name"
    section "Install Profile: $name"
    info "Packages: ${PROFILE_PACKAGES_CSV:-none}"
    info "Components: ${PROFILE_COMPONENTS_CSV:-none}"
    info "AUR helper: $PROFILE_AUR_HELPER"
    info "Backup retention: $PROFILE_BACKUP_RETENTION"
}

profile_command() {
    local sub=${1:-list}
    (($#)) && shift
    case "$sub" in
        list)
            (($# == 0)) || die "profile list takes no arguments."
            profile_list
            ;;
        show)
            (($# == 1)) || die "Usage: ./install.sh profile show <name>"
            profile_show "$1"
            ;;
        delete)
            (($# == 1)) || die "Usage: ./install.sh profile delete <name>"
            profile_delete "$1"
            ;;
        *)
            die "Unknown profile command: $sub. Use list, show, or delete."
            ;;
    esac
}
