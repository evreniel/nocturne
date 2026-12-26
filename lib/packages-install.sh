#!/usr/bin/env bash
# Official package installation and post-install runtime checks.

if [[ -n ${NOCTURNE_PACKAGES_INSTALL_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_PACKAGES_INSTALL_LOADED=1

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
        if ((!DRY_RUN)) && ((${#DOTFILES_PACKAGES[@]} > 0)) && ! command -v stow >/dev/null 2>&1; then
            die "stow is required to install the dotfiles. Install it, or run ./install.sh without --skip-packages."
        fi
        warn_missing_runtime
        return 0
    fi

    if ! is_arch; then
        info "pacman not found; automatic package installation is disabled on this distribution."
        local -a missing_core=()
        local cmd pkg
        for cmd in niri noctalia stow; do
            command -v "$cmd" >/dev/null 2>&1 || missing_core+=("$cmd")
        done
        if ((${#missing_core[@]})); then
            die "Missing required commands: ${missing_core[*]}. Install them with your package manager, then rerun ./install.sh."
        fi
        while IFS= read -r pkg; do
            package_satisfied "$pkg" || warn "Optional package $pkg is not installed; install it with your package manager."
        done < <(selection_packages_by_source official)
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
    priv=$(privilege_command) || die "Neither sudo nor doas is available. Install one, or rerun with --skip-packages to set up dotfiles only."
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
