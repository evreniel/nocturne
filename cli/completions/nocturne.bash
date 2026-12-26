# Bash completion for the nocturne CLI.

_nocturne_profiles() {
    local file="${HOME}/.config/nocturne/install.conf"
    [[ -r $file ]] || return 0
    sed -n 's/^\[profile \([^]]*\)\]$/\1/p' "$file"
}

_nocturne_snapshots() {
    local dir="${XDG_STATE_HOME:-$HOME/.local/state}/nocturne/backups"
    [[ -d $dir ]] || return 0
    find "$dir" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' 2>/dev/null
}

_nocturne_complete_words() {
    mapfile -t COMPREPLY < <(compgen -W "$1" -- "$cur")
}

_nocturne_completions() {
    local cur="${COMP_WORDS[COMP_CWORD]}"
    local commands="setup doctor restore uninstall theme update catalog profile prune help"
    local options="--dry-run --skip-packages --wizard --no-wizard --packages --groups --components --aur-helper --profile --save-profile --backup-retention -h --help"
    local themes="nocturne-crimson nocturne-monochrome"
    local modes="dark light auto"

    if ((COMP_CWORD == 1)); then
        if [[ $cur == -* ]]; then
            _nocturne_complete_words "$options"
        else
            _nocturne_complete_words "$commands"
        fi
        return 0
    fi
    if [[ $cur == -* ]]; then
        _nocturne_complete_words "$options"
        return 0
    fi

    local cmd="${COMP_WORDS[1]}"
    if ((COMP_CWORD == 2)); then
        case "$cmd" in
            theme) _nocturne_complete_words "show list preview set mode help" ;;
            profile) _nocturne_complete_words "list show delete" ;;
            restore) _nocturne_complete_words "$(_nocturne_snapshots)" ;;
            catalog)
                _nocturne_complete_words "containers editors dev-environment cli-quality browser-media gaming terminals security-recon web-pentest password-crypto reverse-engineering blue-team wireless-rf virtualization privacy-browsers creative-media productivity communication system-utilities extra-fonts gaming-extras"
                ;;
        esac
        return 0
    fi

    local sub="${COMP_WORDS[2]}"
    case "$cmd" in
        theme)
            case "$sub" in
                set|preview)
                    if ((COMP_CWORD == 3)); then
                        _nocturne_complete_words "$themes"
                    elif ((COMP_CWORD == 4)); then
                        _nocturne_complete_words "$modes"
                    fi
                    ;;
                mode)
                    if ((COMP_CWORD == 3)); then
                        _nocturne_complete_words "$modes"
                    fi
                    ;;
            esac
            ;;
        profile)
            case "$sub" in
                show|delete)
                    if ((COMP_CWORD == 3)); then
                        _nocturne_complete_words "$(_nocturne_profiles)"
                    fi
                    ;;
            esac
            ;;
        prune)
            if ((COMP_CWORD == 3)); then
                _nocturne_complete_words "5 10 20"
            fi
            ;;
    esac
}

complete -F _nocturne_completions nocturne
