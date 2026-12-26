# Nocturne: Bash starter configuration.
# shellcheck shell=bash
# Stow manages this file. Existing files are backed up by ./install.sh.

# Managed PATH for the nocturne CLI; idempotent.
case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) export PATH="$HOME/.local/bin:$PATH" ;;
esac

HISTSIZE=10000
HISTFILESIZE=20000
HISTCONTROL=ignoreboth
shopt -s histappend
shopt -s checkwinsize

if [[ -f /usr/share/bash-completion/bash_completion ]]; then
    # shellcheck source=/dev/null
    source /usr/share/bash-completion/bash_completion
fi

if [[ $- == *i* ]]; then
    if command -v starship >/dev/null 2>&1; then
        eval "$(starship init bash)"
    fi

    if command -v zoxide >/dev/null 2>&1; then
        eval "$(zoxide init bash)"
    fi

    if command -v fzf >/dev/null 2>&1; then
        if fzf --bash >/dev/null 2>&1; then
            eval "$(fzf --bash)"
        elif [[ -r /usr/share/fzf/completion.bash ]]; then
            # shellcheck source=/dev/null
            source /usr/share/fzf/completion.bash
            if [[ -r /usr/share/fzf/key-bindings.bash ]]; then
                # shellcheck source=/dev/null
                source /usr/share/fzf/key-bindings.bash
            fi
        fi
    fi

    alias ll='ls -lah'
    alias la='ls -A'
    alias ..='cd ..'
fi

if [[ -r $HOME/.bashrc.local ]]; then
    # shellcheck source=/dev/null
    source "$HOME/.bashrc.local"
fi
