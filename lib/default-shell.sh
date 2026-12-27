#!/usr/bin/env bash
# Default login shell setup and restoration for Nocturne.
if [[ -n ${NOCTURNE_DEFAULT_SHELL_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_DEFAULT_SHELL_LOADED=1
DEFAULT_SHELL_STATE="$STATE_DIR/default-shell.tsv"
default_shell_user() { id -un; }
default_shell_target() {
    local fish
    fish=$(command -v fish 2>/dev/null) || return 1
    [[ -n $fish && -x $fish ]] || return 1
    printf '%s\n' "$fish"
}
default_shell_current() {
    local user passwd shell
    user=$(default_shell_user) || return 1
    if command -v getent >/dev/null 2>&1 && passwd=$(getent passwd "$user" 2>/dev/null); then
        IFS=: read -r _ _ _ _ _ _ shell _ <<<"$passwd"
        if [[ -n $shell ]]; then
            printf '%s\n' "$shell"
            return 0
        fi
    fi
    if [[ -n ${SHELL:-} ]]; then
        printf '%s\n' "$SHELL"
        return 0
    fi
    return 1
}
default_shell_path_valid() {
    [[ $1 =~ ^/[A-Za-z0-9._+-]+(/[A-Za-z0-9._+-]+)*$ ]]
}
default_shell_state_load() {
    DS_PREVIOUS=""
    DS_APPLIED=""
    [[ -f $DEFAULT_SHELL_STATE && ! -L $DEFAULT_SHELL_STATE && -r $DEFAULT_SHELL_STATE ]] || return 1
    local previous="" applied="" extra=""
    IFS=$'\t' read -r previous applied extra <"$DEFAULT_SHELL_STATE" || return 1
    [[ -z $extra ]] || return 1
    default_shell_path_valid "$previous" || return 1
    default_shell_path_valid "$applied" || return 1
    DS_PREVIOUS=$previous
    DS_APPLIED=$applied
}
default_shell_state_write() {
    local previous=$1 applied=$2 tmp
    ((DRY_RUN)) && return 0
    mkdir -p -- "$STATE_DIR" || return 1
    tmp=$(mktemp -- "$STATE_DIR/.default-shell.XXXXXX") || return 1
    if ! printf '%s\t%s\n' "$previous" "$applied" >"$tmp" ||
        ! chmod 644 -- "$tmp" || ! mv -fT -- "$tmp" "$DEFAULT_SHELL_STATE"; then
        rm -f -- "$tmp"
        return 1
    fi
}
default_shell_privilege() {
    if declare -F privilege_command >/dev/null 2>&1; then privilege_command; return; fi
    if command -v sudo >/dev/null 2>&1; then printf 'sudo\n'
    elif command -v doas >/dev/null 2>&1; then printf 'doas\n'
    else return 1; fi
}
default_shell_invoke_chsh() {
    local target=$1 user=$2 priv
    if ((EUID == 0)); then chsh -s "$target" "$user"; return; fi
    if priv=$(default_shell_privilege); then
        if [[ -t 0 && -t 1 ]]; then "$priv" chsh -s "$target" "$user"
        else "$priv" -n chsh -s "$target" "$user"; fi
        return
    fi
    [[ -t 0 ]] || return 1
    chsh -s "$target" "$user"
}
default_shell_apply() {
    section "Login Shell"
    local current target user
    current=$(default_shell_current) || {
        warn "Could not determine the current login shell; leaving it unchanged."
        return 0
    }
    target=$(default_shell_target) || {
        warn "fish is not installed; login shell left as $current."
        return 0
    }
    if [[ $current == "$target" ]]; then ok "Login shell is already $target."; return 0; fi
    if ((DRY_RUN)); then info "[dry-run] chsh -s $target $(default_shell_user)"; return 0; fi
    if ! command -v chsh >/dev/null 2>&1; then
        warn "chsh not found; login shell left as $current. Change it manually with: chsh -s $target $(default_shell_user)"
        return 0
    fi
    user=$(default_shell_user) || return 0
    if ! default_shell_invoke_chsh "$target" "$user"; then
        warn "Could not change login shell to $target. Run manually: chsh -s $target $user"
        return 0
    fi
    if ! default_shell_state_write "$current" "$target"; then
        warn "Login shell changed to $target, but the previous shell could not be recorded for uninstall."
    fi
    ok "Login shell set to $target (was $current)."
}
default_shell_restore() {
    local current user
    if [[ ! -e $DEFAULT_SHELL_STATE && ! -L $DEFAULT_SHELL_STATE ]]; then return 0; fi
    if ! default_shell_state_load; then
        warn "Invalid login shell state file: $DEFAULT_SHELL_STATE"
        return 1
    fi
    current=$(default_shell_current) || {
        warn "Could not determine the current login shell; leaving it unchanged."
        return 1
    }
    if [[ $current != "$DS_APPLIED" ]]; then
        info "Login shell is $current, not the Nocturne-managed $DS_APPLIED; leaving it unchanged."
        ((DRY_RUN)) || rm -f -- "$DEFAULT_SHELL_STATE"
        return 0
    fi
    if ((DRY_RUN)); then info "[dry-run] chsh -s $DS_PREVIOUS $(default_shell_user)"; return 0; fi
    if ! command -v chsh >/dev/null 2>&1; then
        warn "chsh not found; cannot restore login shell to $DS_PREVIOUS."
        return 1
    fi
    user=$(default_shell_user) || return 1
    if ! default_shell_invoke_chsh "$DS_PREVIOUS" "$user"; then
        warn "Could not restore login shell to $DS_PREVIOUS. Run manually: chsh -s $DS_PREVIOUS $user"
        return 1
    fi
    rm -f -- "$DEFAULT_SHELL_STATE"
    ok "Restored login shell to $DS_PREVIOUS."
}
default_shell_report() {
    section "Login Shell"
    local current target=""
    current=$(default_shell_current) || current="unknown"
    target=$(default_shell_target) || target=""
    info "Current login shell: $current"
    if [[ -n $target ]]; then
        info "Fish shell: $target"
        if [[ $current == "$target" ]]; then ok "Login shell uses fish."
        else info "Login shell is not fish yet; setup changes it to $target."; fi
    else
        info "Fish shell: not installed"
    fi
    if [[ -e $DEFAULT_SHELL_STATE || -L $DEFAULT_SHELL_STATE ]]; then
        if default_shell_state_load; then
            info "Saved restore state: $DS_APPLIED -> $DS_PREVIOUS"
        else
            warn "Invalid login shell state file: $DEFAULT_SHELL_STATE"
        fi
    fi
}
