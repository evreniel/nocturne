#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared globals are consumed by other modules.
# Install profile storage under ~/.config/nocturne/install.conf.

if [[ -n ${NOCTURNE_PROFILES_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_PROFILES_LOADED=1

PROFILES_FILE="$HOME/.config/nocturne/install.conf"
PROFILE_BACKUP_RETENTION="10"

profile_valid_name() {
    [[ $1 =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]]
}

profile_read() {
    local name=$1 line current="" found=0 key value
    local seen_retention=0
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
            backup_retention)
                ((seen_retention == 0)) || return 2
                [[ $value =~ ^[1-9][0-9]{0,5}$ ]] || return 2
                PROFILE_BACKUP_RETENTION=$value
                seen_retention=1
                ;;
            packages|components|aur_helper)
                # Legacy selection fields are ignored; packages and components are fixed.
                ;;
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
    retention_set "$PROFILE_BACKUP_RETENTION"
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
