#!/usr/bin/env bash
# Theme command dispatch and usage text for Nocturne.

if [[ -n ${NOCTURNE_THEME_COMMAND_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_THEME_COMMAND_LOADED=1

theme_usage() {
    cat <<'EOF'
Usage: ./install.sh theme [command]

Commands:
  show                         Show the saved theme and generated files (default)
  list                         List available profiles and modes
  preview [profile] [mode]     Print 24-bit swatches for a profile and mode
  set <profile> [mode]         Apply a profile and optional mode (default: current or dark)
  mode <dark|light|auto>       Change the mode of the current profile
  help                         Show this help

Profiles:
  nocturne-crimson             Ink, ivory, cool grey, crimson, and shark teal (default)
  nocturne-monochrome          Neutral greys with no chromatic accent

Examples:
  ./install.sh theme
  ./install.sh theme list
  ./install.sh theme preview nocturne-crimson dark
  ./install.sh theme set nocturne-crimson light
  ./install.sh theme set nocturne-crimson auto
  ./install.sh theme set nocturne-monochrome dark
  ./install.sh theme mode dark
EOF
}

theme_command_set() {
    local profile=$1 mode=${2:-}
    theme_is_profile "$profile" || die "Unknown theme profile: $profile. Available: ${THEME_PROFILES[*]}"
    if [[ -n $mode ]] && ! theme_is_mode "$mode"; then
        die "Unknown theme mode: $mode. Use dark, light, or auto."
    fi
    if ((EUID == 0)); then
        die "Do not run theme changes as root. Run as your user."
    fi

    local rc=0
    theme_read_state || rc=$?
    if [[ -z $mode ]]; then
        if ((rc == 0)); then
            mode=$THEME_STATE_MODE
        else
            mode=$THEME_DEFAULT_MODE
        fi
    fi
    theme_apply "$profile" "$mode"
}

theme_command_mode() {
    local mode=$1
    theme_is_mode "$mode" || die "Unknown theme mode: $mode. Use dark, light, or auto."
    if ((EUID == 0)); then
        die "Do not run theme changes as root. Run as your user."
    fi

    local rc=0
    theme_read_state || rc=$?
    local profile=$THEME_STATE_PROFILE
    if ((rc == 2)); then
        warn "Ignoring invalid theme state; using default profile $profile."
    fi
    theme_apply "$profile" "$mode"
}

theme_command() {
    local sub=${1:-show}
    if (($#)); then
        shift
    fi
    case "$sub" in
        show)
            (($# == 0)) || die "theme show takes no arguments."
            theme_show
            ;;
        list)
            (($# == 0)) || die "theme list takes no arguments."
            theme_list
            ;;
        preview)
            (($# <= 2)) || die "Usage: ./install.sh theme preview [profile] [mode]"
            theme_preview "$@"
            ;;
        set)
            (($# >= 1 && $# <= 2)) || die "Usage: ./install.sh theme set <profile> [mode]"
            theme_command_set "$@"
            ;;
        mode)
            (($# == 1)) || die "Usage: ./install.sh theme mode <dark|light|auto>"
            theme_command_mode "$1"
            ;;
        help|-h|--help)
            theme_usage
            ;;
        *)
            die "Unknown theme command: $sub. Run ./install.sh theme help."
            ;;
    esac
}
