#!/usr/bin/env bash
# Nocturne installer and manager entrypoint.
set -euo pipefail

NOCTURNE_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export NOCTURNE_ROOT

# shellcheck source=lib/common.sh
source "$NOCTURNE_ROOT/lib/common.sh"
# shellcheck source=lib/packages.sh
source "$NOCTURNE_ROOT/lib/packages.sh"
# shellcheck source=lib/theme.sh
source "$NOCTURNE_ROOT/lib/theme.sh"
# shellcheck source=lib/dotfiles.sh
source "$NOCTURNE_ROOT/lib/dotfiles.sh"

DRY_RUN=${DRY_RUN:-0}
SKIP_PACKAGES=${SKIP_PACKAGES:-0}

usage() {
    cat <<'EOF'
Usage: ./install.sh [command] [options]

Commands:
  setup              Install missing packages, link configs, generate theme, validate (default)
  doctor             Report package, config, theme, and backup status
  restore [snapshot] Restore a backup snapshot (default: latest)
  uninstall          Remove Nocturne symlinks, keep user files and backups
  theme [command]    Show, preview, or switch the Nocturne theme
  help               Show this help

Options:
  --dry-run          Print planned changes without applying them
  --skip-packages    Only set up dotfiles and theme (setup command)
  -h, --help         Show this help

Theme commands:
  ./install.sh theme [show]
  ./install.sh theme list
  ./install.sh theme preview [profile] [mode]
  ./install.sh theme set <profile> [mode]
  ./install.sh theme mode <dark|light|auto>

Examples:
  ./install.sh
  ./install.sh doctor
  ./install.sh --dry-run
  ./install.sh --skip-packages
  ./install.sh restore
  ./install.sh restore 20260101-120000
  ./install.sh uninstall
  ./install.sh theme preview nocturne-crimson dark
  ./install.sh theme set nocturne-crimson light
  ./install.sh theme set nocturne-monochrome dark
EOF
}

main() {
    local -a args=()
    local command restore_target=""

    while (($#)); do
        case "$1" in
            -h|--help)
                usage
                return 0
                ;;
            --dry-run)
                DRY_RUN=1
                ;;
            --skip-packages)
                SKIP_PACKAGES=1
                ;;
            --)
                shift
                args+=("$@")
                break
                ;;
            -*)
                die "unknown option: $1"
                ;;
            *)
                args+=("$1")
                ;;
        esac
        shift
    done

    command=setup
    if ((${#args[@]} > 0)); then
        command=${args[0]}
        args=("${args[@]:1}")
    fi

    if [[ $command == help ]]; then
        ((${#args[@]} == 0)) || die "unexpected argument: ${args[0]}"
        usage
        return 0
    fi

    if [[ $command != setup && $SKIP_PACKAGES == 1 ]]; then
        die "--skip-packages only applies to setup"
    fi

    case "$command" in
        setup)
            ((${#args[@]} == 0)) || die "unexpected argument: ${args[0]}"
            if ((EUID == 0)); then
                die "Do not run setup as root. Run it as your user; sudo is used only for packages."
            fi
            setup_packages
            setup_dotfiles
            if ! theme_prepare_for_setup; then
                die "Theme setup failed. Dotfiles are installed, but generated theme files could not be written."
            fi
            theme_sync_noctalia_after_setup
            ;;
        doctor)
            ((${#args[@]} == 0)) || die "unexpected argument: ${args[0]}"
            doctor_packages
            doctor_dotfiles
            theme_show
            ;;
        restore)
            ((${#args[@]} <= 1)) || die "restore takes at most one snapshot."
            if ((EUID == 0)); then
                die "Do not run restore as root. Run it as your user."
            fi
            restore_target=${args[0]:-}
            restore_dotfiles "$restore_target"
            ;;
        uninstall)
            ((${#args[@]} == 0)) || die "unexpected argument: ${args[0]}"
            if ((EUID == 0)); then
                die "Do not run uninstall as root. Run it as your user."
            fi
            uninstall_dotfiles
            ;;
        theme)
            theme_command "${args[@]}"
            ;;
        *)
            die "unknown command: $command"
            ;;
    esac
}

main "$@"
