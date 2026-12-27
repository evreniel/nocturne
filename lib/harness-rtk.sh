#!/usr/bin/env bash
# RTK and Ponytail installation for the OpenCode harness.

if [[ -n ${NOCTURNE_HARNESS_RTK_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_HARNESS_RTK_LOADED=1

harness_rtk_install() {
    info "Installing RTK and OpenCode plugin..."
    local tmp
    tmp=$(mktemp -- "${TMPDIR:-/tmp}/nocturne-rtk-install.XXXXXX") || return 1
    if ! curl -fsSL "$HARNESS_RTK_INSTALL_URL" -o "$tmp"; then
        rm -f -- "$tmp"
        err "Could not download the RTK installer."
        return 1
    fi
    if ! sh "$tmp"; then
        rm -f -- "$tmp"
        err "RTK installation failed."
        return 1
    fi
    rm -f -- "$tmp"
    if [[ ! -x $HARNESS_RTK_BIN ]]; then
        err "RTK binary not found after installation: $HARNESS_RTK_BIN"
        return 1
    fi
    if ! "$HARNESS_RTK_BIN" telemetry disable; then
        err "Could not disable RTK telemetry."
        return 1
    fi
    if ! "$HARNESS_RTK_BIN" config recall sqlite; then
        err "Could not set RTK recall mode to sqlite."
        return 1
    fi
    rm -f -- "$HARNESS_RTK_CONFIG_DIR/pipeline.toml" || return 1
    if ! "$HARNESS_RTK_BIN" init -g --opencode --no-patch; then
        err "Could not initialize RTK for OpenCode."
        return 1
    fi
    if [[ ! -f "$HARNESS_OPENCODE_DIR/plugins/rtk.ts" ]]; then
        err "RTK OpenCode plugin was not generated: $HARNESS_OPENCODE_DIR/plugins/rtk.ts"
        return 1
    fi
    if [[ ! -f "$HOME/.claude/RTK.md" ]]; then
        err "RTK instruction file was not generated: $HOME/.claude/RTK.md"
        return 1
    fi
    ok "RTK installed and configured."
    return 0
}

harness_ponytail_install() {
    if ! command -v opencode >/dev/null 2>&1; then
        info "OpenCode command not found; Ponytail plugin package will install on first OpenCode start."
        return 0
    fi
    if ! opencode plugin add "$HARNESS_PONYTAIL_PLUGIN"; then
        err "Could not install the Ponytail plugin: $HARNESS_PONYTAIL_PLUGIN"
        return 1
    fi
    ok "Ponytail plugin installed."
    return 0
}
