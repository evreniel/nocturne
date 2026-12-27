#!/usr/bin/env bash
# Package detection and missing package collection for Nocturne.

if [[ -n ${NOCTURNE_PACKAGES_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_PACKAGES_LOADED=1

CORE_PACKAGES=(
    niri noctalia uwsm sddm thunar kitty fish fastfetch swaylock xwayland-satellite
    xdg-desktop-portal xdg-desktop-portal-gnome xdg-desktop-portal-gtk
    pipewire pipewire-pulse wireplumber playerctl
)

OFFICIAL_PACKAGES=(
    age aircrack-ng bat bind binwalk btop buildah checksec chromium clamav
    curl discord dnsmasq dsniff edk2-ovmf ettercap exploitdb eza fail2ban
    fd ffmpeg firefox firejail fzf gamemode gdb ghidra git gnupg
    gobuster hashcat hcxdumptool hcxtools htop hydra iproute2 john jq kdenlive
    kismet libreoffice-fresh libvirt ltrace lynis mangohud masscan metasploit
    mitmproxy mpv mtr nano nikto nmap noto-fonts-emoji obs-studio obsidian
    openbsd-netcat openssh openssl pacman-contrib pass patchelf podman
    podman-compose qemu-full radare2 reaver reflector ripgrep rizin rkhunter
    rsync skopeo socat sops sqlmap starship steam strace swtpm tcpdump
    tealdeer telegram-desktop traceroute ttf-jetbrains-mono-nerd
    ttf-nerd-fonts-symbols ufw unzip virt-manager wget whois wifite wine
    winetricks wireshark-cli wireshark-qt yara zaproxy zathura zed zoxide
)

# shellcheck disable=SC2034 # Shared global is consumed by other modules.
AUR_PACKAGES=(brave-origin-bin feroxbuster ffuf suricata)

MISSING_PACKAGES=()
MISSING_CORE_PACKAGES=()
MISSING_MANDATORY_PACKAGES=()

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
    MISSING_MANDATORY_PACKAGES=()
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
    for pkg in "${OFFICIAL_PACKAGES[@]}"; do
        package_satisfied "$pkg" && continue
        MISSING_MANDATORY_PACKAGES+=("$pkg")
        add_missing_package "$pkg"
    done
}
