#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared globals are consumed by other modules.
# Theme constants and profile metadata for Nocturne.

if [[ -n ${NOCTURNE_THEME_CORE_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_THEME_CORE_LOADED=1

# Shipped configs import these exact paths, so they stay under ~/.local/state
# regardless of XDG_STATE_HOME.
THEME_STATE_DIR="$HOME/.local/state/nocturne/theme"
THEME_STATE_FILE="$THEME_STATE_DIR/state"
THEME_NIRI_FILE="$THEME_STATE_DIR/niri-colors.kdl"
THEME_ALACRITTY_FILE="$THEME_STATE_DIR/alacritty.toml"
THEME_KITTY_FILE="$THEME_STATE_DIR/kitty-colors.conf"
THEME_GHOSTTY_FILE="$THEME_STATE_DIR/ghostty-colors"
THEME_FOOT_FILE="$THEME_STATE_DIR/foot-colors.ini"
THEME_WEZTERM_FILE="$THEME_STATE_DIR/wezterm-colors.lua"
THEME_NVIM_FILE="$THEME_STATE_DIR/nvim.lua"
THEME_VIM_FILE="$THEME_STATE_DIR/vim.vim"
THEME_GTK_FILE="$THEME_STATE_DIR/gtk.css"
THEME_THUNAR_FILE="$THEME_STATE_DIR/thunar.css"

THEME_PROFILES=(nocturne-crimson nocturne-monochrome)
THEME_MODES=(dark light auto)
THEME_DEFAULT_PROFILE=nocturne-crimson
THEME_DEFAULT_MODE=dark

THEME_STATE_PRESENT=0
THEME_STATE_PROFILE=$THEME_DEFAULT_PROFILE
THEME_STATE_MODE=$THEME_DEFAULT_MODE
THEME_STATE_RESOLVED=dark
THEME_NOCTALIA_RESOLVED=""

THEME_REQUIRED_TOKENS=(
    primary on_primary secondary on_secondary tertiary on_tertiary
    error on_error surface on_surface surface_container on_surface_variant
    outline_variant hover on_hover shadow
    term_background term_foreground term_cursor term_cursor_text
    term_selection_bg term_selection_fg
    ansi_black ansi_red ansi_green ansi_yellow ansi_blue ansi_magenta
    ansi_cyan ansi_white
    bright_black bright_red bright_green bright_yellow bright_blue
    bright_magenta bright_cyan bright_white
)

declare -gA THEME_TOKENS=()

theme_is_profile() {
    array_contains "$1" "${THEME_PROFILES[@]}"
}

theme_is_mode() {
    array_contains "$1" "${THEME_MODES[@]}"
}

theme_profile_label() {
    case "$1" in
        nocturne-crimson) printf 'Nocturne Crimson\n' ;;
        nocturne-monochrome) printf 'Nocturne Monochrome\n' ;;
        *) return 1 ;;
    esac
}

theme_palette_name() {
    case "$1" in
        nocturne-crimson) printf 'NocturneCrimson\n' ;;
        nocturne-monochrome) printf 'NocturneMonochrome\n' ;;
        *) return 1 ;;
    esac
}

theme_selection_valid() {
    local profile=$1 mode=$2 resolved=$3
    theme_is_profile "$profile" || return 1
    theme_is_mode "$mode" || return 1
    [[ $resolved == dark || $resolved == light ]] || return 1
    [[ $mode == auto || $resolved == "$mode" ]]
}

theme_state_dir_safe() {
    local dir=$HOME part
    local -a parts=(.local state nocturne theme)
    for part in "${parts[@]}"; do
        dir="$dir/$part"
        [[ ! -L $dir ]] || { err "Theme state path contains a symlink: $dir"; return 1; }
        [[ ! -e $dir || -d $dir ]] || { err "Theme state path is not a directory: $dir"; return 1; }
    done
}

theme_time_fallback() {
    local hour
    hour=$(date +%H) || {
        printf 'dark\n'
        return 0
    }
    hour=$((10#$hour))
    if ((hour >= 7 && hour < 19)); then
        printf 'light\n'
    else
        printf 'dark\n'
    fi
}
