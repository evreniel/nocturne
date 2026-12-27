#!/usr/bin/env bash
# OpenCode configuration backup, merge, and verification.

if [[ -n ${NOCTURNE_HARNESS_OPENCODE_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_HARNESS_OPENCODE_LOADED=1

harness_prepare_opencode_config() {
    if ! command -v jq >/dev/null 2>&1; then
        err "jq is required to manage OpenCode configuration."
        return 1
    fi
    if [[ -e $HARNESS_OPENCODE_CONFIG || -L $HARNESS_OPENCODE_CONFIG ]]; then
        if [[ -L $HARNESS_OPENCODE_CONFIG || ! -f $HARNESS_OPENCODE_CONFIG ]]; then
            err "OpenCode config path is not a regular file: $HARNESS_OPENCODE_CONFIG"
            return 1
        fi
        if ! jq -e . "$HARNESS_OPENCODE_CONFIG" >/dev/null 2>&1; then
            err "Existing OpenCode config is not valid JSON: $HARNESS_OPENCODE_CONFIG"
            return 1
        fi
    fi
    mkdir -p -- "$HARNESS_OPENCODE_DIR" "$HARNESS_BACKUP_DIR" || return 1
    local backup="$HARNESS_BACKUP_DIR/opencode.json"
    if [[ ! -e $backup && ! -L $backup ]]; then
        if [[ -f $HARNESS_OPENCODE_CONFIG ]]; then
            if ! cp -a -- "$HARNESS_OPENCODE_CONFIG" "$backup"; then
                err "Could not back up OpenCode config: $HARNESS_OPENCODE_CONFIG"
                return 1
            fi
        else
            printf '{}\n' >"$backup" || return 1
        fi
    fi
    if [[ ! -e $HARNESS_OPENCODE_CONFIG && ! -L $HARNESS_OPENCODE_CONFIG ]]; then
        local tmp
        tmp=$(mktemp -- "$HARNESS_OPENCODE_DIR/.opencode.json.XXXXXX") || return 1
        if ! printf '{}\n' >"$tmp" || ! chmod 600 -- "$tmp" ||
            ! mv -fT -- "$tmp" "$HARNESS_OPENCODE_CONFIG"; then
            rm -f -- "$tmp"
            err "Could not create OpenCode config: $HARNESS_OPENCODE_CONFIG"
            return 1
        fi
    fi
    return 0
}

harness_finalize_opencode_config() {
    local tmp
    tmp=$(mktemp -- "$HARNESS_OPENCODE_DIR/.opencode.json.XXXXXX") || return 1
    if ! jq --arg caveman_mcp "$HARNESS_CAVEMAN_BIN_DIR/caveman-mcp" \
        --arg ponytail "$HARNESS_PONYTAIL_PLUGIN" '
        .provider = ((.provider // {}) |
            .openai = ((.openai // {}) | .options = ((.options // {}) | .baseURL = "http://127.0.0.1:8787/w/opencode/openai/v1")) |
            .anthropic = ((.anthropic // {}) | .options = ((.options // {}) | .baseURL = "http://127.0.0.1:8787/w/opencode/anthropic/v1")) |
            .["opencode-go"] = ((.["opencode-go"] // {}) | .options = ((.options // {}) | .baseURL = "http://127.0.0.1:8787/w/opencode/compat/opencode-go/v1")))
        | .mcp = ((.mcp // {}) | .caveman = {"type": "local", "command": [$caveman_mcp], "enabled": true})
        | .plugins = (((if (.plugins | type) == "array" then .plugins else [] end) + [$ponytail]) | unique)
        | del(.rtk_instruction, .rtk_compress, .ponytail, .caveman)
        ' "$HARNESS_OPENCODE_CONFIG" >"$tmp"; then
        rm -f -- "$tmp"
        err "Could not update OpenCode config: $HARNESS_OPENCODE_CONFIG"
        return 1
    fi
    if ! chmod --reference="$HARNESS_OPENCODE_CONFIG" "$tmp" 2>/dev/null; then
        if ! chmod 600 -- "$tmp"; then
            rm -f -- "$tmp"
            return 1
        fi
    fi
    if ! mv -fT -- "$tmp" "$HARNESS_OPENCODE_CONFIG"; then
        rm -f -- "$tmp"
        err "Could not replace OpenCode config: $HARNESS_OPENCODE_CONFIG"
        return 1
    fi
    if ! jq -e --arg caveman_mcp "$HARNESS_CAVEMAN_BIN_DIR/caveman-mcp" \
        --arg ponytail "$HARNESS_PONYTAIL_PLUGIN" '
        .provider.openai.options.baseURL == "http://127.0.0.1:8787/w/opencode/openai/v1"
        and .provider.anthropic.options.baseURL == "http://127.0.0.1:8787/w/opencode/anthropic/v1"
        and .provider["opencode-go"].options.baseURL == "http://127.0.0.1:8787/w/opencode/compat/opencode-go/v1"
        and .mcp.caveman.command[0] == $caveman_mcp
        and (.plugins | index($ponytail)) != null
        and ((has("rtk_instruction") or has("rtk_compress") or has("ponytail") or has("caveman")) | not)
        ' "$HARNESS_OPENCODE_CONFIG" >/dev/null 2>&1; then
        err "OpenCode config verification failed: $HARNESS_OPENCODE_CONFIG"
        return 1
    fi
    return 0
}
