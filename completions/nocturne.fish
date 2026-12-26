# Fish completion for the nocturne CLI.

function __nocturne_profiles
    set -l file "$HOME/.config/nocturne/install.conf"
    test -r "$file"; or return
    string replace -rf '^\[profile ([^]]+)\]$' '$1' <"$file"
end

function __nocturne_snapshots
    set -l dir "$HOME/.local/state/nocturne/backups"
    if set -q XDG_STATE_HOME; and test -n "$XDG_STATE_HOME"
        set dir "$XDG_STATE_HOME/nocturne/backups"
    end
    test -d "$dir"; or return
    for snap in $dir/*
        test -d "$snap"; and basename "$snap"
    end
end

function __nocturne_at_depth
    test (count (commandline -opc)) -eq $argv[1]
end

function __nocturne_no_subcommand
    set -l tokens (commandline -opc)
    test (count $tokens) -eq 1
end

function __nocturne_theme_profile
    __nocturne_using theme set; or __nocturne_using theme preview
end

function __nocturne_using
    set -l tokens (commandline -opc)
    set -l words $argv
    set -l needed (math (count $words) + 1)
    test (count $tokens) -ge $needed; or return 1
    for i in (seq (count $words))
        set -l token_index (math $i + 1)
        test "$tokens[$token_index]" = "$words[$i]"; or return 1
    end
    return 0
end

complete -c nocturne -f
complete -c nocturne -n __nocturne_no_subcommand -a "setup doctor restore uninstall theme update catalog profile prune help"
complete -c nocturne -s h -l help -d "Show help"
complete -c nocturne -l dry-run -d "Print planned changes without applying them"
complete -c nocturne -l skip-packages -d "Skip package installation for setup"
complete -c nocturne -l wizard -d "Force the interactive wizard"
complete -c nocturne -l no-wizard -d "Disable the interactive wizard"
complete -c nocturne -l packages -r -d "Comma-separated catalog packages"
complete -c nocturne -l groups -r -d "Comma-separated catalog groups"
complete -c nocturne -l components -r -d "Component IDs or core/all/none"
complete -c nocturne -l aur-helper -r -a "paru yay" -d "AUR helper"
complete -c nocturne -l profile -r -a "(__nocturne_profiles)" -d "Load an install profile"
complete -c nocturne -l save-profile -r -d "Save the selection as a profile"
complete -c nocturne -l backup-retention -r -d "Number of backup snapshots to keep"
complete -c nocturne -n "__nocturne_using theme; and __nocturne_at_depth 2" -a "show list preview set mode help"
complete -c nocturne -n "__nocturne_using profile; and __nocturne_at_depth 2" -a "list show delete"
complete -c nocturne -n "__nocturne_theme_profile; and __nocturne_at_depth 3" -a "nocturne-crimson nocturne-monochrome"
complete -c nocturne -n "__nocturne_using theme mode; and __nocturne_at_depth 3" -a "dark light auto"
complete -c nocturne -n "__nocturne_using theme set; and __nocturne_at_depth 4" -a "dark light auto"
complete -c nocturne -n "__nocturne_using profile show; or __nocturne_using profile delete; and __nocturne_at_depth 3" -a "(__nocturne_profiles)"
complete -c nocturne -n "__nocturne_using restore; and __nocturne_at_depth 2" -a "(__nocturne_snapshots)"
