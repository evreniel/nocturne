#!/usr/bin/env bash
# Read-only package and audio service checks for nocturne doctor.

if [[ -n ${NOCTURNE_DOCTOR_PACKAGES_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_DOCTOR_PACKAGES_LOADED=1

doctor_optional_packages() {
    local total=${#CATALOG_PACKAGE_NAMES[@]} installed=0 pkg
    local -a installed_names=()
    if is_arch; then
        mapfile -t installed_names < <(pacman -Qq 2>/dev/null || true)
        while IFS= read -r pkg; do
            if array_contains "$pkg" "${installed_names[@]:-}"; then
                installed=$((installed + 1))
            fi
        done < <(selection_packages_by_source official; selection_packages_by_source aur)
        total=$(selection_join_by_source official | grep -c . || true)
        local aur_count
        aur_count=$(selection_join_by_source aur | grep -c . || true)
        total=$((total + aur_count))
        if ((total == 0)); then
            info "No optional packages selected for this check."
        else
            info "Selected optional packages installed: $installed of $total"
        fi
        if aur_helper_installed paru; then ok "AUR helper: paru"; else info "AUR helper: paru not installed"; fi
        if aur_helper_installed yay; then ok "AUR helper: yay"; else info "AUR helper: yay not installed"; fi
        local count=0
        for pkg in "${CATALOG_PACKAGE_NAMES[@]}"; do
            array_contains "$pkg" "${installed_names[@]:-}" && count=$((count + 1))
        done
        info "Catalog packages installed: $count of ${#CATALOG_PACKAGE_NAMES[@]}"
    else
        info "Catalog package count: ${#CATALOG_PACKAGE_NAMES[@]} (pacman unavailable)."
    fi
}

doctor_packages() {
    section "Packages"
    if is_arch; then
        local pkg
        for pkg in "${CORE_PACKAGES[@]}"; do
            if package_satisfied "$pkg"; then
                ok "package $pkg"
            else
                info "missing package $pkg"
            fi
        done
        if fonts_available || package_satisfied noto-fonts; then
            ok "fonts available"
        else
            info "missing package noto-fonts (no fonts detected)"
        fi
        collect_missing_packages
        if ((${#MISSING_PACKAGES[@]} == 0)); then
            ok "All required packages are installed."
        else
            info "setup would install: ${MISSING_PACKAGES[*]}"
            if ! privilege_command >/dev/null 2>&1; then
                warn "Neither sudo nor doas is available."
            fi
        fi
    else
        info "pacman not found; automatic package installation is disabled on this distribution."
        local cmd
        for cmd in niri noctalia stow alacritty swaylock uwsm xwayland-satellite playerctl wpctl; do
            if command -v "$cmd" >/dev/null 2>&1; then
                ok "command $cmd"
            else
                info "missing command $cmd"
            fi
        done
        if ! fonts_available; then
            info "no fonts detected; install a font package such as noto-fonts"
        fi
    fi
    doctor_optional_packages
}

doctor_services() {
    section "Audio Services"
    local runtime=${XDG_RUNTIME_DIR:-/run/user/$UID} proc
    if [[ -S $runtime/pipewire-0 ]]; then
        ok "PipeWire socket: $runtime/pipewire-0"
    else
        info "PipeWire socket not found: $runtime/pipewire-0"
    fi
    if command -v pgrep >/dev/null 2>&1; then
        for proc in pipewire pipewire-pulse wireplumber; do
            if pgrep -x "$proc" >/dev/null 2>&1; then
                ok "$proc running"
            else
                info "$proc not running"
            fi
        done
    else
        info "pgrep not available; cannot inspect audio processes."
    fi
}
