#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared globals are consumed by other modules.
# Command-line option parsing for the Nocturne installer and CLI.

if [[ -n ${NOCTURNE_CLI_ARGS_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_CLI_ARGS_LOADED=1

DRY_RUN=${DRY_RUN:-0}
SKIP_PACKAGES=${SKIP_PACKAGES:-0}
[[ $DRY_RUN == 0 || $DRY_RUN == 1 ]] || die "DRY_RUN must be 0 or 1: $DRY_RUN"
[[ $SKIP_PACKAGES == 0 || $SKIP_PACKAGES == 1 ]] || die "SKIP_PACKAGES must be 0 or 1: $SKIP_PACKAGES"
WIZARD_FORCE=0
WIZARD_DISABLE=0

FLAG_PACKAGES=""
FLAG_GROUPS=""
FLAG_COMPONENTS=""
FLAG_AUR_HELPER=""
FLAG_PROFILE=""
FLAG_SAVE_PROFILE=""
FLAG_BACKUP_RETENTION=""
HAS_PACKAGES=0
HAS_GROUPS=0
HAS_COMPONENTS=0
HAS_AUR_HELPER=0
HAS_PROFILE=0
HAS_SAVE_PROFILE=0
HAS_RETENTION=0

CLI_COMMAND=setup
CLI_ARGS=()

cli_set_option_value() {
    local option=$1 value=$2
    case "$option" in
        --packages) FLAG_PACKAGES=$value; HAS_PACKAGES=1 ;;
        --groups) FLAG_GROUPS=$value; HAS_GROUPS=1 ;;
        --components) FLAG_COMPONENTS=$value; HAS_COMPONENTS=1 ;;
        --aur-helper) FLAG_AUR_HELPER=$value; HAS_AUR_HELPER=1 ;;
        --profile) FLAG_PROFILE=$value; HAS_PROFILE=1 ;;
        --save-profile) FLAG_SAVE_PROFILE=$value; HAS_SAVE_PROFILE=1 ;;
        --backup-retention) FLAG_BACKUP_RETENTION=$value; HAS_RETENTION=1 ;;
        *) die "unknown option: $option" ;;
    esac
}

cli_parse_args() {
    local -a positional=()
    local option value

    while (($#)); do
        case "$1" in
            -h|--help)
                usage
                exit 0
                ;;
            --dry-run)
                DRY_RUN=1
                shift
                ;;
            --skip-packages)
                SKIP_PACKAGES=1
                shift
                ;;
            --wizard)
                WIZARD_FORCE=1
                shift
                ;;
            --no-wizard)
                WIZARD_DISABLE=1
                shift
                ;;
            --packages|--groups|--components|--aur-helper|--profile|\
            --save-profile|--backup-retention)
                option=$1
                (($# >= 2)) || die "$option requires a value."
                value=$2
                cli_set_option_value "$option" "$value"
                shift 2
                ;;
            --)
                shift
                positional+=("$@")
                break
                ;;
            -*)
                die "unknown option: $1"
                ;;
            *)
                positional+=("$1")
                shift
                ;;
        esac
    done

    if ((${#positional[@]} > 0)); then
        CLI_COMMAND=${positional[0]}
        CLI_ARGS=("${positional[@]:1}")
    else
        CLI_COMMAND=setup
        CLI_ARGS=()
    fi
}
