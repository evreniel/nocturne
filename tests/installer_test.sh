#!/usr/bin/env bash
# Test suite for the Nocturne installer and dotfile manager.
set -euo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
TEST_BASE=$(mktemp -d "${TMPDIR:-/tmp}/nocturne-test.XXXXXX")
trap 'rm -rf -- "$TEST_BASE"' EXIT

REAL_STOW=$(command -v stow 2>/dev/null || true)

TOTAL=0
FAILED=0

SANDBOX_BIN="$TEST_BASE/sandbox-bin"
mkdir -p "$SANDBOX_BIN"

BLOCKED_COMMANDS=(
    pacman sudo doas stow niri noctalia alacritty swaylock uwsm
    xwayland-satellite playerctl wpctl pipewire pipewire-pulse systemctl fc-list
    paru yay kitty ghostty foot wezterm zed zeditor code code-oss codium
    vscodium nvim neovim vim helix hx emacs sublime_text subl zsh fish
    starship btop fastfetch fzf zoxide lua luac
)

for file in /usr/bin/*; do
    name=${file##*/}
    skip=0
    for blocked in "${BLOCKED_COMMANDS[@]}"; do
        if [[ $name == "$blocked" ]]; then
            skip=1
            break
        fi
    done
    ((skip)) && continue
    ln -s "$file" "$SANDBOX_BIN/$name"
done

LAST_OUT=""
LAST_RC=0

fail() {
    printf '  ASSERT FAILED: %s\n' "$*" >&2
    printf '%s\n' "${LAST_OUT:-}" | sed 's/^/    | /' >&2
    exit 1
}

assert_eq() {
    local actual=$1 expected=$2 label=${3:-value}
    [[ $actual == "$expected" ]] || fail "$label: expected [$expected], got [$actual]"
}

assert_contains() {
    local haystack=$1 needle=$2
    [[ $haystack == *"$needle"* ]] || fail "expected output to contain [$needle]"
}

assert_file() {
    [[ -f $1 ]] || fail "expected file: $1"
}

assert_dir() {
    [[ -d $1 ]] || fail "expected directory: $1"
}

assert_absent() {
    [[ ! -e $1 && ! -L $1 ]] || fail "expected absent: $1"
}

assert_link_to() {
    local link=$1 source=$2 resolved source_real
    [[ -L $link ]] || fail "expected symlink: $link"
    resolved=$(readlink -f -- "$link")
    source_real=$(readlink -f -- "$source")
    [[ $resolved == "$source_real" ]] || fail "link $link -> $resolved, expected $source_real"
}

assert_no_install_call() {
    if [[ -f $T_PACMAN/pacman_calls.log ]] && grep -q -- '-Syu' "$T_PACMAN/pacman_calls.log"; then
        fail "unexpected pacman install call: $(cat "$T_PACMAN/pacman_calls.log")"
    fi
}

command_for_package() {
    case "$1" in
        niri) printf 'niri\n' ;;
        noctalia) printf 'noctalia\n' ;;
        stow) printf 'stow\n' ;;
        uwsm) printf 'uwsm\n' ;;
        alacritty) printf 'alacritty\n' ;;
        swaylock) printf 'swaylock\n' ;;
        xwayland-satellite) printf 'xwayland-satellite\n' ;;
        pipewire) printf 'pipewire\n' ;;
        pipewire-pulse) printf 'pipewire-pulse\n' ;;
        wireplumber) printf 'wpctl\n' ;;
        playerctl) printf 'playerctl\n' ;;
        kitty) printf 'kitty\n' ;;
        ghostty) printf 'ghostty\n' ;;
        foot) printf 'foot\n' ;;
        wezterm) printf 'wezterm\n' ;;
        zsh) printf 'zsh\n' ;;
        fish) printf 'fish\n' ;;
        starship) printf 'starship\n' ;;
        btop) printf 'btop\n' ;;
        fastfetch) printf 'fastfetch\n' ;;
        zed) printf 'zeditor\n' ;;
        code) printf 'code\n' ;;
        vscodium-bin) printf 'codium\n' ;;
        neovim) printf 'nvim\n' ;;
        helix) printf 'helix\n' ;;
        vim) printf 'vim\n' ;;
        emacs) printf 'emacs\n' ;;
        sublime-text-4) printf 'subl\n' ;;
        *) printf '\n' ;;
    esac
}

install_command_stub() {
    local cmd=$1
    [[ -n $cmd ]] || return 0
    [[ -e $T_STUB/$cmd || -L $T_STUB/$cmd ]] && return 0
    if [[ $cmd == stow && -n $REAL_STOW ]]; then
        ln -s "$REAL_STOW" "$T_STUB/$cmd"
    else
        cp "$T_TEMPLATES/$cmd" "$T_STUB/$cmd"
        chmod +x "$T_STUB/$cmd"
    fi
}

preinstall() {
    local pkg=$1 cmd
    grep -qxF -- "$pkg" "$T_PACMAN/installed" 2>/dev/null || printf '%s\n' "$pkg" >>"$T_PACMAN/installed"
    cmd=$(command_for_package "$pkg")
    install_command_stub "$cmd"
}

preinstall_all() {
    local pkg
    for pkg in \
        niri noctalia stow uwsm alacritty swaylock xwayland-satellite \
        xdg-desktop-portal xdg-desktop-portal-gnome xdg-desktop-portal-gtk \
        pipewire pipewire-pulse wireplumber playerctl; do
        preinstall "$pkg"
    done
}

write_template() {
    local name=$1 content=$2
    printf '%s\n' "$content" >"$T_TEMPLATES/$name"
    chmod +x "$T_TEMPLATES/$name"
}

setup_stubs() {
    cat >"$T_STUB/sudo" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$TEST_PACMAN_STATE/sudo.log"
exec "$@"
EOF
    chmod +x "$T_STUB/sudo"

    cat >"$T_STUB/systemctl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$TEST_PACMAN_STATE/systemctl.log"
exit 0
EOF
    chmod +x "$T_STUB/systemctl"

    cat >"$T_STUB/fc-list" <<'EOF'
#!/usr/bin/env bash
if [[ ${TEST_FONTS:-1} == 1 ]]; then
    printf 'Noto Sans\n'
fi
exit 0
EOF
    chmod +x "$T_STUB/fc-list"

    cat >"$T_STUB/pacman" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
state=${TEST_PACMAN_STATE:?}
printf '%s\n' "$*" >> "$state/pacman_calls.log"

install_for_package() {
    local pkg=$1 cmd=""
    case "$pkg" in
        niri) cmd=niri ;;
        noctalia) cmd=noctalia ;;
        stow) cmd=stow ;;
        uwsm) cmd=uwsm ;;
        alacritty) cmd=alacritty ;;
        swaylock) cmd=swaylock ;;
        xwayland-satellite) cmd=xwayland-satellite ;;
        pipewire) cmd=pipewire ;;
        pipewire-pulse) cmd=pipewire-pulse ;;
        wireplumber) cmd=wpctl ;;
        playerctl) cmd=playerctl ;;
        kitty) cmd=kitty ;;
        ghostty) cmd=ghostty ;;
        foot) cmd=foot ;;
        wezterm) cmd=wezterm ;;
        zsh) cmd=zsh ;;
        fish) cmd=fish ;;
        starship) cmd=starship ;;
        btop) cmd=btop ;;
        fastfetch) cmd=fastfetch ;;
        zed) cmd=zeditor ;;
        code) cmd=code ;;
        vscodium-bin) cmd=codium ;;
        neovim) cmd=nvim ;;
        helix) cmd=helix ;;
        vim) cmd=vim ;;
        emacs) cmd=emacs ;;
        sublime-text-4) cmd=subl ;;
    esac
    [[ -n $cmd ]] || return 0
    [[ -e $TEST_STUB_DIR/$cmd || -L $TEST_STUB_DIR/$cmd ]] && return 0
    if [[ $cmd == stow && -n ${TEST_REAL_STOW:-} ]]; then
        ln -s "$TEST_REAL_STOW" "$TEST_STUB_DIR/$cmd"
    else
        cp "$TEST_TEMPLATES/$cmd" "$TEST_STUB_DIR/$cmd"
        chmod +x "$TEST_STUB_DIR/$cmd"
    fi
}

case "${1:-}" in
    -T)
        shift
        rc=0
        for pkg in "$@"; do
            if ! grep -qxF -- "$pkg" "$state/installed" 2>/dev/null; then
                printf '%s\n' "$pkg"
                rc=1
            fi
        done
        exit "$rc"
        ;;
    -Qq)
        cat "$state/installed" 2>/dev/null || true
        exit 0
        ;;
    -Syu)
        for arg in "$@"; do
            case "$arg" in
                -*) continue ;;
            esac
            grep -qxF -- "$arg" "$state/installed" 2>/dev/null || printf '%s\n' "$arg" >> "$state/installed"
            install_for_package "$arg"
        done
        exit 0
        ;;
    *)
        exit 0
        ;;
esac
EOF
    chmod +x "$T_STUB/pacman"

    cat >"$T_STUB/git" <<'EOF'
#!/usr/bin/env bash
state=${TEST_PACMAN_STATE:?}
printf '%s\n' "$*" >> "$state/git.log"
case " $* " in
    *" pull --ff-only "*)
        if [[ ${TEST_GIT_PULL_FAIL:-0} == 1 ]]; then
            printf 'fatal: simulated pull failure\n' >&2
            exit 1
        fi
        ;;
    *" rev-parse --is-inside-work-tree "*)
        printf 'true\n'
        ;;
esac
exit 0
EOF
    chmod +x "$T_STUB/git"

    cat >"$T_TEMPLATES/niri" <<'EOF'
#!/usr/bin/env bash
if [[ ${1:-} == validate && ${TEST_NIRI_FAIL:-0} == 1 ]]; then
    printf 'niri: simulated validation error\n' >&2
    exit 1
fi
exit 0
EOF
    chmod +x "$T_TEMPLATES/niri"

    cat >"$T_TEMPLATES/noctalia" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [[ ${1:-} == config && ${2:-} == validate && ${TEST_NOCTALIA_FAIL:-0} == 1 ]]; then
    printf 'noctalia: simulated validation error\n' >&2
    exit 1
fi
if [[ ${1:-} == msg ]]; then
    state=${TEST_PACMAN_STATE:?}
    shift
    printf '%s\n' "$*" >>"$state/noctalia.log"
    if [[ ${TEST_NOCTALIA_IPC_FAIL:-0} == 1 ]]; then
        printf 'error: simulated IPC failure\n' >&2
        exit 1
    fi
    if [[ ${TEST_NOCTALIA_RUNNING:-0} != 1 ]]; then
        exit 1
    fi
    if [[ ${TEST_NOCTALIA_SET_FAIL:-0} == 1 && ( ${1:-} == color-scheme-set || ${1:-} == theme-mode-set ) ]]; then
        printf 'error: simulated IPC failure\n' >&2
        exit 1
    fi
    case "${1:-}" in
        color-scheme-get)
            printf 'custom %s\n' "${TEST_NOCTALIA_PALETTE:-NocturneCrimson}"
            ;;
        theme-mode-get)
            printf '%s\n' "${TEST_NOCTALIA_RESOLVED:-dark}"
            ;;
        *)
            exit 0
            ;;
    esac
fi
exit 0
EOF
    chmod +x "$T_TEMPLATES/noctalia"

    cat >"$T_TEMPLATES/stow" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
stow_dir=""
target=""
packages=()
while (($#)); do
    case "$1" in
        -d)
            stow_dir=$2
            shift 2
            ;;
        -t)
            target=$2
            shift 2
            ;;
        --no-folding|-R|--restow)
            shift
            ;;
        -*)
            shift
            ;;
        *)
            packages+=("$1")
            shift
            ;;
    esac
done
[[ -n $target ]] || exit 1
for pkg in "${packages[@]}"; do
    root="$pkg"
    if [[ -n $stow_dir ]]; then
        root="$stow_dir/$pkg"
    fi
    while IFS= read -r -d '' src; do
        rel=${src#"$root"/}
        dest="$target/$rel"
        mkdir -p "$(dirname "$dest")"
        ln -sfn "$(readlink -f "$src")" "$dest"
    done < <(find "$root" -type f -print0)
done
EOF
    chmod +x "$T_TEMPLATES/stow"

    local name
    for name in uwsm alacritty swaylock xwayland-satellite pipewire pipewire-pulse \
        wpctl playerctl kitty ghostty foot wezterm zsh fish starship btop fastfetch \
        zeditor code codium nvim vim helix emacs subl; do
        write_template "$name" '#!/usr/bin/env bash
exit 0'
    done
}

run_installer() {
    local -a env_args=(
        "PATH=$T_STUB:$SANDBOX_BIN"
        "HOME=$T_HOME"
        "XDG_STATE_HOME=$T_HOME/.local/state"
        "TEST_PACMAN_STATE=$T_PACMAN"
        "TEST_STUB_DIR=$T_STUB"
        "TEST_TEMPLATES=$T_TEMPLATES"
        "TEST_REAL_STOW=$REAL_STOW"
        "TEST_FONTS=${TEST_FONTS:-1}"
        "TEST_NIRI_FAIL=${TEST_NIRI_FAIL:-0}"
        "TEST_NOCTALIA_FAIL=${TEST_NOCTALIA_FAIL:-0}"
        "TEST_NOCTALIA_RUNNING=${TEST_NOCTALIA_RUNNING:-0}"
        "TEST_NOCTALIA_SET_FAIL=${TEST_NOCTALIA_SET_FAIL:-0}"
        "TEST_NOCTALIA_PALETTE=${TEST_NOCTALIA_PALETTE:-NocturneCrimson}"
        "TEST_NOCTALIA_RESOLVED=${TEST_NOCTALIA_RESOLVED:-dark}"
        "TEST_GIT_PULL_FAIL=${TEST_GIT_PULL_FAIL:-0}"
        "SHELL=${TEST_SHELL:-}"
        "NOCTURNE_BACKUP_RETENTION=${NOCTURNE_BACKUP_RETENTION:-}"
        "LC_ALL=C"
    )
    if [[ ${TEST_KEEP_COLOR:-0} == 1 ]]; then
        env_args+=("TERM=xterm-256color")
    else
        env_args+=("NO_COLOR=1")
    fi
    if [[ -n ${TEST_XDG_CONFIG_HOME:-} ]]; then
        env_args+=("XDG_CONFIG_HOME=$TEST_XDG_CONFIG_HOME")
    fi

    local output rc
    set +e
    output=$(env -i "${env_args[@]}" bash "$REPO_ROOT/install.sh" "$@" 2>&1)
    rc=$?
    set -e
    LAST_OUT=$output
    LAST_RC=$rc
}

run_test() {
    local name=$1 fn=$2
    TOTAL=$((TOTAL + 1))
    local case_dir="$TEST_BASE/case-$TOTAL"
    mkdir -p "$case_dir/home" "$case_dir/stubs" "$case_dir/templates" "$case_dir/pacman"
    printf 'TEST: %s\n' "$name"
    if (
        T_HOME=$case_dir/home
        T_STUB=$case_dir/stubs
        T_TEMPLATES=$case_dir/templates
        T_PACMAN=$case_dir/pacman
        : >"$T_PACMAN/installed"
        setup_stubs
        "$fn"
    ); then
        printf 'PASS: %s\n' "$name"
    else
        printf 'FAIL: %s\n' "$name"
        FAILED=$((FAILED + 1))
    fi
}

test_fresh_minimal_arch() {
    export TEST_FONTS=0
    run_installer
    assert_eq "$LAST_RC" 0 "setup exit code"
    assert_contains "$LAST_OUT" "Packages ready."
    assert_file "$T_PACMAN/sudo.log"
    assert_file "$T_PACMAN/pacman_calls.log"
    local install_line
    install_line=$(grep -- '-Syu' "$T_PACMAN/pacman_calls.log" | head -n 1)
    assert_contains "$install_line" "-Syu --needed --noconfirm"
    assert_contains "$install_line" "niri"
    assert_contains "$install_line" "noctalia"
    assert_contains "$install_line" "stow"
    assert_contains "$install_line" "noto-fonts"
    assert_link_to "$T_HOME/.config/niri/config.kdl" "$REPO_ROOT/stow/niri/.config/niri/config.kdl"
    assert_link_to "$T_HOME/.config/noctalia/config.toml" "$REPO_ROOT/stow/noctalia/.config/noctalia/config.toml"
    assert_link_to "$T_HOME/.config/alacritty/alacritty.toml" "$REPO_ROOT/stow/alacritty/.config/alacritty/alacritty.toml"
    assert_file "$T_PACMAN/systemctl.log"
    assert_absent "$T_HOME/.local/state/nocturne/backups"
    assert_file "$T_HOME/.local/state/nocturne/theme/state"
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/state")" "profile=nocturne-crimson"
    assert_file "$T_HOME/.local/state/nocturne/theme/niri-colors.kdl"
    assert_file "$T_HOME/.local/state/nocturne/theme/alacritty.toml"
    assert_link_to "$T_HOME/.config/noctalia/palettes/NocturneCrimson.json" "$REPO_ROOT/stow/noctalia/.config/noctalia/palettes/NocturneCrimson.json"
}

test_all_installed_skips_pacman() {
    export TEST_FONTS=1
    preinstall_all
    run_installer
    assert_eq "$LAST_RC" 0 "setup exit code"
    assert_no_install_call
    assert_absent "$T_PACMAN/sudo.log"
    assert_link_to "$T_HOME/.config/niri/config.kdl" "$REPO_ROOT/stow/niri/.config/niri/config.kdl"
    assert_link_to "$T_HOME/.config/noctalia/config.toml" "$REPO_ROOT/stow/noctalia/.config/noctalia/config.toml"
}

test_backup_idempotent_uninstall_restore() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.config/niri" "$T_HOME/.config/noctalia" "$T_HOME/.config/alacritty"
    printf 'old niri\n' >"$T_HOME/.config/niri/config.kdl"
    printf 'old noctalia\n' >"$T_HOME/.config/noctalia/config.toml"
    printf 'old alacritty\n' >"$T_HOME/.config/alacritty/alacritty.toml"
    printf 'keep\n' >"$T_HOME/.config/niri/extra.conf"

    run_installer
    assert_eq "$LAST_RC" 0 "setup exit code"
    local backup_root="$T_HOME/.local/state/nocturne/backups"
    local snap
    snap=$(find "$backup_root" -mindepth 1 -maxdepth 1 -type d | head -n 1)
    assert_file "$snap/manifest.tsv"
    assert_file "$snap/.config/niri/config.kdl"
    assert_file "$snap/.config/noctalia/config.toml"
    assert_file "$snap/.config/alacritty/alacritty.toml"
    assert_contains "$(cat "$snap/.config/niri/config.kdl")" "old niri"
    assert_contains "$(cat "$snap/.config/alacritty/alacritty.toml")" "old alacritty"
    assert_link_to "$T_HOME/.config/niri/config.kdl" "$REPO_ROOT/stow/niri/.config/niri/config.kdl"
    assert_link_to "$T_HOME/.config/alacritty/alacritty.toml" "$REPO_ROOT/stow/alacritty/.config/alacritty/alacritty.toml"
    assert_file "$T_HOME/.config/niri/extra.conf"

    run_installer
    assert_eq "$LAST_RC" 0 "second setup exit code"
    local count
    count=$(find "$backup_root" -mindepth 1 -maxdepth 1 -type d | wc -l)
    assert_eq "$count" 1 "backup snapshot count after rerun"

    run_installer uninstall
    assert_eq "$LAST_RC" 0 "uninstall exit code"
    assert_absent "$T_HOME/.config/niri/config.kdl"
    assert_absent "$T_HOME/.config/noctalia"
    assert_absent "$T_HOME/.config/alacritty/alacritty.toml"
    assert_file "$T_HOME/.config/niri/extra.conf"

    run_installer restore
    assert_eq "$LAST_RC" 0 "restore exit code"
    assert_file "$T_HOME/.config/niri/config.kdl"
    [[ ! -L $T_HOME/.config/niri/config.kdl ]] || fail "restored niri config should not be a symlink"
    assert_contains "$(cat "$T_HOME/.config/niri/config.kdl")" "old niri"
    assert_contains "$(cat "$T_HOME/.config/noctalia/config.toml")" "old noctalia"
    assert_contains "$(cat "$T_HOME/.config/alacritty/alacritty.toml")" "old alacritty"
    assert_file "$T_HOME/.config/niri/extra.conf"
}

test_stale_and_folded_symlinks() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.config/niri" "$T_HOME/.config"
    ln -s /tmp/foreign-nocturne-niri "$T_HOME/.config/niri/config.kdl"
    ln -s "$REPO_ROOT/stow/noctalia/.config/noctalia" "$T_HOME/.config/noctalia"

    run_installer
    assert_eq "$LAST_RC" 0 "setup exit code"
    [[ -d $T_HOME/.config/noctalia && ! -L $T_HOME/.config/noctalia ]] || fail "folded symlink should be replaced by a real directory"
    assert_link_to "$T_HOME/.config/niri/config.kdl" "$REPO_ROOT/stow/niri/.config/niri/config.kdl"
    assert_link_to "$T_HOME/.config/noctalia/config.toml" "$REPO_ROOT/stow/noctalia/.config/noctalia/config.toml"

    local snap
    snap=$(find "$T_HOME/.local/state/nocturne/backups" -mindepth 1 -maxdepth 1 -type d | head -n 1)
    assert_contains "$(cat "$snap/manifest.tsv")" "/tmp/foreign-nocturne-niri"
    [[ -L $snap/.config/noctalia ]] || fail "folded directory symlink should be preserved in backup"
}

test_legacy_layout_symlinks_migrate() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.config/niri" "$T_HOME/.local/bin"
    ln -s "$REPO_ROOT/niri/.config/niri/config.kdl" "$T_HOME/.config/niri/config.kdl"
    ln -s "$REPO_ROOT/bin/nocturne" "$T_HOME/.local/bin/nocturne"

    run_installer --skip-packages --no-wizard
    assert_eq "$LAST_RC" 0 "legacy layout migration exit code"
    assert_contains "$LAST_OUT" "Existing configs to back up before linking"
    assert_link_to "$T_HOME/.config/niri/config.kdl" "$REPO_ROOT/stow/niri/.config/niri/config.kdl"
    assert_link_to "$T_HOME/.local/bin/nocturne" "$REPO_ROOT/cli/bin/nocturne"

    local snap
    snap=$(find "$T_HOME/.local/state/nocturne/backups" -mindepth 1 -maxdepth 1 -type d | head -n 1)
    assert_file "$snap/manifest.tsv"
    assert_contains "$(cat "$snap/manifest.tsv")" "$REPO_ROOT/niri/.config/niri/config.kdl"
    assert_contains "$(cat "$snap/manifest.tsv")" "$REPO_ROOT/bin/nocturne"
}

test_validation_failure_rolls_back() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.config/niri"
    printf 'old niri\n' >"$T_HOME/.config/niri/config.kdl"
    TEST_NIRI_FAIL=1 run_installer
    [[ $LAST_RC -ne 0 ]] || fail "setup should fail when niri validation fails"
    assert_file "$T_HOME/.config/niri/config.kdl"
    [[ ! -L $T_HOME/.config/niri/config.kdl ]] || fail "rolled back config should be a regular file"
    assert_contains "$(cat "$T_HOME/.config/niri/config.kdl")" "old niri"
    assert_absent "$T_HOME/.config/noctalia"
    local remaining=0
    if [[ -d $T_HOME/.local/state/nocturne/backups ]]; then
        remaining=$(find "$T_HOME/.local/state/nocturne/backups" -mindepth 1 | wc -l)
    fi
    assert_eq "$remaining" 0 "leftover backup entries after rollback"
}

test_restore_preserves_current_files() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.config/niri"
    printf 'old niri\n' >"$T_HOME/.config/niri/config.kdl"
    run_installer
    assert_eq "$LAST_RC" 0 "setup exit code"

    rm -- "$T_HOME/.config/niri/config.kdl"
    printf 'new current\n' >"$T_HOME/.config/niri/config.kdl"
    run_installer restore
    assert_eq "$LAST_RC" 0 "restore exit code"
    assert_contains "$(cat "$T_HOME/.config/niri/config.kdl")" "old niri"
    local pre_snap
    pre_snap=$(find "$T_HOME/.local/state/nocturne/backups" -mindepth 1 -maxdepth 1 -type d -name '*-pre-restore' | head -n 1)
    [[ -n $pre_snap ]] || fail "expected a pre-restore snapshot"
    assert_file "$pre_snap/.config/niri/config.kdl"
    assert_contains "$(cat "$pre_snap/.config/niri/config.kdl")" "new current"
}

test_restore_without_snapshot_fails() {
    export TEST_FONTS=1
    preinstall_all
    run_installer restore
    [[ $LAST_RC -ne 0 ]] || fail "restore should fail without snapshots"
    assert_contains "$LAST_OUT" "No backup snapshots"
}

test_dry_run_makes_no_changes() {
    export TEST_FONTS=0
    run_installer --dry-run
    assert_eq "$LAST_RC" 0 "dry-run exit code"
    assert_contains "$LAST_OUT" "[dry-run]"
    assert_contains "$LAST_OUT" "pacman -Syu"
    assert_no_install_call
    assert_absent "$T_PACMAN/sudo.log"
    assert_absent "$T_HOME/.config"
    assert_absent "$T_HOME/.local/state/nocturne/theme"
    [[ ! -e $T_STUB/niri ]] || fail "dry-run should not install package commands"
    [[ ! -e $T_STUB/stow ]] || fail "dry-run should not install stow"
}

test_custom_xdg_config_home_rejected() {
    export TEST_FONTS=1
    preinstall_all
    export TEST_XDG_CONFIG_HOME="$T_HOME/custom-config"
    run_installer
    [[ $LAST_RC -ne 0 ]] || fail "setup should reject a custom XDG_CONFIG_HOME"
    assert_contains "$LAST_OUT" "XDG_CONFIG_HOME"
    assert_absent "$T_HOME/custom-config"
    assert_absent "$T_HOME/.config/niri"
    assert_absent "$T_HOME/.config/noctalia"
}

test_non_arch_fallback_with_commands() {
    export TEST_FONTS=1
    rm -- "$T_STUB/pacman"
    preinstall niri
    preinstall noctalia
    preinstall stow
    preinstall alacritty
    preinstall swaylock
    run_installer
    assert_eq "$LAST_RC" 0 "non-Arch setup exit code"
    assert_contains "$LAST_OUT" "pacman not found"
    assert_link_to "$T_HOME/.config/niri/config.kdl" "$REPO_ROOT/stow/niri/.config/niri/config.kdl"
}

test_non_arch_missing_core_fails() {
    export TEST_FONTS=1
    rm -- "$T_STUB/pacman"
    run_installer
    [[ $LAST_RC -ne 0 ]] || fail "non-Arch setup should fail without core commands"
    assert_contains "$LAST_OUT" "Missing required commands"
    assert_absent "$T_HOME/.config/niri"
}

test_skip_packages_installs_dotfiles() {
    export TEST_FONTS=1
    preinstall stow
    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "skip-packages exit code"
    assert_no_install_call
    assert_absent "$T_PACMAN/sudo.log"
    assert_link_to "$T_HOME/.config/niri/config.kdl" "$REPO_ROOT/stow/niri/.config/niri/config.kdl"
}

test_skip_packages_requires_stow() {
    export TEST_FONTS=1
    run_installer --skip-packages
    [[ $LAST_RC -ne 0 ]] || fail "skip-packages should fail without stow"
    assert_contains "$LAST_OUT" "stow is required"
    assert_absent "$T_HOME/.config/niri"
}

test_doctor_is_read_only() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.config/niri"
    printf 'existing\n' >"$T_HOME/.config/niri/config.kdl"
    run_installer doctor
    assert_eq "$LAST_RC" 0 "doctor exit code"
    assert_contains "$LAST_OUT" "Packages"
    assert_contains "$LAST_OUT" "Dotfiles"
    assert_contains "$LAST_OUT" "Theme"
    assert_contains "$LAST_OUT" "not installed"
    [[ ! -L $T_HOME/.config/niri/config.kdl ]] || fail "doctor should not link configs"
    assert_contains "$(cat "$T_HOME/.config/niri/config.kdl")" "existing"
    assert_absent "$T_HOME/.local/state/nocturne/backups"
    assert_absent "$T_PACMAN/systemctl.log"
}

test_theme_set_syncs_noctalia() {
    export TEST_FONTS=1
    preinstall_all
    TEST_NOCTALIA_RUNNING=1 run_installer
    assert_eq "$LAST_RC" 0 "setup exit code"
    assert_file "$T_PACMAN/noctalia.log"
    local log
    log=$(cat "$T_PACMAN/noctalia.log")
    assert_contains "$log" "color-scheme-set custom NocturneCrimson"
    assert_contains "$log" "theme-mode-set dark"
    assert_contains "$LAST_OUT" "Noctalia theme applied: NocturneCrimson, mode dark."
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/niri-colors.kdl")" 'active-color "#EA5367"'
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/alacritty.toml")" 'background = "#0B0E13"'

    local theme_dir="$T_HOME/.local/state/nocturne/theme" file
    for file in niri-colors.kdl alacritty.toml kitty-colors.conf ghostty-colors \
        foot-colors.ini wezterm-colors.lua nvim.lua vim.vim; do
        assert_file "$theme_dir/$file"
        assert_eq "$(stat -c %a "$theme_dir/$file")" 644 "mode of $file"
    done
    assert_contains "$(cat "$theme_dir/kitty-colors.conf")" 'background "#0B0E13"'
    assert_contains "$(cat "$theme_dir/kitty-colors.conf")" 'color1 "#F05A68"'
    assert_contains "$(cat "$theme_dir/ghostty-colors")" 'background = #0B0E13'
    assert_contains "$(cat "$theme_dir/ghostty-colors")" 'palette = 1=#F05A68'
    assert_contains "$(cat "$theme_dir/foot-colors.ini")" 'background=0B0E13'
    assert_contains "$(cat "$theme_dir/foot-colors.ini")" 'regular1=F05A68'
    assert_contains "$(cat "$theme_dir/wezterm-colors.lua")" 'background = "#0B0E13"'
    assert_contains "$(cat "$theme_dir/nvim.lua")" 'set(0, "Normal", { fg = "#E8E4DD", bg = "#0B0E13" })'
    assert_contains "$(cat "$theme_dir/vim.vim")" 'highlight Normal guifg=#E8E4DD guibg=#0B0E13'

    : >"$T_PACMAN/noctalia.log"
    TEST_NOCTALIA_RUNNING=1 run_installer theme set nocturne-monochrome light
    assert_eq "$LAST_RC" 0 "theme set exit code"
    assert_contains "$LAST_OUT" "Theme set to nocturne-monochrome (light, resolved light)."
    assert_contains "$LAST_OUT" "Noctalia palette updated: NocturneMonochrome, mode light."
    assert_eq "$(cat "$T_HOME/.local/state/nocturne/theme/state")" $'profile=nocturne-monochrome\nmode=light\nresolved=light' "theme state"
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/niri-colors.kdl")" 'active-color "#2B3038"'
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/alacritty.toml")" 'background = "#F2F1EE"'
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/alacritty.toml")" 'foreground = "#15171A"'
    assert_contains "$(cat "$theme_dir/kitty-colors.conf")" 'background "#F2F1EE"'
    assert_contains "$(cat "$theme_dir/wezterm-colors.lua")" 'background = "#F2F1EE"'
    log=$(cat "$T_PACMAN/noctalia.log")
    assert_contains "$log" "color-scheme-set custom NocturneMonochrome"
    assert_contains "$log" "theme-mode-set light"

    : >"$T_PACMAN/noctalia.log"
    TEST_NOCTALIA_RUNNING=1 run_installer
    assert_eq "$LAST_RC" 0 "second setup exit code"
    assert_eq "$(cat "$T_HOME/.local/state/nocturne/theme/state")" $'profile=nocturne-monochrome\nmode=light\nresolved=light' "state preserved after setup rerun"
    log=$(cat "$T_PACMAN/noctalia.log")
    assert_contains "$log" "color-scheme-set custom NocturneMonochrome"
    assert_contains "$log" "theme-mode-set light"
    assert_contains "$LAST_OUT" "Noctalia theme applied: NocturneMonochrome, mode light."
}

test_theme_auto_mode() {
    export TEST_FONTS=1
    preinstall_all
    TEST_NOCTALIA_RUNNING=1 TEST_NOCTALIA_RESOLVED=light run_installer theme set nocturne-crimson auto
    assert_eq "$LAST_RC" 0 "theme auto exit code"
    assert_contains "$LAST_OUT" "Theme set to nocturne-crimson (auto, resolved light)."
    assert_contains "$LAST_OUT" "Noctalia palette updated: NocturneCrimson, mode auto."
    assert_contains "$LAST_OUT" "Auto mode: Noctalia follows its day/night schedule."
    assert_eq "$(cat "$T_HOME/.local/state/nocturne/theme/state")" $'profile=nocturne-crimson\nmode=auto\nresolved=light' "auto state"
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/alacritty.toml")" 'background = "#F4EFE8"'
    local log
    log=$(cat "$T_PACMAN/noctalia.log")
    assert_contains "$log" "color-scheme-set custom NocturneCrimson"
    assert_contains "$log" "theme-mode-set auto"
    assert_contains "$log" "theme-mode-get"

    run_installer theme preview
    assert_eq "$LAST_RC" 0 "preview auto exit code"
    assert_contains "$LAST_OUT" "resolved light"
    assert_contains "$LAST_OUT" "#F4EFE8"

    cat >"$T_STUB/date" <<'EOF'
#!/usr/bin/env bash
if [[ ${1:-} == +%H ]]; then
    printf '21\n'
else
    exec /bin/date "$@"
fi
EOF
    chmod +x "$T_STUB/date"
    run_installer theme mode auto
    assert_eq "$LAST_RC" 0 "auto fallback exit code"
    assert_contains "$LAST_OUT" "Noctalia is not running; auto uses the local fallback (dark)"
    assert_eq "$(cat "$T_HOME/.local/state/nocturne/theme/state")" $'profile=nocturne-crimson\nmode=auto\nresolved=dark' "auto fallback state"
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/alacritty.toml")" 'background = "#0B0E13"'
}

test_theme_preview_list_help() {
    export TEST_FONTS=1
    preinstall_all
    run_installer theme list
    assert_eq "$LAST_RC" 0 "list exit code"
    assert_contains "$LAST_OUT" "nocturne-crimson"
    assert_contains "$LAST_OUT" "nocturne-monochrome"
    assert_contains "$LAST_OUT" "Modes: dark, light, auto"

    run_installer theme preview nocturne-crimson dark
    assert_eq "$LAST_RC" 0 "preview exit code"
    assert_contains "$LAST_OUT" "Nocturne Crimson (nocturne-crimson, resolved dark)"
    assert_contains "$LAST_OUT" "#EA5367"
    assert_contains "$LAST_OUT" "#0B0E13"
    [[ $LAST_OUT != *$'\033[48;2;'* ]] || fail "preview should respect NO_COLOR"

    TEST_KEEP_COLOR=1 run_installer theme preview nocturne-monochrome light
    assert_eq "$LAST_RC" 0 "color preview exit code"
    assert_contains "$LAST_OUT" $'\033[48;2;43;48;56m'
    assert_contains "$LAST_OUT" "#2B3038"

    run_installer theme help
    assert_eq "$LAST_RC" 0 "theme help exit code"
    assert_contains "$LAST_OUT" "Usage: ./install.sh theme"

    run_installer theme preview bogus dark
    [[ $LAST_RC -ne 0 ]] || fail "unknown profile should fail"
    assert_contains "$LAST_OUT" "Unknown theme profile: bogus"

    run_installer theme preview nocturne-crimson solar
    [[ $LAST_RC -ne 0 ]] || fail "unknown mode should fail"
    assert_contains "$LAST_OUT" "Unknown theme mode: solar"

    run_installer theme
    assert_eq "$LAST_RC" 0 "theme show default exit code"
    assert_contains "$LAST_OUT" "No saved theme state"
    assert_contains "$LAST_OUT" "Profile: nocturne-crimson (Nocturne Crimson)"
}

test_theme_argument_errors() {
    preinstall_all
    run_installer --skip-packages theme list
    [[ $LAST_RC -ne 0 ]] || fail "--skip-packages should not apply to theme"
    assert_contains "$LAST_OUT" "--skip-packages only applies to setup"

    run_installer theme set
    [[ $LAST_RC -ne 0 ]] || fail "theme set without profile should fail"
    assert_contains "$LAST_OUT" "Usage: ./install.sh theme set"

    run_installer theme mode
    [[ $LAST_RC -ne 0 ]] || fail "theme mode without argument should fail"
    assert_contains "$LAST_OUT" "Usage: ./install.sh theme mode"

    run_installer theme show extra
    [[ $LAST_RC -ne 0 ]] || fail "theme show extra should fail"
    assert_contains "$LAST_OUT" "theme show takes no arguments"

    run_installer theme bogus
    [[ $LAST_RC -ne 0 ]] || fail "unknown theme subcommand should fail"
    assert_contains "$LAST_OUT" "Unknown theme command: bogus"

    run_installer theme set nocturne-crimson solar
    [[ $LAST_RC -ne 0 ]] || fail "theme set unknown mode should fail"
    assert_contains "$LAST_OUT" "Unknown theme mode: solar"
}

test_theme_rollback_and_invalid_state() {
    export TEST_FONTS=1
    preinstall_all
    run_installer theme set nocturne-crimson dark
    assert_eq "$LAST_RC" 0 "initial theme set"
    local theme_dir="$T_HOME/.local/state/nocturne/theme"
    local before_state before_niri before_alacritty
    before_state=$(cat "$theme_dir/state")
    before_niri=$(cat "$theme_dir/niri-colors.kdl")
    before_alacritty=$(cat "$theme_dir/alacritty.toml")

    TEST_NIRI_FAIL=1 run_installer theme set nocturne-monochrome light
    [[ $LAST_RC -ne 0 ]] || fail "theme set should fail when niri validation fails"
    assert_contains "$LAST_OUT" "Generated Niri colors failed validation"
    assert_eq "$(cat "$theme_dir/state")" "$before_state" "state unchanged after failed validation"
    assert_eq "$(cat "$theme_dir/niri-colors.kdl")" "$before_niri" "niri colors unchanged after failed validation"
    assert_eq "$(cat "$theme_dir/alacritty.toml")" "$before_alacritty" "alacritty colors unchanged after failed validation"
    local leftovers
    leftovers=$(find "$theme_dir" -maxdepth 1 -name '.render.*' | wc -l)
    assert_eq "$leftovers" 0 "no temporary render directories left behind"

    run_installer theme mode light
    assert_eq "$LAST_RC" 0 "theme mode light"
    assert_contains "$LAST_OUT" "Noctalia is not running; only generated theme files were updated"
    assert_contains "$(cat "$theme_dir/state")" "mode=light"
    assert_contains "$(cat "$theme_dir/state")" "resolved=light"
    assert_contains "$(cat "$theme_dir/alacritty.toml")" 'background = "#F4EFE8"'

    printf 'profile=nocturne-crimson\nmode=wrong\nresolved=light\n' >"$theme_dir/state"
    run_installer theme show
    assert_eq "$LAST_RC" 0 "show with invalid state"
    assert_contains "$LAST_OUT" "Theme state is invalid"
    assert_contains "$LAST_OUT" "Profile: nocturne-crimson (Nocturne Crimson)"

    run_installer theme mode dark
    assert_eq "$LAST_RC" 0 "mode after invalid state falls back to default profile"
    assert_contains "$LAST_OUT" "Ignoring invalid theme state; using default profile nocturne-crimson."
    assert_eq "$(cat "$theme_dir/state")" $'profile=nocturne-crimson\nmode=dark\nresolved=dark' "state repaired"
}

test_theme_dry_run_and_set_failure() {
    export TEST_FONTS=1
    preinstall_all
    TEST_NOCTALIA_RUNNING=1 run_installer --dry-run theme set nocturne-monochrome light
    assert_eq "$LAST_RC" 0 "theme dry-run exit code"
    assert_contains "$LAST_OUT" "[dry-run] write"
    assert_contains "$LAST_OUT" "theme would be set to nocturne-monochrome (light, resolved light)"
    assert_absent "$T_HOME/.local/state/nocturne/theme"
    assert_absent "$T_PACMAN/noctalia.log"

    TEST_NOCTALIA_RUNNING=1 TEST_NOCTALIA_SET_FAIL=1 run_installer theme set nocturne-monochrome light
    assert_eq "$LAST_RC" 0 "theme set should succeed when Noctalia set fails"
    assert_contains "$LAST_OUT" "Could not update the Noctalia runtime palette."
    assert_contains "$LAST_OUT" "Noctalia runtime was not updated; generated theme files are ready."
    assert_eq "$(cat "$T_HOME/.local/state/nocturne/theme/state")" $'profile=nocturne-monochrome\nmode=light\nresolved=light' "state saved despite IPC failure"
}

test_catalog_parsing_and_cli() {
    local counts aur_count dup_root="$T_HOME/catalog-dup"
    counts=$(
        export NOCTURNE_ROOT="$REPO_ROOT"
        # shellcheck source=/dev/null
        source "$REPO_ROOT/lib/common.sh"
        # shellcheck source=/dev/null
        source "$REPO_ROOT/lib/catalog.sh"
        catalog_load
        printf '%s %s\n' "${#CATALOG_GROUP_IDS[@]}" "${#CATALOG_PACKAGE_NAMES[@]}"
    )
    assert_eq "$counts" "21 135" "catalog group and package counts"
    aur_count=$(
        export NOCTURNE_ROOT="$REPO_ROOT"
        # shellcheck source=/dev/null
        source "$REPO_ROOT/lib/common.sh"
        # shellcheck source=/dev/null
        source "$REPO_ROOT/lib/catalog.sh"
        # shellcheck source=/dev/null
        source "$REPO_ROOT/lib/catalog-query.sh"
        catalog_load
        catalog_aur_packages | wc -l | tr -d ' '
    )
    assert_eq "$aur_count" "11" "AUR package count"

    mkdir -p "$dup_root/data/catalog"
    printf 'g\tGroup\tDescription\ng\tOther\tDuplicate\n' >"$dup_root/data/catalog/groups.tsv"
    printf 'pkg\tofficial\tg\tPackage\n' >"$dup_root/data/catalog/packages.tsv"
    if (
        export NOCTURNE_ROOT="$dup_root"
        # shellcheck source=/dev/null
        source "$REPO_ROOT/lib/common.sh"
        # shellcheck source=/dev/null
        source "$REPO_ROOT/lib/catalog.sh"
        catalog_load
    ) >"$T_PACMAN/catalog_dup_group.log" 2>&1; then
        fail "duplicate group should fail catalog load"
    fi
    assert_contains "$(cat "$T_PACMAN/catalog_dup_group.log")" "Duplicate catalog group: g"

    printf 'g\tGroup\tDescription\n' >"$dup_root/data/catalog/groups.tsv"
    printf 'pkg\tofficial\tg\tFirst\npkg\tofficial\tg\tSecond\n' >"$dup_root/data/catalog/packages.tsv"
    if (
        export NOCTURNE_ROOT="$dup_root"
        # shellcheck source=/dev/null
        source "$REPO_ROOT/lib/common.sh"
        # shellcheck source=/dev/null
        source "$REPO_ROOT/lib/catalog.sh"
        catalog_load
    ) >"$T_PACMAN/catalog_dup_package.log" 2>&1; then
        fail "duplicate package should fail catalog load"
    fi
    assert_contains "$(cat "$T_PACMAN/catalog_dup_package.log")" "Duplicate catalog package: pkg"

    printf 'pkg\tunknown\tg\tBad source\n' >"$dup_root/data/catalog/packages.tsv"
    if (
        export NOCTURNE_ROOT="$dup_root"
        # shellcheck source=/dev/null
        source "$REPO_ROOT/lib/common.sh"
        # shellcheck source=/dev/null
        source "$REPO_ROOT/lib/catalog.sh"
        catalog_load
    ) >"$T_PACMAN/catalog_bad_source.log" 2>&1; then
        fail "unknown package source should fail catalog load"
    fi
    assert_contains "$(cat "$T_PACMAN/catalog_bad_source.log")" "Unknown source for catalog package pkg: unknown"

    run_installer catalog
    assert_eq "$LAST_RC" 0 "catalog exit code"
    assert_contains "$LAST_OUT" "Package Catalog"
    assert_contains "$LAST_OUT" "Security recon"

    run_installer catalog brave
    assert_eq "$LAST_RC" 0 "catalog search exit code"
    assert_contains "$LAST_OUT" "brave-bin"
    assert_contains "$LAST_OUT" "[AUR]"

    run_installer catalog no-such-package
    assert_eq "$LAST_RC" 0 "catalog empty search exit code"
    assert_contains "$LAST_OUT" "No packages match: no-such-package"
}

test_optional_components_link_and_theme_files() {
    export TEST_FONTS=1
    preinstall_all
    local pkg file theme_dir
    for pkg in kitty ghostty foot wezterm zsh fish starship btop fastfetch \
        zed code vscodium-bin neovim helix vim emacs sublime-text-4; do
        preinstall "$pkg"
    done
    run_installer --skip-packages --components all
    assert_eq "$LAST_RC" 0 "all components setup exit code"
    assert_contains "$LAST_OUT" "Selected components: niri,noctalia,alacritty,kitty,ghostty,foot,wezterm,bash,zsh,fish,starship,btop,fastfetch,zed,code,vscodium,neovim,helix,vim,emacs,sublime-text"

    assert_link_to "$T_HOME/.config/kitty/kitty.conf" "$REPO_ROOT/stow/kitty/.config/kitty/kitty.conf"
    assert_link_to "$T_HOME/.config/ghostty/config" "$REPO_ROOT/stow/ghostty/.config/ghostty/config"
    assert_link_to "$T_HOME/.config/foot/foot.ini" "$REPO_ROOT/stow/foot/.config/foot/foot.ini"
    assert_link_to "$T_HOME/.config/wezterm/wezterm.lua" "$REPO_ROOT/stow/wezterm/.config/wezterm/wezterm.lua"
    assert_link_to "$T_HOME/.bashrc" "$REPO_ROOT/stow/bash/.bashrc"
    assert_link_to "$T_HOME/.zshrc" "$REPO_ROOT/stow/zsh/.zshrc"
    assert_link_to "$T_HOME/.config/fish/config.fish" "$REPO_ROOT/stow/fish/.config/fish/config.fish"
    assert_link_to "$T_HOME/.config/starship.toml" "$REPO_ROOT/stow/starship/.config/starship.toml"
    assert_link_to "$T_HOME/.config/btop/btop.conf" "$REPO_ROOT/stow/btop/.config/btop/btop.conf"
    assert_link_to "$T_HOME/.config/btop/themes/nocturne.theme" "$REPO_ROOT/stow/btop/.config/btop/themes/nocturne.theme"
    assert_link_to "$T_HOME/.config/fastfetch/config.jsonc" "$REPO_ROOT/stow/fastfetch/.config/fastfetch/config.jsonc"
    assert_link_to "$T_HOME/.config/zed/settings.json" "$REPO_ROOT/stow/zed/.config/zed/settings.json"
    assert_link_to "$T_HOME/.config/zed/keymap.json" "$REPO_ROOT/stow/zed/.config/zed/keymap.json"
    assert_link_to "$T_HOME/.config/zed/themes/nocturne-crimson.json" "$REPO_ROOT/stow/zed/.config/zed/themes/nocturne-crimson.json"
    assert_link_to "$T_HOME/.config/Code/User/settings.json" "$REPO_ROOT/stow/code/.config/Code/User/settings.json"
    assert_link_to "$T_HOME/.config/Code/User/keybindings.json" "$REPO_ROOT/stow/code/.config/Code/User/keybindings.json"
    assert_link_to "$T_HOME/.config/VSCodium/User/settings.json" "$REPO_ROOT/stow/vscodium/.config/VSCodium/User/settings.json"
    assert_link_to "$T_HOME/.config/VSCodium/User/keybindings.json" "$REPO_ROOT/stow/vscodium/.config/VSCodium/User/keybindings.json"
    assert_link_to "$T_HOME/.config/nvim/init.lua" "$REPO_ROOT/stow/neovim/.config/nvim/init.lua"
    assert_link_to "$T_HOME/.config/helix/config.toml" "$REPO_ROOT/stow/helix/.config/helix/config.toml"
    assert_link_to "$T_HOME/.config/helix/themes/nocturne.toml" "$REPO_ROOT/stow/helix/.config/helix/themes/nocturne.toml"
    assert_link_to "$T_HOME/.config/vim/vimrc" "$REPO_ROOT/stow/vim/.config/vim/vimrc"
    assert_link_to "$T_HOME/.config/emacs/init.el" "$REPO_ROOT/stow/emacs/.config/emacs/init.el"
    assert_link_to "$T_HOME/.config/emacs/themes/nocturne-crimson-theme.el" "$REPO_ROOT/stow/emacs/.config/emacs/themes/nocturne-crimson-theme.el"
    assert_link_to "$T_HOME/.config/sublime-text/Packages/User/Preferences.sublime-settings" "$REPO_ROOT/stow/sublime-text/.config/sublime-text/Packages/User/Preferences.sublime-settings"
    assert_link_to "$T_HOME/.config/sublime-text/Packages/User/Nocturne.sublime-color-scheme" "$REPO_ROOT/stow/sublime-text/.config/sublime-text/Packages/User/Nocturne.sublime-color-scheme"

    theme_dir="$T_HOME/.local/state/nocturne/theme"
    for file in niri-colors.kdl alacritty.toml kitty-colors.conf ghostty-colors \
        foot-colors.ini wezterm-colors.lua nvim.lua vim.vim; do
        assert_file "$theme_dir/$file"
        assert_eq "$(stat -c %a "$theme_dir/$file")" 644 "mode of $file"
    done
    assert_contains "$(cat "$theme_dir/kitty-colors.conf")" 'background "#0B0E13"'
    assert_contains "$(cat "$theme_dir/ghostty-colors")" 'background = #0B0E13'
    assert_contains "$(cat "$theme_dir/foot-colors.ini")" 'background=0B0E13'
    assert_contains "$(cat "$theme_dir/wezterm-colors.lua")" 'background = "#0B0E13"'
    assert_contains "$(cat "$theme_dir/nvim.lua")" 'set(0, "Normal", { fg = "#E8E4DD", bg = "#0B0E13" })'
    assert_contains "$(cat "$theme_dir/vim.vim")" 'highlight Normal guifg=#E8E4DD guibg=#0B0E13'

    run_installer uninstall
    assert_eq "$LAST_RC" 0 "uninstall optional components exit code"
    assert_absent "$T_HOME/.config/kitty/kitty.conf"
    assert_absent "$T_HOME/.config/wezterm/wezterm.lua"
    assert_absent "$T_HOME/.bashrc"
    assert_absent "$T_HOME/.config/nvim/init.lua"
    assert_absent "$T_HOME/.config/sublime-text/Packages/User/Nocturne.sublime-color-scheme"
}

test_shell_starter_configs_and_path() {
    export TEST_FONTS=1
    preinstall_all
    preinstall zsh
    preinstall fish
    run_installer --skip-packages --components bash,zsh,fish
    assert_eq "$LAST_RC" 0 "shell components setup exit code"
    assert_link_to "$T_HOME/.bashrc" "$REPO_ROOT/stow/bash/.bashrc"
    assert_link_to "$T_HOME/.zshrc" "$REPO_ROOT/stow/zsh/.zshrc"
    assert_link_to "$T_HOME/.config/fish/config.fish" "$REPO_ROOT/stow/fish/.config/fish/config.fish"
    assert_absent "$T_HOME/.config/niri/config.kdl"
    assert_contains "$(cat "$T_HOME/.bashrc")" "export PATH=\"\$HOME/.local/bin:\$PATH\""
    assert_contains "$(cat "$T_HOME/.bashrc")" 'starship init bash'
    assert_contains "$(cat "$T_HOME/.bashrc")" 'zoxide init bash'
    assert_contains "$(cat "$T_HOME/.bashrc")" 'fzf --bash'
    assert_contains "$(cat "$T_HOME/.zshrc")" "path=(\"\$HOME/.local/bin\" \$path)"
    assert_contains "$(cat "$T_HOME/.zshrc")" 'starship init zsh'
    assert_contains "$(cat "$T_HOME/.zshrc")" 'zoxide init zsh'
    assert_contains "$(cat "$T_HOME/.zshrc")" 'fzf --zsh'
    assert_contains "$(cat "$T_HOME/.config/fish/config.fish")" "fish_add_path --global \$HOME/.local/bin"
    assert_contains "$(cat "$T_HOME/.config/fish/config.fish")" 'starship init fish | source'
    assert_contains "$(cat "$T_HOME/.config/fish/config.fish")" 'zoxide init fish | source'
    assert_contains "$(cat "$T_HOME/.config/fish/config.fish")" 'fzf --fish | source'
    assert_contains "$LAST_OUT" "Skipping PATH block in $T_HOME/.bashrc: it is a symlink and is left untouched."
    assert_contains "$LAST_OUT" "Skipping PATH block in $T_HOME/.zshrc: it is a symlink and is left untouched."
    assert_file "$T_HOME/.config/fish/conf.d/nocturne-path.fish"
    assert_contains "$(cat "$T_HOME/.config/fish/conf.d/nocturne-path.fish")" "fish_add_path --global \$HOME/.local/bin"
    local state_file="$T_HOME/.local/state/nocturne/path-blocks.tsv"
    assert_file "$state_file"
    assert_eq "$(wc -l <"$state_file")" 1 "PATH block state records only fish"
    assert_contains "$(cat "$state_file")" ".config/fish/conf.d/nocturne-path.fish"

    run_installer --skip-packages --components bash,zsh,fish
    assert_eq "$LAST_RC" 0 "shell components rerun exit code"
}

test_component_requires_package_or_selection() {
    export TEST_FONTS=1
    preinstall_all
    run_installer --skip-packages --components ghostty
    [[ $LAST_RC -ne 0 ]] || fail "unavailable component should fail"
    assert_contains "$LAST_OUT" "Component ghostty is not available: package ghostty is not installed or selected"
    assert_absent "$T_HOME/.config/ghostty"

    run_installer --packages kitty --components kitty --dry-run
    assert_eq "$LAST_RC" 0 "selected package makes component available"
    assert_contains "$LAST_OUT" "Selected components: kitty"
}

test_scripted_wizard_component_picker() {
    printf '%s\n' '' '+kitty' 'done' 'core,kitty,ghostty' '' 'y' >"$T_PACMAN/wizard.in"
    run_installer --wizard --skip-packages --dry-run <"$T_PACMAN/wizard.in"
    assert_eq "$LAST_RC" 0 "wizard exit code"
    assert_contains "$LAST_OUT" "Nocturne Installer Wizard"
    assert_contains "$LAST_OUT" "Optional official packages: kitty"
    assert_contains "$LAST_OUT" "Skipping component ghostty: package ghostty is not installed or selected"
    assert_contains "$LAST_OUT" "Dotfile components: niri,noctalia,alacritty,kitty"
    assert_contains "$LAST_OUT" "Dry run: no packages, files, or profiles will be changed."
    assert_absent "$T_HOME/.config"
}

test_aur_wizard_selection() {
    export TEST_FONTS=1
    preinstall stow
    printf '%s\n' '' 'search brave' '1' 'done' 'core' 'yay' 'n' '' 'y' >"$T_PACMAN/aur-wizard.in"
    run_installer --wizard --skip-packages <"$T_PACMAN/aur-wizard.in"
    assert_eq "$LAST_RC" 0 "AUR wizard exit code"
    assert_contains "$LAST_OUT" 'Matches for "brave":'
    assert_contains "$LAST_OUT" "brave-bin"
    assert_contains "$LAST_OUT" "[AUR]"
    assert_contains "$LAST_OUT" "AUR helper yay is not installed."
    assert_contains "$LAST_OUT" "AUR packages will be skipped because yay is not installed."
    assert_contains "$LAST_OUT" "Optional AUR packages: brave-bin"
    assert_file "$T_HOME/.local/bin/nocturne"
}

test_aur_default_paru_bootstrap_dry_run() {
    export TEST_FONTS=1
    preinstall_all
    run_installer --packages brave-bin --dry-run
    assert_eq "$LAST_RC" 0 "AUR dry-run exit code"
    assert_contains "$LAST_OUT" "Missing AUR packages: brave-bin"
    assert_contains "$LAST_OUT" "https://aur.archlinux.org/paru.git"
    assert_contains "$LAST_OUT" "makepkg -si --noconfirm"
    assert_contains "$LAST_OUT" "paru -S --needed --noconfirm brave-bin"
    assert_absent "$T_HOME/.local/bin/nocturne"
}

test_aur_install_with_selected_helper() {
    export TEST_FONTS=1
    preinstall_all
    cat >"$T_STUB/yay" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$TEST_PACMAN_STATE/yay.log"
for arg in "$@"; do
    case "$arg" in
        -*) ;;
        *) grep -qxF -- "$arg" "$TEST_PACMAN_STATE/installed" || printf '%s\n' "$arg" >> "$TEST_PACMAN_STATE/installed" ;;
    esac
done
exit 0
EOF
    chmod +x "$T_STUB/yay"
    run_installer --packages brave-bin --aur-helper yay
    assert_eq "$LAST_RC" 0 "AUR install exit code"
    assert_contains "$LAST_OUT" "Missing AUR packages: brave-bin"
    assert_contains "$LAST_OUT" "Installing AUR packages with yay: brave-bin"
    assert_contains "$LAST_OUT" "AUR packages ready."
    assert_file "$T_PACMAN/yay.log"
    assert_contains "$(cat "$T_PACMAN/yay.log")" "-S --needed --noconfirm brave-bin"
    assert_link_to "$T_HOME/.config/niri/config.kdl" "$REPO_ROOT/stow/niri/.config/niri/config.kdl"
}

test_profiles_save_load_delete() {
    export TEST_FONTS=1
    preinstall_all
    run_installer --packages kitty,starship --components core \
        --aur-helper yay --backup-retention 5 --save-profile workstation
    assert_eq "$LAST_RC" 0 "profile save setup exit code"
    local profile_file="$T_HOME/.config/nocturne/install.conf"
    assert_file "$profile_file"
    local content
    content=$(cat "$profile_file")
    assert_contains "$content" "[profile workstation]"
    assert_contains "$content" "packages=kitty,starship"
    assert_contains "$content" "components=niri,noctalia,alacritty"
    assert_contains "$content" "aur_helper=yay"
    assert_contains "$content" "backup_retention=5"

    run_installer profile list
    assert_eq "$LAST_RC" 0 "profile list exit code"
    assert_contains "$LAST_OUT" "workstation"

    run_installer profile show workstation
    assert_eq "$LAST_RC" 0 "profile show exit code"
    assert_contains "$LAST_OUT" "Packages: kitty,starship"
    assert_contains "$LAST_OUT" "Components: niri,noctalia,alacritty"
    assert_contains "$LAST_OUT" "AUR helper: yay"
    assert_contains "$LAST_OUT" "Backup retention: 5"

    run_installer --skip-packages --profile workstation --dry-run
    assert_eq "$LAST_RC" 0 "profile load exit code"
    assert_contains "$LAST_OUT" "Selected official packages: kitty,starship"
    assert_contains "$LAST_OUT" "Selected components: niri,noctalia,alacritty"
    assert_contains "$LAST_OUT" "Backup retention: 5 snapshot(s)"

    run_installer profile delete workstation
    assert_eq "$LAST_RC" 0 "profile delete exit code"
    assert_contains "$LAST_OUT" "Deleted install profile: workstation"
    run_installer profile list
    assert_contains "$LAST_OUT" "No install profiles saved"
}

test_doctor_optional_packages() {
    export TEST_FONTS=1
    preinstall_all
    cat >"$T_STUB/yay" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
    chmod +x "$T_STUB/yay"
    printf 'brave-bin\n' >>"$T_PACMAN/installed"
    run_installer doctor
    assert_eq "$LAST_RC" 0 "doctor exit code"
    assert_contains "$LAST_OUT" "AUR helper: yay"
    assert_contains "$LAST_OUT" "AUR helper: paru not installed"
    assert_contains "$LAST_OUT" "No optional packages selected for this check."
    assert_contains "$LAST_OUT" "Catalog packages installed: 1 of 135"
}

test_update_reapplies_profile() {
    export TEST_FONTS=1
    preinstall_all
    run_installer --packages kitty --components core --save-profile default
    assert_eq "$LAST_RC" 0 "default profile setup exit code"
    : >"$T_PACMAN/git.log"

    run_installer update
    assert_eq "$LAST_RC" 0 "update exit code"
    assert_contains "$LAST_OUT" "Repository updated."
    assert_contains "$LAST_OUT" "Selected official packages: kitty"
    assert_contains "$LAST_OUT" "Dotfiles installed."
    assert_contains "$(cat "$T_PACMAN/git.log")" "pull --ff-only"

    TEST_GIT_PULL_FAIL=1 run_installer update
    [[ $LAST_RC -ne 0 ]] || fail "update should fail when pull fails"
    assert_contains "$LAST_OUT" "git pull --ff-only failed. Nothing was reapplied."
}

test_non_tty_fallback_and_wizard_eof() {
    run_installer --dry-run </dev/null
    assert_eq "$LAST_RC" 0 "non-TTY setup exit code"
    [[ $LAST_OUT != *"Nocturne Installer Wizard"* ]] || fail "non-TTY setup should not open the wizard"
    assert_contains "$LAST_OUT" "Selected components: niri,noctalia,alacritty"
    assert_contains "$LAST_OUT" "Next steps:"
    assert_absent "$T_HOME/.config"

    run_installer --wizard --skip-packages </dev/null
    assert_eq "$LAST_RC" 0 "wizard EOF exit code"
    assert_contains "$LAST_OUT" "Aborted. No changes made."
    assert_absent "$T_HOME/.config"
}

test_path_blocks_and_uninstall_ownership() {
    export TEST_FONTS=1
    preinstall stow
    printf "alias ll='ls -l'\n" >"$T_HOME/.bashrc"
    run_installer --skip-packages --components core
    assert_eq "$LAST_RC" 0 "setup exit code"
    local bashrc="$T_HOME/.bashrc"
    local state_dir="$T_HOME/.local/state/nocturne"
    assert_contains "$(cat "$bashrc")" "alias ll='ls -l'"
    assert_contains "$(cat "$bashrc")" "# >>> nocturne path >>>"
    # shellcheck disable=SC2016 # Assert the literal snippet written to the rc file.
    assert_contains "$(cat "$bashrc")" 'export PATH="$HOME/.local/bin:$PATH"'
    assert_link_to "$T_HOME/.local/bin/nocturne" "$REPO_ROOT/cli/bin/nocturne"
    assert_link_to "$T_HOME/.local/share/bash-completion/completions/nocturne" \
        "$REPO_ROOT/cli/completions/nocturne.bash"
    assert_link_to "$T_HOME/.local/share/zsh/site-functions/_nocturne" \
        "$REPO_ROOT/cli/completions/_nocturne"
    assert_link_to "$T_HOME/.local/share/fish/completions/nocturne.fish" \
        "$REPO_ROOT/cli/completions/nocturne.fish"
    assert_file "$state_dir/path-blocks.tsv"
    assert_file "$state_dir/shell-backups/.bashrc.bak"
    assert_contains "$(cat "$state_dir/shell-backups/.bashrc.bak")" "alias ll='ls -l'"

    run_installer --skip-packages --components core
    assert_eq "$LAST_RC" 0 "idempotent setup exit code"
    local block_count
    block_count=$(grep -cFx -- '# >>> nocturne path >>>' "$bashrc")
    assert_eq "$block_count" 1 "bash PATH block count"

    TEST_SHELL=/usr/bin/fish run_installer --skip-packages --components core
    assert_eq "$LAST_RC" 0 "fish PATH setup exit code"
    local fish_file="$T_HOME/.config/fish/conf.d/nocturne-path.fish"
    assert_file "$fish_file"
    # shellcheck disable=SC2016 # Assert the literal snippet written to the fish file.
    assert_contains "$(cat "$fish_file")" 'fish_add_path --global $HOME/.local/bin'
    local state_lines
    state_lines=$(wc -l <"$state_dir/path-blocks.tsv")
    assert_eq "$state_lines" 2 "PATH block state records"

    rm -- "$T_HOME/.local/bin/nocturne"
    printf 'user wrapper\n' >"$T_HOME/.local/bin/nocturne"
    run_installer uninstall
    assert_eq "$LAST_RC" 0 "uninstall exit code"
    assert_contains "$(cat "$bashrc")" "alias ll='ls -l'"
    [[ $(cat "$bashrc") != *"# >>> nocturne path >>>"* ]] || fail "uninstall should remove the bash PATH block"
    assert_absent "$fish_file"
    assert_absent "$state_dir/path-blocks.tsv"
    assert_absent "$T_HOME/.local/share/bash-completion/completions/nocturne"
    assert_absent "$T_HOME/.local/share/zsh/site-functions/_nocturne"
    assert_absent "$T_HOME/.local/share/fish/completions/nocturne.fish"
    assert_file "$T_HOME/.local/bin/nocturne"
    assert_contains "$(cat "$T_HOME/.local/bin/nocturne")" "user wrapper"
}

test_prune_rotation() {
    local backup_root="$T_HOME/.local/state/nocturne/backups"
    local name
    for name in 20260101-000001 20260102-000001 20260103-000001 20260103-000002-pre-restore; do
        mkdir -p "$backup_root/$name/.config/niri"
        printf 'file\t.config/niri/config.kdl\t-\n' >"$backup_root/$name/manifest.tsv"
        printf '%s\n' "$name" >"$backup_root/$name/.config/niri/config.kdl"
    done
    mkdir -p "$backup_root/not-a-snapshot"

    run_installer prune 2
    assert_eq "$LAST_RC" 0 "prune exit code"
    assert_absent "$backup_root/20260101-000001"
    assert_absent "$backup_root/20260102-000001"
    assert_file "$backup_root/20260103-000001/manifest.tsv"
    assert_file "$backup_root/20260103-000002-pre-restore/manifest.tsv"
    assert_dir "$backup_root/not-a-snapshot"

    run_installer --dry-run prune 1
    assert_eq "$LAST_RC" 0 "prune dry-run exit code"
    assert_contains "$LAST_OUT" "[dry-run] prune backup snapshot $backup_root/20260103-000001"
    assert_file "$backup_root/20260103-000001/manifest.tsv"

    run_installer prune 1
    assert_eq "$LAST_RC" 0 "prune final exit code"
    assert_absent "$backup_root/20260103-000001"
    assert_file "$backup_root/20260103-000002-pre-restore/manifest.tsv"
    assert_dir "$backup_root/not-a-snapshot"

    run_installer prune 0
    [[ $LAST_RC -ne 0 ]] || fail "prune 0 should fail"
    assert_contains "$LAST_OUT" "Backup retention must be a positive integer: 0"
}

test_restore_retention_and_ownership() {
    export TEST_FONTS=1
    preinstall stow
    mkdir -p "$T_HOME/.config/niri" "$T_HOME/.config/alacritty"
    printf 'old niri\n' >"$T_HOME/.config/niri/config.kdl"
    run_installer --skip-packages --components core --backup-retention 1
    assert_eq "$LAST_RC" 0 "setup exit code"
    local backup_root="$T_HOME/.local/state/nocturne/backups"
    local snap
    snap=$(find "$backup_root" -mindepth 1 -maxdepth 1 -type d | head -n 1)
    [[ -n $snap ]] || fail "expected setup backup snapshot"

    rm -- "$T_HOME/.config/niri/config.kdl"
    printf 'current niri\n' >"$T_HOME/.config/niri/config.kdl"
    rm -- "$T_HOME/.config/alacritty/alacritty.toml"
    ln -s /tmp/foreign-alacritty "$T_HOME/.config/alacritty/alacritty.toml"

    NOCTURNE_BACKUP_RETENTION=1 run_installer restore
    assert_eq "$LAST_RC" 0 "restore exit code"
    assert_contains "$(cat "$T_HOME/.config/niri/config.kdl")" "old niri"
    [[ ! -L $T_HOME/.config/niri/config.kdl ]] || fail "restored niri config must not be a symlink"
    local pre_snap
    pre_snap=$(find "$backup_root" -mindepth 1 -maxdepth 1 -type d -name '*-pre-restore' | head -n 1)
    [[ -n $pre_snap ]] || fail "expected a pre-restore snapshot"
    assert_contains "$(cat "$pre_snap/.config/niri/config.kdl")" "current niri"
    [[ -L $T_HOME/.config/alacritty/alacritty.toml ]] || fail "foreign symlink should remain"
    assert_eq "$(readlink "$T_HOME/.config/alacritty/alacritty.toml")" "/tmp/foreign-alacritty" "foreign symlink target"
    local count
    count=$(find "$backup_root" -mindepth 1 -maxdepth 1 -type d | wc -l)
    assert_eq "$count" 2 "restore keeps source and pre-restore snapshots"
    assert_file "$snap/manifest.tsv"
}

run_test "fresh minimal Arch installs packages and dotfiles" test_fresh_minimal_arch
run_test "all packages installed skips pacman install" test_all_installed_skips_pacman
run_test "backup, idempotent rerun, uninstall, restore" test_backup_idempotent_uninstall_restore
run_test "stale symlink and folded directory symlink" test_stale_and_folded_symlinks
run_test "legacy layout symlinks migrate" test_legacy_layout_symlinks_migrate
run_test "validation failure rolls back" test_validation_failure_rolls_back
run_test "restore preserves current files" test_restore_preserves_current_files
run_test "restore without snapshot fails" test_restore_without_snapshot_fails
run_test "dry-run makes no changes" test_dry_run_makes_no_changes
run_test "custom XDG_CONFIG_HOME rejected" test_custom_xdg_config_home_rejected
run_test "non-Arch fallback works with commands" test_non_arch_fallback_with_commands
run_test "non-Arch fallback fails without core commands" test_non_arch_missing_core_fails
run_test "skip-packages installs dotfiles only" test_skip_packages_installs_dotfiles
run_test "skip-packages requires stow" test_skip_packages_requires_stow
run_test "doctor is read-only" test_doctor_is_read_only
run_test "theme set syncs Noctalia and preserves state" test_theme_set_syncs_noctalia
run_test "theme auto mode uses Noctalia and local fallback" test_theme_auto_mode
run_test "theme preview, list, help, and validation" test_theme_preview_list_help
run_test "theme argument errors" test_theme_argument_errors
run_test "theme rollback and invalid state" test_theme_rollback_and_invalid_state
run_test "theme dry-run and Noctalia failure" test_theme_dry_run_and_set_failure
run_test "catalog parsing and CLI" test_catalog_parsing_and_cli
run_test "optional components link and theme files" test_optional_components_link_and_theme_files
run_test "shell starter configs and PATH blocks" test_shell_starter_configs_and_path
run_test "component requires package or selection" test_component_requires_package_or_selection
run_test "scripted wizard component picker" test_scripted_wizard_component_picker
run_test "AUR wizard selection" test_aur_wizard_selection
run_test "AUR default paru bootstrap dry-run" test_aur_default_paru_bootstrap_dry_run
run_test "AUR install with selected helper" test_aur_install_with_selected_helper
run_test "profiles save, load, delete" test_profiles_save_load_delete
run_test "doctor reports optional packages" test_doctor_optional_packages
run_test "update reapplies profile" test_update_reapplies_profile
run_test "non-TTY fallback and wizard EOF" test_non_tty_fallback_and_wizard_eof
run_test "PATH blocks and uninstall ownership" test_path_blocks_and_uninstall_ownership
run_test "prune rotation safety" test_prune_rotation
run_test "restore retention and ownership" test_restore_retention_and_ownership

printf '\n%d tests, %d failed\n' "$TOTAL" "$FAILED"
if ((FAILED > 0)); then
    exit 1
fi
