#!/usr/bin/env bash
# Nocturne installer and manager entrypoint.
set -euo pipefail

if [[ -z ${BASH_SOURCE[0]:-} || ! -f ${BASH_SOURCE[0]:-} ]]; then
    bootstrap_url=${NOCTURNE_BOOTSTRAP_URL:-https://raw.githubusercontent.com/evreniel/nocturne/main/bootstrap.sh}
    if ! bootstrap=$(curl -fsSL "$bootstrap_url"); then
        printf 'nocturne: could not download bootstrap script: %s\n' "$bootstrap_url" >&2
        exit 1
    fi
    exec bash -c "$bootstrap" nocturne-bootstrap "$@" </dev/null
fi

NOCTURNE_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export NOCTURNE_ROOT

for module in \
    common packages packages-install aur backup prune managed managed-state legacy \
    conflicts dotfiles dotfiles-support dotfiles-setup restore-scan restore rc-block \
    shell-block-cleanup default-shell \
    profiles profiles-command summary doctor-packages doctor update usage cli-args cli-setup cli \
    theme-core theme-state theme-render-terminals theme-render-tui \
    theme-render-gtk theme-render-thunar theme-render theme-runtime \
    theme-setup theme-preview theme-command wallpaper wallpaper-video noctalia-state \
    gtk-theme-backup gtk-theme sddm-system sddm harness harness-opencode \
    harness-caveman harness-rtk harness-skills \
    spicetify spicetify-extensions spicetify-theme spotify-noframe; do
    # shellcheck source=/dev/null
    source "$NOCTURNE_ROOT/lib/$module.sh"
done

main "$@"
