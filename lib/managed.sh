#!/usr/bin/env bash
# Managed path discovery and ownership helpers for Nocturne.

if [[ -n ${NOCTURNE_MANAGED_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_MANAGED_LOADED=1

DOTFILES_PACKAGES=()
MANAGED_RELS=()
MANAGED_SOURCES=()
EXTRA_MANAGED_RELS=()
INTEGRATION_RELS=()

check_xdg_config_home() {
    local xdg=${XDG_CONFIG_HOME:-}
    if [[ -n $xdg ]]; then
        xdg=${xdg%/}
        if [[ $xdg != "$HOME/.config" ]]; then
            die "XDG_CONFIG_HOME is set to $xdg. Nocturne supports the default $HOME/.config only. Unset XDG_CONFIG_HOME or manage the configs manually."
        fi
    fi
}

append_managed_target() {
    local rel=$1 source=$2
    MANAGED_RELS+=("$rel")
    MANAGED_SOURCES+=("$source")
}

append_extra_managed_paths() {
    EXTRA_MANAGED_RELS=()
    local pair rel source
    for pair in \
        ".local/bin/nocturne:$NOCTURNE_ROOT/cli/bin/nocturne" \
        ".local/share/bash-completion/completions/nocturne:$NOCTURNE_ROOT/cli/completions/nocturne.bash" \
        ".local/share/zsh/site-functions/_nocturne:$NOCTURNE_ROOT/cli/completions/_nocturne" \
        ".local/share/fish/completions/nocturne.fish:$NOCTURNE_ROOT/cli/completions/nocturne.fish"; do
        rel=${pair%%:*}
        source=${pair#*:}
        [[ -e $source ]] || continue
        append_managed_target "$rel" "$source"
        EXTRA_MANAGED_RELS+=("$rel")
    done
}

append_integration_paths() {
    INTEGRATION_RELS=()
    local file="$NOCTURNE_ROOT/data/integration/links.tsv"
    local component rel source
    [[ -r $file ]] || die "Integration map not found: $file"
    while IFS=$'\t' read -r component rel source || [[ -n ${component:-} ]]; do
        [[ -z ${component:-} || $component == \#* ]] && continue
        rel=${rel%$'\r'}
        source=${source%$'\r'}
        array_contains "$component" "${DOTFILES_PACKAGES[@]:-}" || continue
        [[ -e $NOCTURNE_ROOT/$source ]] || die "Missing integration asset: $NOCTURNE_ROOT/$source"
        append_managed_target "$rel" "$NOCTURNE_ROOT/$source"
        EXTRA_MANAGED_RELS+=("$rel")
        INTEGRATION_RELS+=("$rel")
    done <"$file"
}

load_managed_paths() {
    MANAGED_RELS=()
    MANAGED_SOURCES=()
    EXTRA_MANAGED_RELS=()
    INTEGRATION_RELS=()
    local pkg path rel
    for pkg in "${DOTFILES_PACKAGES[@]}"; do
        if [[ ! -d "$NOCTURNE_ROOT/stow/$pkg" ]]; then
            die "Missing package directory: $NOCTURNE_ROOT/stow/$pkg"
        fi
        while IFS= read -r -d '' path; do
            rel=${path#"$NOCTURNE_ROOT/stow/$pkg/"}
            append_managed_target "$rel" "$path"
        done < <(find "$NOCTURNE_ROOT/stow/$pkg" -type f -print0 | LC_ALL=C sort -z)
    done
    append_extra_managed_paths
    append_integration_paths
    if ((${#MANAGED_RELS[@]} == 0)); then
        die "No files found in the dotfile components."
    fi
}

managed_source_for() {
    local rel=$1 i
    for ((i = 0; i < ${#MANAGED_RELS[@]}; i++)); do
        if [[ ${MANAGED_RELS[$i]} == "$rel" ]]; then
            printf '%s\n' "${MANAGED_SOURCES[$i]}"
            return 0
        fi
    done
    return 1
}

is_extra_managed_rel() {
    array_contains "$1" "${EXTRA_MANAGED_RELS[@]:-}"
}

is_owned_link() {
    local target=$1 source=$2 resolved source_real
    [[ -L $target ]] || return 1
    resolved=$(readlink -f -- "$target" 2>/dev/null) || return 1
    source_real=$(readlink -f -- "$source" 2>/dev/null) || return 1
    [[ $resolved == "$source_real" ]]
}

is_link_to_dir() {
    local link=$1 dir=$2 resolved dir_real
    [[ -L $link ]] || return 1
    resolved=$(readlink -f -- "$link" 2>/dev/null) || return 1
    dir_real=$(readlink -f -- "$dir" 2>/dev/null) || return 1
    [[ $resolved == "$dir_real" ]]
}

validate_rel_path() {
    local rel=$1
    [[ -n $rel ]] || return 1
    [[ $rel != /* ]] || return 1
    case "/$rel/" in
        */../*|*/./*) return 1 ;;
    esac
    return 0
}
