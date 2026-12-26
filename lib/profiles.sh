#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared globals are consumed by other modules.
# Install profile storage under ~/.config/nocturne/install.conf.

if [[ -n ${NOCTURNE_PROFILES_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_PROFILES_LOADED=1

PROFILES_FILE="$HOME/.config/nocturne/install.conf"
PROFILE_PACKAGES_CSV=""
PROFILE_COMPONENTS_CSV=""
PROFILE_AUR_HELPER="paru"
PROFILE_BACKUP_RETENTION="10"

profile_valid_name() {
    [[ $1 =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]]
}

profile_read() {
    local name=$1 line current="" found=0 key value
    local seen_packages=0 seen_components=0 seen_helper=0 seen_retention=0
    PROFILE_PACKAGES_CSV=""
    PROFILE_COMPONENTS_CSV=""
    PROFILE_AUR_HELPER="paru"
    PROFILE_BACKUP_RETENTION="10"
    profile_valid_name "$name" || return 2
    [[ -r $PROFILES_FILE ]] || return 1

    while IFS= read -r line || [[ -n $line ]]; do
        line=${line%$'\r'}
        [[ -z $line || $line == \#* ]] && continue
        if [[ $line == \[* ]]; then
            [[ $line =~ ^\[profile\ ([^]]+)\]$ ]] || return 2
            current=${BASH_REMATCH[1]}
            profile_valid_name "$current" || return 2
            if [[ $current == "$name" ]]; then
                ((found == 0)) || return 2
                found=1
            fi
            continue
        fi
        if [[ $current != "$name" ]] || ((found == 0)); then
            continue
        fi
        [[ $line == *=* ]] || return 2
        key=${line%%=*}
        value=${line#*=}
        [[ $value != *$'\t'* && $value != *$'\r'* ]] || return 2
        case "$key" in
            packages)
                ((seen_packages == 0)) || return 2
                PROFILE_PACKAGES_CSV=$value; seen_packages=1 ;;
            components)
                ((seen_components == 0)) || return 2
                PROFILE_COMPONENTS_CSV=$value; seen_components=1 ;;
            aur_helper)
                ((seen_helper == 0)) || return 2
                case "$value" in paru|yay) ;; *) return 2 ;; esac
                PROFILE_AUR_HELPER=$value; seen_helper=1 ;;
            backup_retention)
                ((seen_retention == 0)) || return 2
                [[ $value =~ ^[1-9][0-9]{0,5}$ ]] || return 2
                PROFILE_BACKUP_RETENTION=$value; seen_retention=1 ;;
            *) return 2 ;;
        esac
    done <"$PROFILES_FILE"
    ((found))
}

profile_load() {
    local name=$1
    profile_valid_name "$name" || die "Invalid profile name: $name"
    if ! profile_read "$name"; then
        die "Install profile not found or invalid: $name ($PROFILES_FILE)"
    fi
    selection_apply_defaults >/dev/null || return 1
    SELECTED_PACKAGES=()
    SELECTED_COMPONENTS=()
    selection_add_packages_csv "$PROFILE_PACKAGES_CSV"
    selection_set_components_csv "$PROFILE_COMPONENTS_CSV"
    selection_set_aur_helper "$PROFILE_AUR_HELPER"
    selection_set_retention "$PROFILE_BACKUP_RETENTION"
}

profile_write_filtered() {
    local name=$1 dest=$2 line current="" skip=0 wrote=0
    profile_valid_name "$name" || return 1
    [[ -f $dest ]] || : >"$dest" || return 1
    if [[ -r $PROFILES_FILE ]]; then
        while IFS= read -r line || [[ -n $line ]]; do
            line=${line%$'\r'}
            if [[ $line =~ ^\[profile\ ([^]]+)\]$ ]]; then
                current=${BASH_REMATCH[1]}
                if [[ $current == "$name" ]]; then skip=1; else skip=0; fi
            fi
            ((skip)) && continue
            if ((wrote == 0)) && [[ -z $line ]]; then continue; fi
            printf '%s\n' "$line" >>"$dest" || return 1
            wrote=1
        done <"$PROFILES_FILE"
    fi
    return 0
}

profile_save() {
    local name=$1 tmp
    profile_valid_name "$name" || die "Invalid profile name: $name"
    if ((DRY_RUN)); then
        info "[dry-run] save profile $name to $PROFILES_FILE"
        return 0
    fi
    mkdir -p -- "${PROFILES_FILE%/*}" || return 1
    tmp=$(mktemp -- "${PROFILES_FILE}.XXXXXX") || return 1
    if ! profile_write_filtered "$name" "$tmp"; then rm -f -- "$tmp"; return 1; fi
    {
        [[ -s $tmp ]] && printf '\n'
        printf '[profile %s]\n' "$name"
        printf 'packages=%s\n' "$(selection_join_selected)"
        printf 'components=%s\n' "$(selection_components_csv)"
        printf 'aur_helper=%s\n' "$AUR_HELPER"
        printf 'backup_retention=%s\n' "$BACKUP_RETENTION"
    } >>"$tmp" || {
        rm -f -- "$tmp"
        return 1
    }
    if ! chmod 644 -- "$tmp" || ! mv -fT -- "$tmp" "$PROFILES_FILE"; then
        rm -f -- "$tmp"
        return 1
    fi
}

profile_delete() {
    local name=$1 tmp
    profile_valid_name "$name" || die "Invalid profile name: $name"
    profile_read "$name" || die "Install profile not found: $name"
    if ((DRY_RUN)); then
        info "[dry-run] delete profile $name from $PROFILES_FILE"
        return 0
    fi
    tmp=$(mktemp -- "${PROFILES_FILE}.XXXXXX") || return 1
    if ! profile_write_filtered "$name" "$tmp"; then rm -f -- "$tmp"; return 1; fi
    if ! chmod 644 -- "$tmp" || ! mv -fT -- "$tmp" "$PROFILES_FILE"; then
        rm -f -- "$tmp"
        return 1
    fi
    ok "Deleted install profile: $name"
}
