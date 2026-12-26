# Nocturne: Fish starter configuration.
# Stow manages this file. Existing files are backed up by ./install.sh.

# Managed PATH for the nocturne CLI; idempotent.
if not contains -- $HOME/.local/bin $PATH
    fish_add_path --global $HOME/.local/bin
end

set -g fish_greeting ""

if status is-interactive
    if command -q starship
        starship init fish | source
    end
    if command -q zoxide
        zoxide init fish | source
    end
    if command -q fzf
        if fzf --fish >/dev/null 2>&1
            fzf --fish | source
        else if test -r /usr/share/fzf/key-bindings.fish
            source /usr/share/fzf/key-bindings.fish
        end
    end
    alias ll='ls -lah'
    alias la='ls -A'
    alias ..='cd ..'
end

if test -r $HOME/.config/fish/config.local.fish
    source $HOME/.config/fish/config.local.fish
end
