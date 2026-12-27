#!/usr/bin/env bash
# Mandatory OpenCode skill cleanup and installation.

if [[ -n ${NOCTURNE_HARNESS_SKILLS_LOADED:-} ]]; then
    return 0
fi
NOCTURNE_HARNESS_SKILLS_LOADED=1

harness_skills_have_extras() {
    local dir entry name
    for dir in "$HARNESS_SKILLS_DIR" "${HARNESS_SKILLS_COMPAT_DIRS[@]}"; do
        [[ -d $dir && ! -L $dir ]] || continue
        while IFS= read -r -d '' entry; do
            name=${entry##*/}
            if [[ $dir == "$HARNESS_SKILLS_DIR" ]] &&
                array_contains "$name" "${HARNESS_SKILLS_ALL[@]}"; then
                continue
            fi
            return 0
        done < <(find "$dir" -mindepth 1 -maxdepth 1 -print0 2>/dev/null)
    done
    return 1
}

harness_skills_backup_and_clear() {
    local stamp backup_dir n=1 item dir label
    if harness_skills_have_extras; then
        stamp=$(date +%Y%m%d-%H%M%S)
        backup_dir="$HARNESS_BACKUP_DIR/skills-$stamp"
        while [[ -e $backup_dir || -L $backup_dir ]]; do
            backup_dir="$HARNESS_BACKUP_DIR/skills-$stamp-$n"
            n=$((n + 1))
        done
        mkdir -p -- "$backup_dir" || return 1
        for item in \
            "$HARNESS_SKILLS_DIR:opencode" \
            "$HOME/.agents/skills:agents" \
            "$HOME/.claude/skills:claude"; do
            dir=${item%%:*}
            label=${item#*:}
            if harness_dir_has_entries "$dir"; then
                if ! cp -a -- "$dir" "$backup_dir/$label"; then
                    err "Could not back up existing skills: $dir"
                    return 1
                fi
            fi
        done
        if [[ -f $HARNESS_SKILL_LOCK && ! -L $HARNESS_SKILL_LOCK ]]; then
            cp -a -- "$HARNESS_SKILL_LOCK" "$backup_dir/skill-lock.json" || return 1
        fi
        info "Backed up previous skills to $backup_dir"
    fi
    if ! harness_clear_dir_entries "$HARNESS_SKILLS_DIR" ||
        ! harness_clear_dir_entries "$HOME/.agents/skills" ||
        ! harness_clear_dir_entries "$HOME/.claude/skills"; then
        return 1
    fi
    rm -f -- "$HARNESS_SKILL_LOCK" || return 1
    return 0
}

harness_skills_add_group() {
    local source=$1
    shift
    local -a args=(--yes skills@latest add "$source" -g -a opencode -y --copy)
    local skill
    for skill in "$@"; do
        args+=(--skill "$skill")
    done
    DISABLE_TELEMETRY=1 DO_NOT_TRACK=1 npx "${args[@]}"
}

harness_skills_reconcile() {
    local name target source dir entry base
    mkdir -p -- "$HARNESS_SKILLS_DIR" || return 1
    for name in "${HARNESS_SKILLS_ALL[@]}"; do
        target="$HARNESS_SKILLS_DIR/$name"
        if [[ -L $target ]]; then
            source=$(readlink -f -- "$target" 2>/dev/null || true)
            if [[ -z $source || ! -d $source ]]; then
                err "Installed skill symlink is broken: $target"
                return 1
            fi
            rm -f -- "$target" || return 1
            cp -a -- "$source" "$target" || return 1
        fi
        if [[ ! -f $target/SKILL.md ]]; then
            source="$HOME/.agents/skills/$name"
            if [[ -f $source/SKILL.md ]]; then
                cp -a -- "$source" "$target" || return 1
            else
                err "Mandatory skill missing after installation: $name"
                return 1
            fi
        fi
    done
    while IFS= read -r -d '' entry; do
        base=${entry##*/}
        if ! array_contains "$base" "${HARNESS_SKILLS_ALL[@]}"; then
            rm -rf -- "$entry" || return 1
        fi
    done < <(find "$HARNESS_SKILLS_DIR" -mindepth 1 -maxdepth 1 -print0 2>/dev/null)
    for dir in "${HARNESS_SKILLS_COMPAT_DIRS[@]}"; do
        if ! harness_clear_dir_entries "$dir"; then
            return 1
        fi
    done
    return 0
}

harness_skills_install() {
    if ! command -v npx >/dev/null 2>&1; then
        err "npx is required to install mandatory OpenCode skills."
        return 1
    fi
    if ! harness_skills_backup_and_clear; then
        return 1
    fi
    if ! harness_skills_add_group trailofbits/skills "${HARNESS_SKILLS_SECURITY[@]}"; then
        err "Could not install mandatory Trail of Bits skills."
        return 1
    fi
    if ! harness_skills_add_group kepano/obsidian-skills "${HARNESS_SKILLS_OBSIDIAN[@]}"; then
        err "Could not install mandatory Obsidian skills."
        return 1
    fi
    if ! harness_skills_add_group anthropics/skills "${HARNESS_SKILLS_DOCS[@]}"; then
        err "Could not install mandatory document skills."
        return 1
    fi
    if ! harness_skills_reconcile; then
        return 1
    fi
    rm -f -- "$HARNESS_SKILL_LOCK" || return 1
    ok "Installed ${#HARNESS_SKILLS_ALL[@]} mandatory OpenCode skills."
    return 0
}
