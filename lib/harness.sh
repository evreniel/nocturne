#!/usr/bin/env bash
# shellcheck disable=SC2034 # Shared globals are consumed by other harness modules.
# OpenCode harness setup: shared paths, settings, and orchestration.

if [[ -n ${NOCTURNE_HARNESS_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_HARNESS_LOADED=1

HARNESS_OPENCODE_DIR="$HOME/.config/opencode"
HARNESS_OPENCODE_CONFIG="$HARNESS_OPENCODE_DIR/opencode.json"
HARNESS_CAVEMAN_DIR="$HOME/.caveman"
HARNESS_CAVEMAN_CLI_DIR="$HARNESS_CAVEMAN_DIR/cli"
HARNESS_CAVEMAN_BIN="$HARNESS_CAVEMAN_CLI_DIR/bin/caveman"
HARNESS_CAVEMAN_BIN_DIR="$HARNESS_CAVEMAN_DIR/bin"
HARNESS_CAVEMAN_CONFIG="$HARNESS_CAVEMAN_DIR/caveman.yaml"
HARNESS_CAVEMAN_CLOUD="$HARNESS_CAVEMAN_DIR/cloud.json"
HARNESS_CAVEMAN_YAML_SOURCE="$NOCTURNE_ROOT/data/harness/caveman.yaml"
HARNESS_RTK_BIN="$HOME/.local/bin/rtk"
HARNESS_RTK_CONFIG_DIR="$HOME/.config/rtk"
HARNESS_PONYTAIL_PLUGIN="@dietrichgebert/ponytail"
HARNESS_RTK_INSTALL_URL="https://raw.githubusercontent.com/rtk-ai/rtk/refs/heads/master/install.sh"
HARNESS_SKILLS_DIR="$HARNESS_OPENCODE_DIR/skills"
HARNESS_SKILLS_COMPAT_DIRS=("$HOME/.agents/skills" "$HOME/.claude/skills")
HARNESS_SKILL_LOCK="${XDG_STATE_HOME:-$HOME/.local/state}/skills/.skill-lock.json"
HARNESS_BACKUP_DIR="$STATE_DIR/harness-backups"

# shellcheck disable=SC2034 # Shared globals are consumed by summary and tests.
HARNESS_SKILLS_SECURITY=(
    audit-context-building differential-review c-review rust-review fp-check
    variant-analysis vulnerability-triage-brocards cvss-scoring sharp-edges
    supply-chain-risk-auditor semgrep semgrep-rule-creator
    semgrep-rule-variant-creator sarif-parsing codeql gh-cli
)
# shellcheck disable=SC2034 # Shared globals are consumed by summary and tests.
HARNESS_SKILLS_OBSIDIAN=(
    obsidian-markdown obsidian-bases obsidian-cli json-canvas defuddle knap
)
# shellcheck disable=SC2034 # Shared globals are consumed by summary and tests.
HARNESS_SKILLS_DOCS=(
    doc-coauthoring pdf docx xlsx skill-creator
)
# shellcheck disable=SC2034 # Shared global is consumed by summary and tests.
HARNESS_SKILLS_ALL=(
    "${HARNESS_SKILLS_SECURITY[@]}"
    "${HARNESS_SKILLS_OBSIDIAN[@]}"
    "${HARNESS_SKILLS_DOCS[@]}"
)

# shellcheck disable=SC2034 # Shared global is consumed by setup.
HARNESS_CAVEMAN_SETTINGS=(
    "think.mode compress"
    "think.core true"
    "think.toon true"
    "think.shrink true"
    "remember.mem true"
    "remember.offload auto"
    "remember.recall false"
    "execute.mcp auto"
    "execute.browse_tool false"
    "execute.browse_cli false"
    "execute.delegate false"
    "execute.proxy true"
)

harness_write_file_atomic() {
    local source=$1 destination=$2 mode=${3:-644} dir tmp
    dir=${destination%/*}
    mkdir -p -- "$dir" || return 1
    tmp=$(mktemp -- "$dir/.nocturne-harness.XXXXXX") || return 1
    if ! cp -- "$source" "$tmp" || ! chmod "$mode" -- "$tmp" ||
        ! mv -fT -- "$tmp" "$destination"; then
        rm -f -- "$tmp"
        return 1
    fi
    return 0
}

harness_dir_has_entries() {
    local dir=$1 entry
    [[ -d $dir && ! -L $dir ]] || return 1
    while IFS= read -r -d '' entry; do
        return 0
    done < <(find "$dir" -mindepth 1 -maxdepth 1 -print0 2>/dev/null)
    return 1
}

harness_clear_dir_entries() {
    local dir=$1 entry
    [[ -e $dir || -L $dir ]] || return 0
    if [[ -L $dir || ! -d $dir ]]; then
        err "Skill path is not a real directory: $dir"
        return 1
    fi
    while IFS= read -r -d '' entry; do
        rm -rf -- "$entry" || return 1
    done < <(find "$dir" -mindepth 1 -maxdepth 1 -print0 2>/dev/null)
    return 0
}

setup_harness() {
    section "Harness"
    if ((DRY_RUN)); then
        info "[dry-run] configure OpenCode, Caveman, RTK, and Ponytail"
        info "[dry-run] replace global OpenCode skills with ${#HARNESS_SKILLS_ALL[@]} mandatory skills"
        return 0
    fi
    if ! harness_prepare_opencode_config; then
        err "Could not prepare OpenCode configuration."
        return 1
    fi
    if ! harness_caveman_install; then
        return 1
    fi
    if ! harness_rtk_install; then
        return 1
    fi
    if ! harness_ponytail_install; then
        return 1
    fi
    if ! harness_finalize_opencode_config; then
        return 1
    fi
    if ! harness_skills_install; then
        return 1
    fi
    ok "OpenCode harness ready."
    return 0
}
