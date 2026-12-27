#!/usr/bin/env bash
# Caveman installation and local configuration for the OpenCode harness.

if [[ -n ${NOCTURNE_HARNESS_CAVEMAN_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_HARNESS_CAVEMAN_LOADED=1

harness_caveman_write_yaml() {
    if [[ ! -f $HARNESS_CAVEMAN_YAML_SOURCE || -L $HARNESS_CAVEMAN_YAML_SOURCE ]]; then
        err "Caveman config asset not found: $HARNESS_CAVEMAN_YAML_SOURCE"
        return 1
    fi
    if ! harness_write_file_atomic "$HARNESS_CAVEMAN_YAML_SOURCE" "$HARNESS_CAVEMAN_CONFIG" 644; then
        err "Could not write Caveman proxy config: $HARNESS_CAVEMAN_CONFIG"
        return 1
    fi
    return 0
}

harness_caveman_merge_cloud() {
    local tmp mode
    mkdir -p -- "$HARNESS_CAVEMAN_DIR" || return 1
    tmp=$(mktemp -- "$HARNESS_CAVEMAN_DIR/.cloud.json.XXXXXX") || return 1
    if [[ -f $HARNESS_CAVEMAN_CLOUD && ! -L $HARNESS_CAVEMAN_CLOUD ]]; then
        if ! jq '
            .modules = ((.modules // {}) + {
                "output": true,
                "input": true,
                "waste-fixes": true,
                "routing": false,
                "scripts": false,
                "browse": false
            })
            | .telemetry = ((.telemetry // {}) + {"enabled": false})
            ' "$HARNESS_CAVEMAN_CLOUD" >"$tmp"; then
            rm -f -- "$tmp"
            err "Could not update Caveman config: $HARNESS_CAVEMAN_CLOUD"
            return 1
        fi
        mode=$(stat -c %a -- "$HARNESS_CAVEMAN_CLOUD" 2>/dev/null || printf '600')
    else
        if ! jq -n '{
            modules: {
                "output": true,
                "input": true,
                "waste-fixes": true,
                "routing": false,
                "scripts": false,
                "browse": false
            },
            telemetry: {enabled: false}
        }' >"$tmp"; then
            rm -f -- "$tmp"
            err "Could not create Caveman config: $HARNESS_CAVEMAN_CLOUD"
            return 1
        fi
        mode=600
    fi
    if ! chmod "$mode" -- "$tmp" || ! mv -fT -- "$tmp" "$HARNESS_CAVEMAN_CLOUD"; then
        rm -f -- "$tmp"
        err "Could not replace Caveman config: $HARNESS_CAVEMAN_CLOUD"
        return 1
    fi
    return 0
}

harness_caveman_install() {
    info "Installing Caveman CLI and local runtime..."
    mkdir -p -- "$HARNESS_CAVEMAN_CLI_DIR" || return 1
    if ! npm install --global --prefix "$HARNESS_CAVEMAN_CLI_DIR" @caveman-ai/cli@latest; then
        err "Could not install the Caveman CLI with npm."
        return 1
    fi
    if [[ ! -x $HARNESS_CAVEMAN_BIN ]]; then
        err "Caveman CLI not found after npm install: $HARNESS_CAVEMAN_BIN"
        return 1
    fi
    if ! "$HARNESS_CAVEMAN_BIN" setup --install; then
        err "Caveman runtime installation failed."
        return 1
    fi
    if ! "$HARNESS_CAVEMAN_BIN" telemetry off; then
        err "Could not disable Caveman telemetry."
        return 1
    fi
    local setting key value
    for setting in "${HARNESS_CAVEMAN_SETTINGS[@]}"; do
        key=${setting%% *}
        value=${setting#* }
        if ! "$HARNESS_CAVEMAN_BIN" tools config set "$key" "$value"; then
            err "Could not set Caveman config: $key"
            return 1
        fi
    done
    if ! "$HARNESS_CAVEMAN_BIN" enable opencode; then
        err "Could not enable Caveman integration for OpenCode."
        return 1
    fi
    if [[ ! -f "$HARNESS_OPENCODE_DIR/plugins/caveman-native.js" ]]; then
        err "Caveman OpenCode plugin was not generated: $HARNESS_OPENCODE_DIR/plugins/caveman-native.js"
        return 1
    fi
    if ! harness_caveman_write_yaml; then
        return 1
    fi
    if ! harness_caveman_merge_cloud; then
        return 1
    fi
    ok "Caveman installed and configured."
    return 0
}
