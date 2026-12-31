#!/usr/bin/env bash
# Reconcile Noctalia state overrides against the shipped config.

if [[ -n ${NOCTURNE_NOCTALIA_STATE_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_NOCTALIA_STATE_LOADED=1

# shellcheck disable=SC2034 # Shared globals are consumed by other modules.
NOCTALIA_SHIPPED_CONFIG="$HOME/.config/nocturne/noctalia/config.toml"
NOCTALIA_STATE_SETTINGS="${NOCTALIA_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}}/noctalia/settings.toml"

noctalia_clear_state_overrides() {
    local config=$NOCTALIA_SHIPPED_CONFIG file=$NOCTALIA_STATE_SETTINGS target dir tmp
    ((DRY_RUN)) && return 0
    if [[ ! -f $config ]]; then
        warn "Shipped Noctalia config not found: $config"
        return 1
    fi
    [[ -e $file || -L $file ]] || return 0
    if [[ -L $file ]]; then
        target=$(readlink -f -- "$file" 2>/dev/null) || {
            warn "Noctalia settings symlink is broken: $file"
            return 1
        }
    else
        target=$file
    fi
    if [[ ! -f $target ]]; then
        warn "Noctalia settings path is not a regular file: $file"
        return 1
    fi
    dir=${target%/*}
    if ! tmp=$(mktemp "$dir/.settings.toml.XXXXXX"); then
        warn "Could not create a temporary file for $target."
        return 1
    fi
    if ! awk '
        function canonical(raw,    s, len, i, ch, seg, out, quote) {
            s = raw
            sub(/^[[:space:]]+/, "", s)
            sub(/[[:space:]]+$/, "", s)
            if (s == "") return ""
            len = length(s); seg = ""; out = ""; quote = ""
            for (i = 1; i <= len; i++) {
                ch = substr(s, i, 1)
                if (quote != "") {
                    if (ch == quote) quote = ""
                    else seg = seg ch
                } else if (ch == "\"" || ch == "\047") {
                    quote = ch
                } else if (ch == ".") {
                    gsub(/^[[:space:]]+|[[:space:]]+$/, "", seg)
                    if (seg == "") return ""
                    out = (out == "" ? seg : out SUBSEP seg)
                    seg = ""
                } else {
                    seg = seg ch
                }
            }
            if (quote != "") return ""
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", seg)
            if (seg == "") return ""
            return (out == "" ? seg : out SUBSEP seg)
        }
        function header_path(line,    s) {
            s = line
            sub(/^[[:space:]]+/, "", s)
            if (s ~ /^\[\[/) {
                sub(/^\[\[/, "", s)
                sub(/\]\][[:space:]]*(#.*)?$/, "", s)
            } else {
                sub(/^\[/, "", s)
                sub(/\][[:space:]]*(#.*)?$/, "", s)
            }
            return canonical(s)
        }
        function key_path(line,    s, pos) {
            pos = index(line, "=")
            if (pos == 0) return ""
            s = substr(line, 1, pos - 1)
            return canonical(s)
        }
        function wallpaper_table(line,    s) {
            s = line
            sub(/^[[:space:]]+/, "", s)
            sub(/[[:space:]]*#.*/, "", s)
            sub(/[[:space:]]+$/, "", s)
            return s ~ /^\[+wallpaper\.(default|last|monitors(\..*)?|favorite)\]+$/
        }
        FNR == NR {
            line = $0
            sub(/^[[:space:]]+/, "", line)
            if (line == "" || line ~ /^#/) next
            if (line ~ /^\[/) {
                table = header_path(line)
                next
            }
            key = key_path(line)
            if (table != "" && key != "") declared[table SUBSEP key] = 1
            next
        }
        {
            line = $0
            trimmed = line
            sub(/^[[:space:]]+/, "", trimmed)
            if (trimmed ~ /^\[/) {
                table = header_path(line)
                wallpaper = wallpaper_table(line)
                print
                next
            }
            if (trimmed != "" && trimmed !~ /^#/) {
                key = key_path(line)
                if (key != "" && ((table SUBSEP key) in declared)) next
                if (wallpaper && line ~ /^[[:space:]]*path[[:space:]]*=/) next
            }
            print
        }
    ' "$config" "$target" >"$tmp"; then
        rm -f -- "$tmp"
        warn "Could not update Noctalia settings: $target"
        return 1
    fi
    if cmp -s -- "$target" "$tmp"; then
        rm -f -- "$tmp"
        return 0
    fi
    if ! chmod --reference="$target" "$tmp" 2>/dev/null; then
        if ! chmod 644 "$tmp"; then
            rm -f -- "$tmp"
            warn "Could not set permissions on the temporary Noctalia settings file."
            return 1
        fi
    fi
    if ! mv -f -T -- "$tmp" "$target"; then
        rm -f -- "$tmp"
        warn "Could not replace Noctalia settings: $target"
        return 1
    fi
    if command -v noctalia >/dev/null 2>&1; then
        noctalia msg config-reload >/dev/null 2>&1 || true
    fi
    return 0
}
