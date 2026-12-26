#!/usr/bin/env bash
# Remove owned symlinks from historical Nocturne layouts before setup.

if [[ -n ${NOCTURNE_LEGACY_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_LEGACY_LOADED=1

LEGACY_REMOVED=0

legacy_paths_match() {
    local link=$1 component=$2 rel=$3 actual candidate
    actual=$(readlink -m -- "$link" 2>/dev/null) || return 1
    for candidate in \
        "$NOCTURNE_ROOT/stow/$component/$rel" \
        "$NOCTURNE_ROOT/$component/$rel"; do
        if [[ $actual == "$(readlink -m -- "$candidate")" ]]; then
            return 0
        fi
    done
    return 1
}

legacy_remove_link() {
    local path=$1 component=$2 rel=$3
    [[ -L $path ]] || return 1
    legacy_paths_match "$path" "$component" "$rel" || return 1
    if ((DRY_RUN)); then
        info "[dry-run] remove legacy Nocturne link: $path"
    else
        rm -- "$path" || return 1
        info "Removed legacy Nocturne link: $path"
    fi
    LEGACY_REMOVED=$((LEGACY_REMOVED + 1))
    return 0
}

legacy_remove_cli() {
    local target="$HOME/.local/bin/nocturne" actual old
    [[ -L $target ]] || return 0
    actual=$(readlink -m -- "$target" 2>/dev/null) || return 0
    old=$(readlink -m -- "$NOCTURNE_ROOT/bin/nocturne")
    [[ $actual == "$old" ]] || return 0
    if ((DRY_RUN)); then
        info "[dry-run] remove legacy Nocturne link: $target"
    else
        rm -- "$target" || return 1
        info "Removed legacy Nocturne link: $target"
    fi
    LEGACY_REMOVED=$((LEGACY_REMOVED + 1))
    return 0
}

legacy_migrate() {
    LEGACY_REMOVED=0
    local file="$NOCTURNE_ROOT/data/integration/legacy.tsv"
    local line component rel prefix i removed index
    local -a split=() components=() rels=()
    [[ -r $file ]] || return 0

    while IFS= read -r line || [[ -n $line ]]; do
        line=${line%$'\r'}
        [[ -z $line || $line == \#* ]] && continue
        valid_tab_fields "$line" 2 ||
            { err "Malformed legacy map row: $line"; return 1; }
        IFS=$'\t' read -r component rel <<<"$line"
        if ! valid_name_token "$component" || ! validate_rel_path "$rel"; then
            err "Invalid legacy map entry: $component $rel"
            return 1
        fi
        components+=("$component")
        rels+=("$rel")
    done <"$file"

    for ((index = 0; index < ${#components[@]}; index++)); do
        component=${components[$index]}
        rel=${rels[$index]}
        removed=0
        if [[ ${rel%/*} == .config/* ]]; then
            if legacy_remove_link "$HOME/.config" "$component" ".config"; then
                continue
            fi
            IFS='/' read -r -a split <<<"${rel%/*}"
            prefix=".config"
            for ((i = 2; i <= ${#split[@]}; i++)); do
                prefix="$prefix/${split[$((i - 1))]}"
                if legacy_remove_link "$HOME/$prefix" "$component" "$prefix"; then
                    removed=1
                    break
                fi
            done
        fi
        ((removed)) && continue
        legacy_remove_link "$HOME/$rel" "$component" "$rel" || true
    done
    legacy_remove_cli || return 1
    return 0
}
