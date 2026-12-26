#!/usr/bin/env bash
# Nocturne installer and manager entrypoint.
set -euo pipefail

NOCTURNE_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export NOCTURNE_ROOT

# shellcheck source=lib/common.sh
source "$NOCTURNE_ROOT/lib/common.sh"
# shellcheck source=lib/packages.sh
source "$NOCTURNE_ROOT/lib/packages.sh"
# shellcheck source=lib/dotfiles.sh
source "$NOCTURNE_ROOT/lib/dotfiles.sh"

DRY_RUN=${DRY_RUN:-0}
SKIP_PACKAGES=${SKIP_PACKAGES:-0}

usage() {
    cat <<'EOF'
Usage: ./install.sh [command] [options]

Commands:
  setup              Install missing packages, link configs, validate (default)
  doctor             Report package, config, and backup status without changes
  restore [snapshot] Restore a backup snapshot (default: latest)
  uninstall          Remove Nocturne symlinks, keep user files and backups
  help               Show this help

Options:
  --dry-run          Print planned changes without applying them
  --skip-packages    Only set up dotfiles (setup command)
  -h, --help         Show this help

Examples:
  ./install.sh
  ./install.sh doctor
  ./install.sh --dry-run
  ./install.sh --skip-packages
  ./install.sh restore
  ./install.sh restore 20260101-120000
  ./install.sh uninstall
EOF
}

main() {
    local command="setup"
    local restore_target=""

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
            setup|doctor|restore|uninstall|help)
                command="$1"
                ;;
            -)
                die "unknown option: $1"
                ;;
            -*)
                die "unknown option: $1"
                ;;
            *)
                if [[ $command == restore && -z $restore_target ]]; then
                    restore_target="$1"
                else
                    die "unexpected argument: $1"
                fi
                ;;
        esac
        shift
    done

    if [[ $command == help ]]; then
        usage
        return 0
    fi

    if [[ $command != setup && $SKIP_PACKAGES == 1 ]]; then
        die "--skip-packages only applies to setup"
    fi

    case "$command" in
        setup)
            if ((EUID == 0)); then
                die "Do not run setup as root. Run it as your user; sudo is used only for packages."
            fi
            setup_packages
            setup_dotfiles
            ;;
        doctor)
            doctor_packages
            doctor_dotfiles
            ;;
        restore)
            if ((EUID == 0)); then
                die "Do not run restore as root. Run it as your user."
            fi
            restore_dotfiles "$restore_target"
            ;;
        uninstall)
            if ((EUID == 0)); then
                die "Do not run uninstall as root. Run it as your user."
            fi
            uninstall_dotfiles
            ;;
    esac
}

main "$@"
