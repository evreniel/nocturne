# Nocturne: Zsh starter configuration.
# Stow manages this file. Existing files are backed up by ./install.sh.

# Managed PATH for the nocturne CLI; idempotent.
case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) path=("$HOME/.local/bin" $path); export PATH ;;
esac

HISTFILE="${HISTFILE:-$HOME/.zsh_history}"
HISTSIZE=10000
SAVEHIST=20000
setopt append_history hist_ignore_all_dups share_history

autoload -Uz compinit
compinit -u
zstyle ':completion:*' menu select

if [[ -o interactive ]]; then
    if (( $+commands[starship] )); then
        eval "$(starship init zsh)"
    fi
    if (( $+commands[zoxide] )); then
        eval "$(zoxide init zsh)"
    fi
    if (( $+commands[fzf] )); then
        if fzf --zsh >/dev/null 2>&1; then
            source <(fzf --zsh)
        elif [[ -r /usr/share/fzf/completion.zsh ]]; then
            source /usr/share/fzf/completion.zsh
            if [[ -r /usr/share/fzf/key-bindings.zsh ]]; then
                source /usr/share/fzf/key-bindings.zsh
            fi
        fi
    fi
    alias ll='ls -lah'
    alias la='ls -A'
    alias ..='cd ..'
fi

if [[ -r $HOME/.zshrc.local ]]; then
    source "$HOME/.zshrc.local"
fi
