#!/usr/bin/env bash
# Dotfile linking, backup, restore, and uninstall logic for Nocturne.

if [[ -n ${NOCTURNE_DOTFILES_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_DOTFILES_LOADED=1

DOTFILES_PACKAGES=(niri noctalia alacritty)
MANAGED_RELS=()
MANAGED_SOURCES=()
PENDING_RELS=()
PENDING_KINDS=()
PENDING_EXTRAS=()
RESTORE_RELS=()
RESTORE_KINDS=()
RESTORE_EXTRAS=()
SNAPSHOT_DIR=""
REMOVED_COUNT=0

check_xdg_config_home() {
    local xdg=${XDG_CONFIG_HOME:-}
    if [[ -n $xdg ]]; then
        xdg=${xdg%/}
        if [[ $xdg != "$HOME/.config" ]]; then
            die "XDG_CONFIG_HOME is set to $xdg. Nocturne supports the default $HOME/.config only. Unset XDG_CONFIG_HOME or manage the configs manually."
        fi
    fi
}

load_managed_paths() {
    MANAGED_RELS=()
    MANAGED_SOURCES=()
    local pkg path rel
    for pkg in "${DOTFILES_PACKAGES[@]}"; do
        if [[ ! -d "$NOCTURNE_ROOT/$pkg" ]]; then
            die "Missing package directory: $NOCTURNE_ROOT/$pkg"
        fi
        while IFS= read -r -d '' path; do
            rel=${path#"$NOCTURNE_ROOT/$pkg/"}
            MANAGED_RELS+=("$rel")
            MANAGED_SOURCES+=("$path")
        done < <(find "$NOCTURNE_ROOT/$pkg" -type f -print0 | LC_ALL=C sort -z)
    done
    if ((${#MANAGED_RELS[@]} == 0)); then
        die "No files found in the dotfile packages."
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

pending_contains() {
    local needle=$1 item
    for item in "${PENDING_RELS[@]}"; do
        [[ $item == "$needle" ]] && return 0
    done
    return 1
}

pending_add() {
    PENDING_RELS+=("$1")
    PENDING_KINDS+=("$2")
    PENDING_EXTRAS+=("${3:--}")
}

pending_reset() {
    PENDING_RELS=()
    PENDING_KINDS=()
    PENDING_EXTRAS=()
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

scan_setup_conflicts() {
    pending_reset
    local rel target parent_rel prefix ancestor segment skip_leaf
    local -a parts

    for rel in "${MANAGED_RELS[@]}"; do
        target="$HOME/$rel"
        parent_rel=${rel%/*}
        prefix=""
        skip_leaf=0
        IFS='/' read -r -a parts <<<"$parent_rel"

        for segment in "${parts[@]}"; do
            if [[ -z $prefix ]]; then
                prefix=$segment
            else
                prefix="$prefix/$segment"
            fi
            ancestor="$HOME/$prefix"

            if [[ $prefix == ".config" ]]; then
                if [[ -L $ancestor ]]; then
                    die "$HOME/.config is a symlink. Move it to a real directory or unset XDG_CONFIG_HOME before running Nocturne."
                elif [[ -e $ancestor && ! -d $ancestor ]]; then
                    die "$HOME/.config exists but is not a directory."
                elif [[ ! -e $ancestor ]]; then
                    break
                fi
                continue
            fi

            if pending_contains "$prefix"; then
                skip_leaf=1
                break
            fi

            if [[ -L $ancestor ]]; then
                pending_add "$prefix" symlink "$(readlink -- "$ancestor" 2>/dev/null || true)"
                skip_leaf=1
                break
            elif [[ -d $ancestor ]]; then
                continue
            elif [[ -e $ancestor ]]; then
                pending_add "$prefix" file "-"
                skip_leaf=1
                break
            else
                break
            fi
        done

        ((skip_leaf)) && continue

        if [[ -L $target ]]; then
            if is_owned_link "$target" "$(managed_source_for "$rel")"; then
                continue
            fi
            pending_add "$rel" symlink "$(readlink -- "$target" 2>/dev/null || true)"
        elif [[ -d $target ]]; then
            pending_add "$rel" dir "-"
        elif [[ -e $target ]]; then
            pending_add "$rel" file "-"
        fi
    done
}

check_target_writability() {
    local rel path parent check moved_count=${#PENDING_RELS[@]}

    if [[ ! -w $HOME ]]; then
        die "$HOME is not writable."
    fi
    if [[ -e $HOME/.config || -L $HOME/.config ]]; then
        if [[ -L $HOME/.config || ! -d $HOME/.config ]]; then
            die "$HOME/.config must be a real directory."
        fi
        if [[ ! -w $HOME/.config ]]; then
            die "$HOME/.config is not writable."
        fi
    fi

    if ((moved_count > 0)); then
        for rel in "${PENDING_RELS[@]}"; do
            path="$HOME/$rel"
            parent=$(dirname -- "$path")
            if [[ ! -w $parent ]]; then
                die "Cannot move $path: parent directory is not writable."
            fi
        done
    fi

    for rel in "${MANAGED_RELS[@]}"; do
        path="$HOME/$rel"
        parent=$(dirname -- "$path")
        if [[ -d $parent && ! -L $parent && ! -w $parent ]]; then
            die "Cannot create link $path: parent directory is not writable."
        fi
    done

    if ((moved_count > 0)); then
        check=$BACKUP_ROOT
        while [[ ! -e $check && $check != "/" && $check != "." ]]; do
            check=$(dirname -- "$check")
        done
        if [[ ! -w $check ]]; then
            die "Backup location is not writable: $check"
        fi
    fi
}

next_snapshot_path() {
    local suffix=${1:-}
    local stamp base candidate n=1
    stamp=$(date +%Y%m%d-%H%M%S)
    base="$BACKUP_ROOT/${stamp}${suffix}"
    candidate=$base
    while [[ -e $candidate || -L $candidate ]]; do
        candidate="${base}-${n}"
        n=$((n + 1))
    done
    printf '%s\n' "$candidate"
}

write_pending_manifest() {
    local snap=$1 i
    mkdir -p -- "$snap" || return 1
    {
        for ((i = 0; i < ${#PENDING_RELS[@]}; i++)); do
            printf '%s\t%s\t%s\n' "${PENDING_KINDS[$i]}" "${PENDING_RELS[$i]}" "${PENDING_EXTRAS[$i]}"
        done
    } >"$snap/manifest.tsv"
}

move_pending_entries_back() {
    local snap=$1 limit=$2
    local i rel dest parent
    for ((i = limit - 1; i >= 0; i--)); do
        rel=${PENDING_RELS[$i]}
        dest="$HOME/$rel"
        if [[ -e $snap/$rel || -L $snap/$rel ]]; then
            parent=$(dirname -- "$dest")
            mkdir -p -- "$parent" || return 1
            mv -- "$snap/$rel" "$dest" || return 1
        fi
    done
    return 0
}

move_pending_entries() {
    local snap=$1 i rel source dest moved=0
    for ((i = 0; i < ${#PENDING_RELS[@]}; i++)); do
        rel=${PENDING_RELS[$i]}
        source="$HOME/$rel"
        dest="$snap/$rel"
        mkdir -p -- "$(dirname -- "$dest")" || {
            move_pending_entries_back "$snap" "$moved" || true
            return 1
        }
        if ! mv -- "$source" "$dest"; then
            move_pending_entries_back "$snap" "$moved" || true
            return 1
        fi
        moved=$((moved + 1))
    done
    return 0
}

backup_pending_conflicts() {
    local snap
    snap=$(next_snapshot_path "") || return 1
    if ! write_pending_manifest "$snap"; then
        rm -rf -- "$snap"
        return 1
    fi
    if ! move_pending_entries "$snap"; then
        rm -rf -- "$snap"
        return 1
    fi
    printf '%s\n' "$snap"
}

ensure_parent_dirs() {
    local rel parent
    for rel in "${MANAGED_RELS[@]}"; do
        parent=$(dirname -- "$HOME/$rel")
        if ((DRY_RUN)); then
            printf '  [dry-run] mkdir -p %s\n' "$parent"
        else
            mkdir -p -- "$parent" || return 1
        fi
    done
    return 0
}

stow_apply() {
    if ((DRY_RUN)); then
        info "[dry-run] stow --no-folding -t $HOME -R ${DOTFILES_PACKAGES[*]}"
        return 0
    fi
    (cd "$NOCTURNE_ROOT" && stow --no-folding -t "$HOME" -R "${DOTFILES_PACKAGES[@]}")
}

verify_managed_links() {
    local rel target source
    for rel in "${MANAGED_RELS[@]}"; do
        target="$HOME/$rel"
        source=$(managed_source_for "$rel")
        if ! is_owned_link "$target" "$source"; then
            err "Expected symlink is missing or wrong: $target"
            return 1
        fi
    done
    return 0
}

validate_installed_configs() {
    local output failed=0
    local niri_config="$HOME/.config/niri/config.kdl"
    local noctalia_config="$HOME/.config/noctalia/config.toml"

    if command -v niri >/dev/null 2>&1; then
        if output=$(niri validate -c "$niri_config" 2>&1); then
            ok "niri config is valid."
        else
            err "niri validate failed:"
            printf '%s\n' "$output" >&2
            failed=1
        fi
    else
        warn "niri not found; skipping config validation."
    fi

    if command -v noctalia >/dev/null 2>&1; then
        if output=$(noctalia config validate "$noctalia_config" 2>&1); then
            ok "noctalia config is valid."
        else
            err "noctalia config validation failed:"
            printf '%s\n' "$output" >&2
            failed=1
        fi
    else
        warn "noctalia not found; skipping config validation."
    fi

    return "$failed"
}

remove_owned_links() {
    local verbose=${1:-0}
    local rel target pkg dir_target source_dir
    REMOVED_COUNT=0

    for rel in "${MANAGED_RELS[@]}"; do
        target="$HOME/$rel"
        if is_owned_link "$target" "$(managed_source_for "$rel")"; then
            if ((DRY_RUN)); then
                ((verbose)) && info "[dry-run] remove $target"
            else
                rm -- "$target" || return 1
            fi
            REMOVED_COUNT=$((REMOVED_COUNT + 1))
        fi
    done

    for pkg in "${DOTFILES_PACKAGES[@]}"; do
        dir_target="$HOME/.config/$pkg"
        source_dir="$NOCTURNE_ROOT/$pkg/.config/$pkg"
        if is_link_to_dir "$dir_target" "$source_dir"; then
            if ((DRY_RUN)); then
                ((verbose)) && info "[dry-run] remove $dir_target"
            else
                rm -- "$dir_target" || return 1
            fi
            REMOVED_COUNT=$((REMOVED_COUNT + 1))
        fi
    done
    return 0
}

prune_empty_dirs() {
    local rel parent
    for rel in "${MANAGED_RELS[@]}"; do
        parent=${rel%/*}
        while [[ $parent == .config/* ]]; do
            rmdir --ignore-fail-on-non-empty -- "$HOME/$parent" 2>/dev/null || break
            parent=${parent%/*}
        done
    done
}

rollback_setup() {
    local snap=${1:-}
    info "Rolling back changes..."
    if ! remove_owned_links 0; then
        err "Could not remove installed links during rollback."
    fi
    prune_empty_dirs
    if [[ -n $snap && -d $snap ]]; then
        if move_pending_entries_back "$snap" "${#PENDING_RELS[@]}"; then
            rm -rf -- "$snap"
            info "Previous configs restored from backup."
        else
            err "Could not restore every backup entry. Backup kept at $snap"
        fi
    fi
}

print_conflict_summary() {
    local i rel kind extra
    for ((i = 0; i < ${#PENDING_RELS[@]}; i++)); do
        rel=${PENDING_RELS[$i]}
        kind=${PENDING_KINDS[$i]}
        extra=${PENDING_EXTRAS[$i]}
        if [[ $kind == symlink ]]; then
            info "conflict: $HOME/$rel (symlink -> $extra)"
        elif [[ $kind == dir ]]; then
            info "conflict: $HOME/$rel (directory)"
        else
            info "conflict: $HOME/$rel"
        fi
    done
}

print_next_steps() {
    info "Configs linked into $HOME/.config."
    if [[ -n ${NIRI_SOCKET:-} ]]; then
        info "Inside a Niri session: Noctalia hot reloads. Restart the session for startup or Niri config changes."
    elif [[ -n ${WAYLAND_DISPLAY:-} ]]; then
        info "Log out of the current session, choose Niri, and log in."
    elif command -v uwsm >/dev/null 2>&1; then
        info "Start Niri from a TTY with: uwsm start niri-session"
    else
        info "Start Niri from a TTY with: niri-session"
    fi
}

setup_dotfiles() {
    section "Dotfiles"
    check_xdg_config_home
    load_managed_paths
    scan_setup_conflicts
    check_target_writability

    if ((${#PENDING_RELS[@]} > 0)); then
        info "Existing configs to back up before linking:"
        print_conflict_summary
    else
        info "No conflicting files found."
    fi

    if ((DRY_RUN)); then
        if ((${#PENDING_RELS[@]} > 0)); then
            printf '  [dry-run] backup snapshot under %s\n' "$BACKUP_ROOT/<timestamp>"
        fi
        ensure_parent_dirs
        stow_apply
        info "[dry-run] validate installed configs with niri and noctalia"
        return 0
    fi

    if ! command -v stow >/dev/null 2>&1; then
        die "GNU Stow is required to install the dotfiles."
    fi

    SNAPSHOT_DIR=""
    if ((${#PENDING_RELS[@]} > 0)); then
        if ! SNAPSHOT_DIR=$(backup_pending_conflicts); then
            SNAPSHOT_DIR=""
            die "Could not back up existing configs. Nothing was linked."
        fi
        ok "Backed up existing configs to $SNAPSHOT_DIR"
    fi

    if ! ensure_parent_dirs; then
        rollback_setup "$SNAPSHOT_DIR"
        die "Could not create config directories."
    fi

    if ! stow_apply; then
        rollback_setup "$SNAPSHOT_DIR"
        die "stow failed. Previous configs were restored."
    fi

    if ! verify_managed_links; then
        rollback_setup "$SNAPSHOT_DIR"
        die "stow did not create the expected symlinks. Previous configs were restored."
    fi

    if ! validate_installed_configs; then
        rollback_setup "$SNAPSHOT_DIR"
        die "Config validation failed. Previous configs were restored."
    fi

    ok "Dotfiles installed."
    print_next_steps
}

uninstall_dotfiles() {
    section "Uninstall"
    check_xdg_config_home
    load_managed_paths

    if ((DRY_RUN)); then
        info "[dry-run] remove Nocturne symlinks from $HOME/.config"
        remove_owned_links 1
        return 0
    fi

    if ! remove_owned_links 0; then
        die "Could not remove some symlinks."
    fi

    if ((REMOVED_COUNT == 0)); then
        info "No Nocturne symlinks found."
    else
        prune_empty_dirs
        ok "Removed $REMOVED_COUNT Nocturne symlink(s)."
    fi
    info "User files and backups in $BACKUP_ROOT were left untouched."
}

resolve_snapshot() {
    local requested=${1:-}
    local candidate latest="" dir base
    if [[ -n $requested ]]; then
        if [[ -d $requested && -f $requested/manifest.tsv ]]; then
            printf '%s\n' "$requested"
            return 0
        fi
        candidate="$BACKUP_ROOT/$requested"
        if [[ -d $candidate && -f $candidate/manifest.tsv ]]; then
            printf '%s\n' "$candidate"
            return 0
        fi
        die "Backup snapshot not found: $requested"
    fi

    if [[ -d $BACKUP_ROOT ]]; then
        while IFS= read -r dir; do
            [[ -f $dir/manifest.tsv ]] || continue
            base=${dir##*/}
            [[ $base == *-pre-restore ]] && continue
            latest=$dir
        done < <(find "$BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d | LC_ALL=C sort)
    fi
    if [[ -z $latest ]]; then
        die "No backup snapshots found in $BACKUP_ROOT."
    fi
    printf '%s\n' "$latest"
}

load_restore_snapshot() {
    local snap=$1 manifest="$1/manifest.tsv"
    local kind rel extra
    RESTORE_RELS=()
    RESTORE_KINDS=()
    RESTORE_EXTRAS=()

    while IFS=$'\t' read -r kind rel extra || [[ -n ${kind:-} ]]; do
        [[ -z ${kind:-} ]] && continue
        case "$kind" in
            file|dir|symlink) ;;
            *) die "Invalid entry type in manifest: $kind" ;;
        esac
        if ! validate_rel_path "$rel"; then
            die "Invalid path in manifest: $rel"
        fi
        if [[ ! -e $snap/$rel && ! -L $snap/$rel ]]; then
            die "Snapshot is missing an entry listed in its manifest: $snap/$rel"
        fi
        RESTORE_RELS+=("$rel")
        RESTORE_KINDS+=("$kind")
        RESTORE_EXTRAS+=("${extra:--}")
    done <"$manifest"

    if ((${#RESTORE_RELS[@]} == 0)); then
        die "Snapshot manifest is empty: $manifest"
    fi
}

contains_in_restore() {
    local needle=$1 item
    for item in "${RESTORE_RELS[@]}"; do
        [[ $item == "$needle" ]] && return 0
    done
    return 1
}

scan_restore_displacements() {
    pending_reset
    local rel target prefix ancestor segment skip_leaf
    local -a parts

    for rel in "${RESTORE_RELS[@]}"; do
        target="$HOME/$rel"
        prefix=""
        skip_leaf=0
        IFS='/' read -r -a parts <<<"${rel%/*}"

        for segment in "${parts[@]}"; do
            if [[ -z $prefix ]]; then
                prefix=$segment
            else
                prefix="$prefix/$segment"
            fi
            ancestor="$HOME/$prefix"

            if [[ $prefix == ".config" ]]; then
                if [[ -L $ancestor || ( -e $ancestor && ! -d $ancestor ) ]]; then
                    die "$HOME/.config is not a real directory. Fix it before restoring."
                elif [[ ! -e $ancestor ]]; then
                    break
                fi
                continue
            fi

            if pending_contains "$prefix"; then
                skip_leaf=1
                break
            fi

            if [[ -L $ancestor ]]; then
                pending_add "$prefix" symlink "$(readlink -- "$ancestor" 2>/dev/null || true)"
                skip_leaf=1
                break
            elif [[ -d $ancestor ]]; then
                continue
            elif [[ -e $ancestor ]]; then
                pending_add "$prefix" file "-"
                skip_leaf=1
                break
            else
                break
            fi
        done

        ((skip_leaf)) && continue

        if [[ -L $target ]]; then
            pending_add "$rel" symlink "$(readlink -- "$target" 2>/dev/null || true)"
        elif [[ -d $target ]]; then
            pending_add "$rel" dir "-"
        elif [[ -e $target ]]; then
            pending_add "$rel" file "-"
        fi
    done
}

restore_dotfiles() {
    local requested=${1:-}
    section "Restore"
    check_xdg_config_home
    load_managed_paths

    local snap
    snap=$(resolve_snapshot "$requested")
    load_restore_snapshot "$snap"

    info "Snapshot: $snap"
    local i rel target
    if ((DRY_RUN)); then
        for ((i = 0; i < ${#RESTORE_RELS[@]}; i++)); do
            rel=${RESTORE_RELS[$i]}
            target="$HOME/$rel"
            if [[ -L $target ]] && is_owned_link "$target" "$(managed_source_for "$rel")"; then
                info "[dry-run] replace managed link $target with snapshot/$rel"
            elif [[ -e $target || -L $target ]]; then
                info "[dry-run] back up current $target, then restore snapshot/$rel"
            else
                info "[dry-run] restore snapshot/$rel -> $target"
            fi
        done
        return 0
    fi

    if [[ ! -w $HOME ]]; then
        die "$HOME is not writable. Fix permissions and rerun restore."
    fi
    if [[ -L $HOME/.config || ( -e $HOME/.config && ! -d $HOME/.config ) || ( -d $HOME/.config && ! -w $HOME/.config ) ]]; then
        die "$HOME/.config must be a writable real directory. Fix it before restoring."
    fi

    if ! remove_owned_links 0; then
        die "Could not remove current Nocturne symlinks."
    fi
    local had_links=$REMOVED_COUNT
    prune_empty_dirs

    scan_restore_displacements
    check_target_writability

    local pre_snap=""
    if ((${#PENDING_RELS[@]} > 0)); then
        info "Current files at restore targets will be preserved:"
        print_conflict_summary
        pre_snap=$(next_snapshot_path "-pre-restore") || die "Could not prepare a pre-restore backup."
        if ! write_pending_manifest "$pre_snap"; then
            rm -rf -- "$pre_snap"
            die "Could not write the pre-restore manifest."
        fi
        if ! move_pending_entries "$pre_snap"; then
            rm -rf -- "$pre_snap"
            die "Could not move current files into the pre-restore backup."
        fi
        ok "Current files backed up to $pre_snap"
    fi

    local copied=0
    local source dest
    for ((i = 0; i < ${#RESTORE_RELS[@]}; i++)); do
        rel=${RESTORE_RELS[$i]}
        source="$snap/$rel"
        dest="$HOME/$rel"
        mkdir -p -- "$(dirname -- "$dest")" || break
        if ! cp -a -- "$source" "$dest"; then
            break
        fi
        copied=$((copied + 1))
    done

    if ((copied != ${#RESTORE_RELS[@]})); then
        err "Restore failed after $copied of ${#RESTORE_RELS[@]} entries. Rolling back."
        local j removed_target
        for ((j = copied - 1; j >= 0; j--)); do
            removed_target="$HOME/${RESTORE_RELS[$j]}"
            rm -rf -- "$removed_target"
        done
        prune_empty_dirs
        if [[ -n $pre_snap ]]; then
            if move_pending_entries_back "$pre_snap" "${#PENDING_RELS[@]}"; then
                rm -rf -- "$pre_snap"
                info "Current files restored from pre-restore backup."
            else
                err "Could not restore current files. Pre-restore backup kept at $pre_snap"
            fi
        fi
        if ((had_links > 0)) && (cd "$NOCTURNE_ROOT" && stow --no-folding -t "$HOME" -R "${DOTFILES_PACKAGES[@]}" >/dev/null 2>&1); then
            info "Nocturne symlinks restored."
        fi
        exit 1
    fi

    ok "Restored ${#RESTORE_RELS[@]} entry/entries from $snap"
    if [[ -n $pre_snap ]]; then
        info "Previous files at those paths are kept at $pre_snap"
    fi
}

doctor_dotfiles() {
    section "Dotfiles"
    local xdg=${XDG_CONFIG_HOME:-}
    if [[ -n $xdg && ${xdg%/} != "$HOME/.config" ]]; then
        warn "XDG_CONFIG_HOME is set to ${xdg%/}; Nocturne supports $HOME/.config only."
        return 0
    fi

    load_managed_paths
    scan_setup_conflicts

    local rel target
    for rel in "${MANAGED_RELS[@]}"; do
        target="$HOME/$rel"
        if is_owned_link "$target" "$(managed_source_for "$rel")"; then
            ok "linked $rel"
        elif [[ -e $target || -L $target ]]; then
            info "not linked by this clone: $rel"
        else
            info "not installed: $rel"
        fi
    done

    if ((${#PENDING_RELS[@]} > 0)); then
        info "Conflicts found (setup would back them up):"
        print_conflict_summary
    else
        ok "No conflicting paths."
    fi

    if [[ -d $BACKUP_ROOT ]]; then
        local count=0 latest="" dir base
        while IFS= read -r dir; do
            [[ -f $dir/manifest.tsv ]] || continue
            base=${dir##*/}
            [[ $base == *-pre-restore ]] && continue
            count=$((count + 1))
            latest=$dir
        done < <(find "$BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d | LC_ALL=C sort)
        if ((count > 0)); then
            info "Backups: $count snapshot(s), latest $latest"
        else
            info "No backups yet."
        fi
    else
        info "No backups yet."
    fi
}
