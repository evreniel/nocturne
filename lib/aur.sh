#!/usr/bin/env bash
# AUR helper bootstrap and AUR package installation for Nocturne.

if [[ -n ${NOCTURNE_AUR_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_AUR_LOADED=1

AUR_BOOTSTRAP_ALLOWED=1
MISSING_AUR_PACKAGES=()

aur_helper_supported() {
    [[ $1 == paru || $1 == yay ]]
}

aur_helper_installed() {
    local helper=$1
    aur_helper_supported "$helper" || return 1
    command -v "$helper" >/dev/null 2>&1
}

aur_collect_missing() {
    MISSING_AUR_PACKAGES=()
    local pkg
    while IFS= read -r pkg; do
        package_satisfied "$pkg" && continue
        MISSING_AUR_PACKAGES+=("$pkg")
    done < <(selection_packages_by_source aur)
}

aur_bootstrap_helper() {
    local helper=$1 dir rc=0
    aur_helper_supported "$helper" || die "Unsupported AUR helper: $helper. Use paru or yay."
    if ((EUID == 0)); then
        die "Do not bootstrap an AUR helper as root. Run as your user."
    fi
    if ! is_arch; then
        die "AUR helper bootstrap requires pacman and an Arch-based system."
    fi
    local -a missing=()
    local cmd
    for cmd in git make gcc fakeroot; do
        command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
    done
    if ((${#missing[@]} > 0)); then
        if ((DRY_RUN)); then
            warn "Bootstrapping $helper would require git and base-devel; missing: ${missing[*]}."
            info "[dry-run] git clone --depth 1 https://aur.archlinux.org/$helper.git <temporary-directory>/$helper"
            info "[dry-run] cd <temporary-directory>/$helper && makepkg -si --noconfirm"
            return 0
        fi
        die "Bootstrapping $helper requires git and base-devel; missing: ${missing[*]}. Install them, then rerun."
    fi
    info "Bootstrapping AUR helper $helper."
    warn "Building $helper from the AUR compiles and installs $helper as your user using makepkg."
    if ((DRY_RUN)); then
        info "[dry-run] git clone --depth 1 https://aur.archlinux.org/$helper.git <temporary-directory>/$helper"
        info "[dry-run] cd <temporary-directory>/$helper && makepkg -si --noconfirm"
        return 0
    fi
    dir=$(mktemp -d -- "${TMPDIR:-/tmp}/nocturne-aur.XXXXXX") || return 1
    (
        trap 'rm -rf -- "$dir"' EXIT
        if ! git clone --depth 1 "https://aur.archlinux.org/$helper.git" "$dir/$helper"; then
            exit 10
        fi
        cd "$dir/$helper" || exit 11
        makepkg -si --noconfirm || exit 12
    )
    rc=$?
    case "$rc" in
        0) ;;
        10) die "Could not clone the $helper AUR repository." ;;
        *) die "Failed to build and install AUR helper $helper." ;;
    esac
    hash -r
    if ! aur_helper_installed "$helper"; then
        die "AUR helper $helper is still not available after bootstrap."
    fi
    ok "AUR helper installed: $helper"
}

aur_skip_non_arch() {
    local pkg
    while IFS= read -r pkg; do
        warn "Skipping AUR package $pkg: pacman is not available on this distribution."
    done < <(selection_packages_by_source aur)
}

setup_aur() {
    section "AUR"
    local selected=()
    mapfile -t selected < <(selection_packages_by_source aur)
    if ((${#selected[@]} == 0)); then
        info "No AUR packages selected."
        return 0
    fi
    if ! is_arch; then
        aur_skip_non_arch
        return 0
    fi

    aur_collect_missing
    if ((${#MISSING_AUR_PACKAGES[@]} == 0)); then
        ok "All selected AUR packages are installed."
        return 0
    fi

    info "Missing AUR packages: ${MISSING_AUR_PACKAGES[*]}"
    local helper=${AUR_HELPER:-paru}
    aur_helper_supported "$helper" || die "Unknown AUR helper: $helper. Use paru or yay."
    if ! aur_helper_installed "$helper"; then
        if ((AUR_BOOTSTRAP_ALLOWED == 0)); then
            warn "AUR helper $helper is not installed; skipping AUR packages: ${MISSING_AUR_PACKAGES[*]}"
            return 0
        fi
        aur_bootstrap_helper "$helper" || return 1
    fi

    if ((DRY_RUN)); then
        run_cmd "$helper" -S --needed --noconfirm "${MISSING_AUR_PACKAGES[@]}"
        return 0
    fi
    info "Installing AUR packages with $helper: ${MISSING_AUR_PACKAGES[*]}"
    if ! "$helper" -S --needed --noconfirm "${MISSING_AUR_PACKAGES[@]}"; then
        die "AUR package installation failed. Fix the $helper error, then rerun ./install.sh. Configs were not touched."
    fi
    hash -r
    aur_collect_missing
    if ((${#MISSING_AUR_PACKAGES[@]})); then
        die "AUR packages still missing after installation: ${MISSING_AUR_PACKAGES[*]}"
    fi
    ok "AUR packages ready."
}
