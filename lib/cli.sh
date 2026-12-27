#!/usr/bin/env bash
# Command dispatch for the Nocturne installer and CLI.

if [[ -n ${NOCTURNE_CLI_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_CLI_LOADED=1

cli_require_no_args() {
    ((${#CLI_ARGS[@]} == 0)) || die "unexpected argument: ${CLI_ARGS[0]}"
}

cli_dispatch() {
    if [[ $CLI_COMMAND == help ]]; then
        cli_require_no_args
        usage
        return 0
    fi
    if [[ $CLI_COMMAND != setup && $SKIP_PACKAGES == 1 ]]; then
        die "--skip-packages only applies to setup"
    fi

    case "$CLI_COMMAND" in
        setup)
            cli_require_no_args
            cmd_setup
            ;;
        doctor)
            cli_require_no_args
            retention_apply_defaults
            doctor_command
            ;;
        restore)
            ((${#CLI_ARGS[@]} <= 1)) || die "restore takes at most one snapshot."
            if ((EUID == 0)); then
                die "Do not run restore as root. Run it as your user."
            fi
            retention_apply_defaults
            restore_dotfiles "${CLI_ARGS[0]:-}"
            ;;
        uninstall)
            cli_require_no_args
            if ((EUID == 0)); then
                die "Do not run uninstall as root. Run it as your user."
            fi
            uninstall_dotfiles
            ;;
        theme)
            theme_command "${CLI_ARGS[@]}"
            ;;
        update)
            cli_require_no_args
            update_command
            ;;
        profile)
            profile_command "${CLI_ARGS[@]}"
            ;;
        prune)
            retention_apply_defaults
            prune_command "${CLI_ARGS[@]}"
            ;;
        *)
            die "unknown command: $CLI_COMMAND"
            ;;
    esac
}

main() {
    cli_parse_args "$@"
    cli_dispatch
}
