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
if [[ ${1:-} == config && ${2:-} == validate && ${TEST_NOCTALIA_FAIL:-0} == 1 ]]; then
    printf 'noctalia: simulated validation error\n' >&2
    exit 1
fi
exit 0
EOF
    chmod +x "$T_TEMPLATES/noctalia"

    cat >"$T_TEMPLATES/stow" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
target=""
packages=()
while (($#)); do
    case "$1" in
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
    while IFS= read -r -d '' src; do
        rel=${src#"$pkg"/}
        dest="$target/$rel"
        mkdir -p "$(dirname "$dest")"
        ln -sfn "$(readlink -f "$src")" "$dest"
    done < <(find "$pkg" -type f -print0)
done
EOF
    chmod +x "$T_TEMPLATES/stow"

    local name
    for name in uwsm alacritty swaylock xwayland-satellite pipewire pipewire-pulse wpctl playerctl; do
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
        "NO_COLOR=1"
        "LC_ALL=C"
    )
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
    assert_link_to "$T_HOME/.config/niri/config.kdl" "$REPO_ROOT/niri/.config/niri/config.kdl"
    assert_link_to "$T_HOME/.config/noctalia/config.toml" "$REPO_ROOT/noctalia/.config/noctalia/config.toml"
    assert_file "$T_PACMAN/systemctl.log"
    assert_absent "$T_HOME/.local/state/nocturne/backups"
}

test_all_installed_skips_pacman() {
    export TEST_FONTS=1
    preinstall_all
    run_installer
    assert_eq "$LAST_RC" 0 "setup exit code"
    assert_no_install_call
    assert_absent "$T_PACMAN/sudo.log"
    assert_link_to "$T_HOME/.config/niri/config.kdl" "$REPO_ROOT/niri/.config/niri/config.kdl"
    assert_link_to "$T_HOME/.config/noctalia/config.toml" "$REPO_ROOT/noctalia/.config/noctalia/config.toml"
}

test_backup_idempotent_uninstall_restore() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.config/niri" "$T_HOME/.config/noctalia"
    printf 'old niri\n' >"$T_HOME/.config/niri/config.kdl"
    printf 'old noctalia\n' >"$T_HOME/.config/noctalia/config.toml"
    printf 'keep\n' >"$T_HOME/.config/niri/extra.conf"

    run_installer
    assert_eq "$LAST_RC" 0 "setup exit code"
    local backup_root="$T_HOME/.local/state/nocturne/backups"
    local snap
    snap=$(find "$backup_root" -mindepth 1 -maxdepth 1 -type d | head -n 1)
    assert_file "$snap/manifest.tsv"
    assert_file "$snap/.config/niri/config.kdl"
    assert_file "$snap/.config/noctalia/config.toml"
    assert_contains "$(cat "$snap/.config/niri/config.kdl")" "old niri"
    assert_link_to "$T_HOME/.config/niri/config.kdl" "$REPO_ROOT/niri/.config/niri/config.kdl"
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
    assert_file "$T_HOME/.config/niri/extra.conf"

    run_installer restore
    assert_eq "$LAST_RC" 0 "restore exit code"
    assert_file "$T_HOME/.config/niri/config.kdl"
    [[ ! -L $T_HOME/.config/niri/config.kdl ]] || fail "restored niri config should not be a symlink"
    assert_contains "$(cat "$T_HOME/.config/niri/config.kdl")" "old niri"
    assert_contains "$(cat "$T_HOME/.config/noctalia/config.toml")" "old noctalia"
    assert_file "$T_HOME/.config/niri/extra.conf"
}

test_stale_and_folded_symlinks() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.config/niri" "$T_HOME/.config"
    ln -s /tmp/foreign-nocturne-niri "$T_HOME/.config/niri/config.kdl"
    ln -s "$REPO_ROOT/noctalia/.config/noctalia" "$T_HOME/.config/noctalia"

    run_installer
    assert_eq "$LAST_RC" 0 "setup exit code"
    [[ -d $T_HOME/.config/noctalia && ! -L $T_HOME/.config/noctalia ]] || fail "folded symlink should be replaced by a real directory"
    assert_link_to "$T_HOME/.config/niri/config.kdl" "$REPO_ROOT/niri/.config/niri/config.kdl"
    assert_link_to "$T_HOME/.config/noctalia/config.toml" "$REPO_ROOT/noctalia/.config/noctalia/config.toml"

    local snap
    snap=$(find "$T_HOME/.local/state/nocturne/backups" -mindepth 1 -maxdepth 1 -type d | head -n 1)
    assert_contains "$(cat "$snap/manifest.tsv")" "/tmp/foreign-nocturne-niri"
    [[ -L $snap/.config/noctalia ]] || fail "folded directory symlink should be preserved in backup"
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
    assert_link_to "$T_HOME/.config/niri/config.kdl" "$REPO_ROOT/niri/.config/niri/config.kdl"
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
    assert_link_to "$T_HOME/.config/niri/config.kdl" "$REPO_ROOT/niri/.config/niri/config.kdl"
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
    assert_contains "$LAST_OUT" "not installed"
    [[ ! -L $T_HOME/.config/niri/config.kdl ]] || fail "doctor should not link configs"
    assert_contains "$(cat "$T_HOME/.config/niri/config.kdl")" "existing"
    assert_absent "$T_HOME/.local/state/nocturne/backups"
    assert_absent "$T_PACMAN/systemctl.log"
}

run_test "fresh minimal Arch installs packages and dotfiles" test_fresh_minimal_arch
run_test "all packages installed skips pacman install" test_all_installed_skips_pacman
run_test "backup, idempotent rerun, uninstall, restore" test_backup_idempotent_uninstall_restore
run_test "stale symlink and folded directory symlink" test_stale_and_folded_symlinks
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

printf '\n%d tests, %d failed\n' "$TOTAL" "$FAILED"
if ((FAILED > 0)); then
    exit 1
fi
