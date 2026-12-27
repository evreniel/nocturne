#!/usr/bin/env bash
# Install generated GTK and Thunar theme files with rollback.

if [[ -n ${NOCTURNE_GTK_THEME_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_GTK_THEME_LOADED=1

gtk_theme_install() {
    local rel target dir source tmp stage rb had i
    local -a applied=()
    if ((DRY_RUN)); then
        info "[dry-run] install GTK and Thunar theme files under $HOME/.config/gtk-3.0 and gtk-4.0"
        return 0
    fi
    [[ -f $THEME_GTK_FILE && ! -L $THEME_GTK_FILE ]] || {
        err "Generated GTK theme file is missing: $THEME_GTK_FILE"; return 1;
    }
    [[ -f $THEME_THUNAR_FILE && ! -L $THEME_THUNAR_FILE ]] || {
        err "Generated Thunar theme file is missing: $THEME_THUNAR_FILE"; return 1;
    }
    if ! gtk_theme_backup_existing; then
        gtk_theme_discard_backup
        return 1
    fi
    mkdir -p -- "$STATE_DIR" || { gtk_theme_discard_backup; return 1; }
    stage=$(mktemp -d -- "$STATE_DIR/.gtk-stage.XXXXXX") || { gtk_theme_discard_backup; return 1; }
    rb=$(mktemp -d -- "$STATE_DIR/.gtk-rollback.XXXXXX") || { rm -rf -- "$stage"; gtk_theme_discard_backup; return 1; }
    if ! cp -- "$THEME_GTK_FILE" "$stage/gtk.css" || ! cp -- "$THEME_THUNAR_FILE" "$stage/thunar.css"; then
        rm -rf -- "$stage" "$rb"; gtk_theme_discard_backup; err "Could not stage GTK and Thunar theme files."; return 1
    fi
    for rel in "${GTK_THEME_RELS[@]}"; do
        target="$HOME/$rel"
        dir=${target%/*}
        source="$stage/${rel##*/}"
        if [[ -d $target && ! -L $target ]]; then
            err "GTK theme target is a directory: $target"
            break
        fi
        if ! mkdir -p -- "$dir" || ! mkdir -p -- "$rb/${rel%/*}"; then
            err "Could not prepare GTK theme directory: $dir"
            break
        fi
        had=0
        if [[ -e $target || -L $target ]]; then
            if ! mv -fT -- "$target" "$rb/$rel"; then
                err "Could not move existing GTK theme file: $target"
                break
            fi
            had=1
        fi
        if ! tmp=$(mktemp -- "$dir/.nocturne-gtk.XXXXXX") ||
            ! cp -- "$source" "$tmp" || ! chmod 644 -- "$tmp" || ! mv -fT -- "$tmp" "$target"; then
            rm -f -- "${tmp:-}"
            ((had)) && mv -fT -- "$rb/$rel" "$target" 2>/dev/null || true
            err "Could not install GTK theme file: $target"
            break
        fi
        applied+=("$rel")
    done
    if ((${#applied[@]} != ${#GTK_THEME_RELS[@]})); then
        for ((i = ${#applied[@]} - 1; i >= 0; i--)); do
            rel=${applied[$i]}
            rm -f -- "$HOME/$rel"
            if [[ -e $rb/$rel || -L $rb/$rel ]]; then
                mv -fT -- "$rb/$rel" "$HOME/$rel" 2>/dev/null || true
            fi
        done
        rm -rf -- "$stage" "$rb"
        gtk_theme_discard_backup
        err "GTK and Thunar theme files were not installed; previous files were restored."
        return 1
    fi
    rm -rf -- "$stage" "$rb"
    ok "GTK and Thunar theme files installed."
    return 0
}
