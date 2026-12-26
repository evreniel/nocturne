#!/usr/bin/env bash
# Nocturne installer and manager entrypoint.
set -euo pipefail

NOCTURNE_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export NOCTURNE_ROOT

for module in \
    common catalog catalog-query catalog-cli components managed legacy packages packages-install aur backup prune \
    conflicts dotfiles dotfiles-support dotfiles-setup restore-scan restore rc-block \
    path-block-targets path-block path-block-remove path-block-cli source-block source-block-cli selection \
    selection-components selection-query profiles profiles-command summary \
    tui-core tui-view tui-keys tui-picker tui-picker-keys tui-picker-draw tui-input \
    wizard wizard-packages wizard-search wizard-components wizard-aur \
    wizard-tui wizard-tui-packages wizard-tui-components \
    doctor-packages doctor update usage cli-args cli-setup cli \
    theme-core theme-state theme-render-terminals theme-render-editors theme-render theme-runtime theme-setup \
    theme-preview theme-command; do
    # shellcheck source=/dev/null
    source "$NOCTURNE_ROOT/lib/$module.sh"
done

main "$@"
