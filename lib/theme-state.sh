#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared globals are consumed by other modules.
# Theme state loading and token parsing for Nocturne.

if [[ -n ${NOCTURNE_THEME_STATE_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_THEME_STATE_LOADED=1

theme_read_state() {
    THEME_STATE_PRESENT=0
    THEME_STATE_PROFILE=$THEME_DEFAULT_PROFILE
    THEME_STATE_MODE=$THEME_DEFAULT_MODE
    THEME_STATE_RESOLVED=dark
    [[ -f $THEME_STATE_FILE ]] || return 1

    local key value profile="" mode="" resolved="" seen_profile=0 seen_mode=0
    while IFS='=' read -r key value || [[ -n ${key:-} ]]; do
        key=${key%$'\r'}
        case "$key" in
            ""|\#*) continue ;;
            profile)
                profile=$value
                seen_profile=1
                ;;
            mode)
                mode=$value
                seen_mode=1
                ;;
            resolved) resolved=$value ;;
            *) return 2 ;;
        esac
    done <"$THEME_STATE_FILE"

    if ((seen_profile == 0 || seen_mode == 0)); then
        return 2
    fi
    if ! theme_is_profile "$profile" || ! theme_is_mode "$mode"; then
        return 2
    fi
    if [[ -z $resolved ]]; then
        if [[ $mode == auto ]]; then
            resolved=$(theme_time_fallback)
        else
            resolved=$mode
        fi
    fi
    if [[ $resolved != dark && $resolved != light ]]; then
        return 2
    fi
    if [[ $mode != auto && $resolved != "$mode" ]]; then
        return 2
    fi

    THEME_STATE_PRESENT=1
    THEME_STATE_PROFILE=$profile
    THEME_STATE_MODE=$mode
    THEME_STATE_RESOLVED=$resolved
    return 0
}

theme_load_tokens() {
    local file=$1 key value token
    THEME_TOKENS=()
    [[ -r $file ]] || {
        err "Theme tokens not found: $file"
        return 1
    }

    while IFS='=' read -r key value || [[ -n ${key:-} ]]; do
        key=${key%$'\r'}
        value=${value%$'\r'}
        [[ -z $key || $key == \#* ]] && continue
        if [[ ! $value =~ ^#[0-9A-Fa-f]{6}$ ]]; then
            err "Invalid color for theme token $key in $file: $value"
            return 1
        fi
        THEME_TOKENS["$key"]=${value^^}
    done <"$file"

    for token in "${THEME_REQUIRED_TOKENS[@]}"; do
        if [[ -z ${THEME_TOKENS[$token]:-} ]]; then
            err "Missing theme token $token in $file"
            return 1
        fi
    done
    return 0
}
