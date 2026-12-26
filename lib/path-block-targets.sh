#!/usr/bin/env bash
# PATH block target resolution and shell snippets.

if [[ -n ${NOCTURNE_PATH_BLOCK_TARGETS_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_PATH_BLOCK_TARGETS_LOADED=1

path_block_target_for() {
    case "$1" in
        bash) printf '%s\n' "$HOME/.bashrc" ;;
        zsh) printf '%s\n' "$HOME/.zshrc" ;;
        fish) printf '%s\n' "$HOME/.config/fish/conf.d/nocturne-path.fish" ;;
        *) return 1 ;;
    esac
}

path_block_selected_shells() {
    local id shells=() base
    for id in bash zsh fish; do
        selection_has_component "$id" && shells+=("$id")
    done
    if ((${#shells[@]} > 0)); then
        printf '%s\n' "${shells[@]}"
        return 0
    fi
    base=$(basename -- "${SHELL:-bash}")
    case "$base" in
        bash|zsh|fish) printf '%s\n' "$base" ;;
        *) printf 'bash\n' ;;
    esac
}

path_block_shell_targets() {
    local shell target
    while IFS= read -r shell; do
        target=$(path_block_target_for "$shell")
        printf '%s\t%s\n' "$shell" "$target"
    done < <(path_block_selected_shells | sort -u)
}

path_block_text() {
    case "$1" in
        fish)
            cat <<'EOF'
# >>> nocturne path >>>
contains -- $HOME/.local/bin $PATH; or fish_add_path --global $HOME/.local/bin
# <<< nocturne path <<<
EOF
            ;;
        *)
            cat <<'EOF'
# >>> nocturne path >>>
case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) export PATH="$HOME/.local/bin:$PATH" ;;
esac
# <<< nocturne path <<<
EOF
            ;;
    esac
}
