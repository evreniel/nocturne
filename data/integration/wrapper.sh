#!/bin/sh
# Nocturne command wrapper.
# Each ~/.local/bin copy is named after the real command. This script finds
# the real binary outside ~/.local/bin and applies the isolated config path.
set -u

command_name=${0##*/}
config_root=${HOME:?}/.config/nocturne
wrapper_real=$(readlink -f -- "$0" 2>/dev/null) || wrapper_real=$0

find_real() {
    name=$1
    old_ifs=$IFS
    IFS=:
    for dir in ${PATH:-}; do
        [ -n "$dir" ] || dir=.
        case "$dir" in
            "$HOME/.local/bin"|"$HOME/.local/bin/"|"$HOME/.local/bin/.") continue ;;
        esac
        candidate="$dir/$name"
        case "$dir" in
            /*) ;;
            *) candidate="./$candidate" ;;
        esac
        if [ -x "$candidate" ] && [ ! -d "$candidate" ]; then
            resolved=$(readlink -f -- "$candidate" 2>/dev/null) || resolved=$candidate
            [ "$resolved" = "$wrapper_real" ] && continue
            printf '%s\n' "$candidate"
            IFS=$old_ifs
            return 0
        fi
    done
    IFS=$old_ifs
    return 1
}

real_bin=$(find_real "$command_name") || {
    printf 'nocturne: %s not found in PATH\n' "$command_name" >&2
    exit 127
}

case "$command_name" in
    kitty)
        KITTY_CONFIG_DIRECTORY="$config_root/kitty"
        export KITTY_CONFIG_DIRECTORY
        exec "$real_bin" "$@"
        ;;
    btop)
        exec "$real_bin" --config "$config_root/btop/btop.conf" --themes-dir "$HOME/.local/state/nocturne/theme" "$@"
        ;;
    htop)
        HTOPRC="$HOME/.local/state/nocturne/theme/htoprc"
        export HTOPRC
        exec "$real_bin" "$@"
        ;;
    fastfetch)
        exec "$real_bin" --config "$config_root/fastfetch/config.jsonc" "$@"
        ;;
    zeditor)
        XDG_CONFIG_HOME="$config_root"
        export XDG_CONFIG_HOME
        exec "$real_bin" "$@"
        ;;
    noctalia)
        NOCTALIA_CONFIG_HOME="$config_root"
        export NOCTALIA_CONFIG_HOME
        exec "$real_bin" "$@"
        ;;
    starship)
        STARSHIP_CONFIG="$config_root/starship/starship.toml"
        export STARSHIP_CONFIG
        exec "$real_bin" "$@"
        ;;
    spotify)
        noframe_lib="$HOME/.local/lib/nocturne/cef-noframe.so"
        if [ -r "$noframe_lib" ]; then
            LD_PRELOAD="$noframe_lib${LD_PRELOAD:+:$LD_PRELOAD}"
            export LD_PRELOAD
        fi
        exec "$real_bin" "$@"
        ;;
    *)
        printf 'nocturne: unsupported wrapper %s\n' "$command_name" >&2
        exit 127
        ;;
esac
