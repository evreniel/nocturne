# Nocturne: Fish configuration.
# Nocturne installs this file as a copy; existing files are backed up by ./install.sh.

# Managed PATH for the nocturne CLI; idempotent.
if not contains -- $HOME/.local/bin $PATH
    fish_add_path --global $HOME/.local/bin
end

# Fastfetch portrait runs on every interactive Fish startup.
function fish_greeting
    if command -q fastfetch
        fastfetch --key-padding-left 5
    end
end

if status is-interactive
    if command -q starship
        starship init fish | source
    end
    if command -q direnv
        direnv hook fish | source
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
    if command -q eza
        alias ls='eza --icons --group-directories-first -1'
    end
    alias ll='ls -lah'
    alias la='ls -A'
    alias ..='cd ..'

    # Git abbreviations.
    abbr lg 'lazygit'
    abbr gd 'git diff'
    abbr ga 'git add .'
    abbr gc 'git commit -am'
    abbr gl 'git log'
    abbr gs 'git status'
    abbr gst 'git stash'
    abbr gsp 'git stash pop'
    abbr gp 'git push'
    abbr gpl 'git pull'
    abbr gsw 'git switch'
    abbr gsm 'git switch main'
    abbr gb 'git branch'
    abbr gbd 'git branch -d'
    abbr gco 'git checkout'
    abbr gsh 'git show'
end

if test -r $HOME/.config/fish/config.local.fish
    source $HOME/.config/fish/config.local.fish
end
