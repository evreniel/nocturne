#!/usr/bin/env bash
# Package detection and installation for the Nocturne installer.

if [[ -n ${NOCTURNE_PACKAGES_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_PACKAGES_LOADED=1

CORE_PACKAGES=(
    niri
    noctalia
    stow
    uwsm
    alacritty
    swaylock
    xwayland-satellite
    xdg-desktop-portal
    xdg-desktop-portal-gnome
    xdg-desktop-portal-gtk
    pipewire
    pipewire-pulse
    wireplumber
    playerctl
)

MISSING_PACKAGES=()

is_arch() {
    command -v pacman >/dev/null 2>&1
}

package_command() {
    case "$1" in
        niri) printf 'niri\n' ;;
        noctalia) printf 'noctalia\n' ;;
        stow) printf 'stow\n' ;;
        uwsm) printf 'uwsm\n' ;;
        alacritty) printf 'alacritty\n' ;;
        swaylock) printf 'swaylock\n' ;;
        xwayland-satellite) printf 'xwayland-satellite\n' ;;
        pipewire) printf 'pipewire\n' ;;
        pipewire-pulse) printf 'pipewire-pulse\n' ;;
        wireplumber) printf 'wpctl\n' ;;
        playerctl) printf 'playerctl\n' ;;
        *) printf '\n' ;;
    esac
}

fonts_available() {
    command -v fc-list >/dev/null 2>&1 || return 1
    local output
    output=$(fc-list : family 2>/dev/null || true)
    [[ -n $output ]]
}

package_satisfied() {
    local pkg=$1 cmd
    cmd=$(package_command "$pkg")
    if [[ -n $cmd ]] && command -v "$cmd" >/dev/null 2>&1; then
        return 0
    fi
    if is_arch && pacman -T "$pkg" >/dev/null 2>&1; then
        return 0
    fi
    return 1
}

collect_missing_packages() {
    MISSING_PACKAGES=()
    local pkg
    for pkg in "${CORE_PACKAGES[@]}"; do
        if ! package_satisfied "$pkg"; then
            MISSING_PACKAGES+=("$pkg")
        fi
    done
    if ! fonts_available && ! package_satisfied noto-fonts; then
        MISSING_PACKAGES+=("noto-fonts")
    fi
}

privilege_command() {
    if command -v sudo >/dev/null 2>&1; then
        printf 'sudo\n'
    elif command -v doas >/dev/null 2>&1; then
        printf 'doas\n'
    else
        return 1
    fi
}

warn_missing_runtime() {
    local cmd
    for cmd in niri noctalia; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            warn "$cmd is not installed; the Nocturne session will not start until it is."
        fi
    done
    for cmd in alacritty swaylock uwsm xwayland-satellite playerctl wpctl; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            warn "$cmd is not installed; some keybinds or session helpers may not work."
        fi
    done
}

require_privilege_tool() {
    local priv
    if ! priv=$(privilege_command); then
        die "Neither sudo nor doas is available. Install one, or rerun with --skip-packages to set up dotfiles only."
    fi
    printf '%s\n' "$priv"
}

activate_audio_services() {
    if ((DRY_RUN)); then
        info "[dry-run] systemctl --user enable --now pipewire.socket pipewire-pulse.socket wireplumber.service"
        return 0
    fi
    if ! command -v systemctl >/dev/null 2>&1; then
        warn "systemctl not found; enable PipeWire user services manually."
        return 0
    fi
    local unit failed=0
    for unit in pipewire.socket pipewire-pulse.socket wireplumber.service; do
        if ! systemctl --user enable --now "$unit" >/dev/null 2>&1; then
            failed=1
        fi
    done
    if ((failed)); then
        warn "Could not enable PipeWire user services. Enable pipewire.socket, pipewire-pulse.socket, and wireplumber.service after login."
    else
        ok "PipeWire user services enabled."
    fi
}

check_gpu_hint() {
    if [[ ! -e /dev/dri ]]; then
        warn "No /dev/dri device found. If Niri fails to start, install the GPU driver for this machine."
    fi
}

setup_packages() {
    section "Packages"

    if ((SKIP_PACKAGES)); then
        info "Skipping package installation (--skip-packages)."
        if ! command -v stow >/dev/null 2>&1; then
            die "stow is required to install the dotfiles. Install it, or run ./install.sh without --skip-packages."
        fi
        warn_missing_runtime
        return 0
    fi

    if ! is_arch; then
        info "pacman not found; automatic package installation is disabled on this distribution."
        local missing_core=() cmd
        for cmd in niri noctalia stow; do
            if ! command -v "$cmd" >/dev/null 2>&1; then
                missing_core+=("$cmd")
            fi
        done
        if ((${#missing_core[@]})); then
            die "Missing required commands: ${missing_core[*]}. Install them with your package manager, then rerun ./install.sh."
        fi
        warn_missing_runtime
        check_gpu_hint
        return 0
    fi

    collect_missing_packages
    if ((${#MISSING_PACKAGES[@]} == 0)); then
        ok "All required packages are installed."
        activate_audio_services
        check_gpu_hint
        return 0
    fi

    info "Missing packages: ${MISSING_PACKAGES[*]}"
    local priv
    priv=$(require_privilege_tool)

    if ((DRY_RUN)); then
        run_cmd "$priv" pacman -Syu --needed --noconfirm "${MISSING_PACKAGES[@]}"
        activate_audio_services
        return 0
    fi

    info "Installing packages with pacman. This runs a full system upgrade, as Arch requires for installing packages."
    if ! "$priv" pacman -Syu --needed --noconfirm "${MISSING_PACKAGES[@]}"; then
        die "Package installation failed. Fix the pacman error, then rerun ./install.sh. Configs were not touched."
    fi
    hash -r

    collect_missing_packages
    if ((${#MISSING_PACKAGES[@]})); then
        die "Packages still missing after installation: ${MISSING_PACKAGES[*]}"
    fi

    activate_audio_services
    ok "Packages ready."
    check_gpu_hint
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
            if privilege_command >/dev/null 2>&1; then
                :
            else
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
}
