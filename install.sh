#!/usr/bin/env bash
# Nocturne installer and manager entrypoint.
set -euo pipefail

NOCTURNE_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export NOCTURNE_ROOT

for module in \
    common packages packages-install aur backup prune managed legacy \
    conflicts dotfiles dotfiles-support dotfiles-setup restore-scan restore rc-block \
    path-block-targets path-block path-block-remove path-block-cli source-block source-block-cli \
    profiles profiles-command summary doctor-packages doctor update usage cli-args cli-setup cli \
    theme-core theme-state theme-render-terminals theme-render-editors theme-render theme-runtime theme-setup \
    theme-preview theme-command; do
    # shellcheck source=/dev/null
    source "$NOCTURNE_ROOT/lib/$module.sh"
done

main "$@"
