#!/usr/bin/env bash
# Read-only package and audio service checks for nocturne doctor.

if [[ -n ${NOCTURNE_DOCTOR_PACKAGES_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_DOCTOR_PACKAGES_LOADED=1

doctor_package_counts() {
    local pkg installed=0 total=0
    for pkg in "${OFFICIAL_PACKAGES[@]}" "${AUR_PACKAGES[@]}"; do
        total=$((total + 1))
        package_satisfied "$pkg" && installed=$((installed + 1))
    done
    info "Required packages satisfied: $installed of $total"
    if aur_helper_installed paru; then ok "AUR helper: paru"; else info "AUR helper: paru not installed"; fi
    if aur_helper_installed yay; then ok "AUR helper: yay"; else info "AUR helper: yay not installed"; fi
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
        doctor_package_counts
    else
        info "pacman not found; automatic package installation is disabled on this distribution."
        local cmd
        for cmd in niri noctalia fastfetch kitty fish starship swaylock uwsm xwayland-satellite playerctl wpctl; do
            if command -v "$cmd" >/dev/null 2>&1; then
                ok "command $cmd"
            else
                info "missing command $cmd"
            fi
        done
        if ! fonts_available; then
            info "no fonts detected; install a font package such as noto-fonts"
        fi
        doctor_package_counts
    fi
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
