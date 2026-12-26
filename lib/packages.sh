#!/usr/bin/env bash
# Package detection and missing package collection for Nocturne.

if [[ -n ${NOCTURNE_PACKAGES_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_PACKAGES_LOADED=1

CORE_PACKAGES=(
    niri noctalia stow uwsm alacritty swaylock xwayland-satellite
    xdg-desktop-portal xdg-desktop-portal-gnome xdg-desktop-portal-gtk
    pipewire pipewire-pulse wireplumber playerctl
)

MISSING_PACKAGES=()
MISSING_CORE_PACKAGES=()
MISSING_SELECTED_PACKAGES=()

is_arch() { command -v pacman >/dev/null 2>&1; }

package_command() {
    case "$1" in
        wireplumber) printf 'wpctl\n' ;;
        neovim) printf 'nvim\n' ;;
        zed) printf 'zeditor\n' ;;
        vscodium-bin) printf 'codium\n' ;;
        sublime-text-4) printf 'subl\n' ;;
        openssh) printf 'ssh\n' ;;
        bind) printf 'dig\n' ;;
        python) printf 'python\n' ;;
        *) printf '%s\n' "$1" ;;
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

add_missing_package() {
    local pkg=$1
    if ((${#MISSING_PACKAGES[@]} > 0)) && array_contains "$pkg" "${MISSING_PACKAGES[@]}"; then
        return 0
    fi
    MISSING_PACKAGES+=("$pkg")
}

collect_missing_packages() {
    MISSING_PACKAGES=()
    MISSING_CORE_PACKAGES=()
    MISSING_SELECTED_PACKAGES=()
    local pkg
    for pkg in "${CORE_PACKAGES[@]}"; do
        if ! package_satisfied "$pkg"; then
            MISSING_CORE_PACKAGES+=("$pkg")
            add_missing_package "$pkg"
        fi
    done
    if ! fonts_available && ! package_satisfied noto-fonts; then
        MISSING_CORE_PACKAGES+=("noto-fonts")
        add_missing_package noto-fonts
    fi
    while IFS= read -r pkg; do
        package_satisfied "$pkg" && continue
        MISSING_SELECTED_PACKAGES+=("$pkg")
        add_missing_package "$pkg"
    done < <(selection_packages_by_source official)
}
