#!/usr/bin/env bash
# Test suite for the Nocturne installer and dotfile manager.
set -euo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=/dev/null
source "$REPO_ROOT/lib/packages.sh"
TEST_BASE=$(mktemp -d "${TMPDIR:-/tmp}/nocturne-test.XXXXXX")
trap 'rm -rf -- "$TEST_BASE"' EXIT

TOTAL=0
FAILED=0

SANDBOX_BIN="$TEST_BASE/sandbox-bin"
mkdir -p "$SANDBOX_BIN"

BLOCKED_COMMANDS=(
    pacman sudo doas stow niri noctalia alacritty swaylock uwsm
    xwayland-satellite playerctl wpctl pipewire pipewire-pulse systemctl fc-list
    sddm thunar chsh getent
    paru yay kitty ghostty foot wezterm zed zeditor code code-oss codium
    vscodium nvim neovim vim helix hx emacs sublime_text subl zsh fish
    nano starship btop htop fastfetch fzf zoxide lua luac feroxbuster ffuf mpvpaper vkd3d suricata
    opencode npm npx curl spicetify spotify gcc cc clang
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

assert_copy_of() {
    local target=$1 source=$2
    [[ -f $target && ! -L $target ]] || fail "expected regular file copy: $target"
    cmp -s -- "$target" "$source" || fail "file $target does not match $source"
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
        uwsm) printf 'uwsm\n' ;;
        sddm) printf 'sddm\n' ;;
        thunar) printf 'thunar\n' ;;
        swaylock) printf 'swaylock\n' ;;
        xwayland-satellite) printf 'xwayland-satellite\n' ;;
        pipewire) printf 'pipewire\n' ;;
        pipewire-pulse) printf 'pipewire-pulse\n' ;;
        wireplumber) printf 'wpctl\n' ;;
        playerctl) printf 'playerctl\n' ;;
        kitty) printf 'kitty\n' ;;
        fish) printf 'fish\n' ;;
        starship) printf 'starship\n' ;;
        btop) printf 'btop\n' ;;
        htop) printf 'htop\n' ;;
        fastfetch) printf 'fastfetch\n' ;;
        nano) printf 'nano\n' ;;
        opencode) printf 'opencode\n' ;;
        zed) printf 'zeditor\n' ;;
        spicetify-cli) printf 'spicetify\n' ;;
        code) printf 'code\n' ;;
        vscodium-bin) printf 'codium\n' ;;
        neovim) printf 'nvim\n' ;;
        helix) printf 'hx\n' ;;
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
    cp "$T_TEMPLATES/$cmd" "$T_STUB/$cmd"
    chmod +x "$T_STUB/$cmd"
}

preinstall() {
    local pkg=$1 cmd
    grep -qxF -- "$pkg" "$T_PACMAN/installed" 2>/dev/null || printf '%s\n' "$pkg" >>"$T_PACMAN/installed"
    cmd=$(command_for_package "$pkg")
    install_command_stub "$cmd"
}

preinstall_official() {
    local pkg
    for pkg in "${CORE_PACKAGES[@]}" "${OFFICIAL_PACKAGES[@]}"; do
        preinstall "$pkg"
    done
}

preinstall_aur() {
    local pkg
    for pkg in "${AUR_PACKAGES[@]}"; do
        preinstall "$pkg"
    done
}

preinstall_all() {
    preinstall_official
    preinstall_aur
}

write_template() {
    local name=$1 content=$2
    printf '%s\n' "$content" >"$T_TEMPLATES/$name"
    chmod +x "$T_TEMPLATES/$name"
}

setup_stubs() {
    printf '/usr/bin/bash\n' >"$T_PACMAN/login-shell"
    cat >"$T_STUB/getent" <<'EOF'
#!/usr/bin/env bash
if [[ ${1:-} == passwd && -n ${2:-} ]]; then
    state=${TEST_PACMAN_STATE:?}
    shell=$(cat "$state/login-shell" 2>/dev/null || printf '/usr/bin/bash\n')
    printf '%s:x:1000:1000::%s:%s\n' "$2" "${HOME:-/}" "$shell"
    exit 0
fi
exit 2
EOF
    chmod +x "$T_STUB/getent"

    cat >"$T_STUB/chsh" <<'EOF'
#!/usr/bin/env bash
set -u
state=${TEST_PACMAN_STATE:?}
printf '%s\n' "$*" >>"$state/chsh.log"
if [[ ${TEST_CHSH_FAIL:-0} == 1 ]]; then
    printf 'chsh: simulated failure\n' >&2
    exit 1
fi
target=""
while (($#)); do
    case "$1" in
        -s)
            target=${2:-}
            shift 2 || shift
            ;;
        -*) shift ;;
        *) shift ;;
    esac
done
[[ -n $target ]] || exit 64
printf '%s\n' "$target" >"$state/login-shell"
EOF
    chmod +x "$T_STUB/chsh"

    cat >"$T_STUB/sudo" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$TEST_PACMAN_STATE/sudo.log"
while (($#)); do
    case "$1" in
        -n|-E|-H) shift ;;
        --) shift; break ;;
        -*) shift ;;
        *) break ;;
    esac
done
exec "$@"
EOF
    chmod +x "$T_STUB/sudo"

    cat >"$T_STUB/systemctl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$TEST_PACMAN_STATE/systemctl.log"
if [[ ${TEST_SYSTEMCTL_FAIL:-0} == 1 && " $* " == *" enable sddm.service "* ]]; then
    printf 'simulated systemctl failure\n' >&2
    exit 1
fi
exit 0
EOF
    chmod +x "$T_STUB/systemctl"

    cat >"$T_STUB/gcc" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
state=${TEST_PACMAN_STATE:?}
printf 'gcc %s\n' "$*" >>"$state/gcc.log"
out=""
prev=""
for arg in "$@"; do
    if [[ $prev == -o ]]; then out=$arg; fi
    prev=$arg
done
[[ -n $out ]] || exit 64
printf '\177ELF\002\001\001\000\000\000\000\000\000\000\000\000\002\000>\000' >"$out"
EOF
    chmod +x "$T_STUB/gcc"

    cat >"$T_STUB/fc-list" <<'EOF'
#!/usr/bin/env bash
if [[ ${TEST_FONTS:-1} == 1 ]]; then
    printf 'Noto Sans\n'
fi
exit 0
EOF
    chmod +x "$T_STUB/fc-list"

    cat >"$T_STUB/curl" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
state=${TEST_PACMAN_STATE:?}
printf 'curl %s\n' "$*" >> "$state/harness.log"
if [[ ${TEST_CURL_FAIL:-0} == 1 ]]; then
    printf 'curl: simulated failure\n' >&2
    exit 1
fi
out=""
url=""
prev=""
for arg in "$@"; do
    if [[ $prev == -o || $prev == --output ]]; then out=$arg; fi
    if [[ $arg == https://* ]]; then url=$arg; fi
    prev=$arg
done
[[ -n $out ]] || exit 0
case "$url" in
    *rtk-ai/rtk*)
        cat >"$out" <<'SCRIPT'
#!/bin/sh
set -eu
mkdir -p "$HOME/.local/bin"
cat >"$HOME/.local/bin/rtk" <<'RTK'
#!/usr/bin/env bash
set -u
state=${TEST_PACMAN_STATE:?}
printf 'rtk %s\n' "$*" >> "$state/harness.log"
case "${1:-}" in
    init)
        mkdir -p "$HOME/.config/opencode/plugins" "$HOME/.claude"
        printf '// RTK OpenCode plugin\n' >"$HOME/.config/opencode/plugins/rtk.ts"
        printf '# Command output\n' >"$HOME/.claude/RTK.md"
        if [[ ! -f "$HOME/.claude/CLAUDE.md" ]]; then
            printf '# Policy\n' >"$HOME/.claude/CLAUDE.md"
        fi
        if ! grep -q '@RTK[.]md' "$HOME/.claude/CLAUDE.md" 2>/dev/null; then
            printf '\n@%s\n' 'RTK.md' >>"$HOME/.claude/CLAUDE.md"
        fi
        ;;
esac
exit 0
RTK
chmod +x "$HOME/.local/bin/rtk"
SCRIPT
        ;;
    *)
        if [[ ${TEST_SPICETIFY_DOWNLOAD_FAIL:-0} == 1 ]]; then
            printf 'curl: simulated extension download failure\n' >&2
            exit 1
        fi
        case "$url" in
            *rxri/spicetify-extensions*adblock.js) printf '// adblockify stub\n' >"$out" ;;
            *Spikerko/spicy-lyrics*) printf '// spicy lyrics stub\n' >"$out" ;;
            *) printf '// upstream stub\n' >"$out" ;;
        esac
        ;;
esac
EOF
    chmod +x "$T_STUB/curl"

    cat >"$T_STUB/npm" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
state=${TEST_PACMAN_STATE:?}
printf 'npm %s\n' "$*" >> "$state/harness.log"
if [[ ${TEST_NPM_FAIL:-0} == 1 ]]; then
    printf 'npm: simulated failure\n' >&2
    exit 1
fi
prefix=""
prev=""
for arg in "$@"; do
    if [[ $prev == --prefix ]]; then prefix=$arg; fi
    prev=$arg
done
if [[ " $* " == *" install "* && -n $prefix ]]; then
    mkdir -p "$prefix/bin"
    cat >"$prefix/bin/caveman" <<'CAVEMAN'
#!/usr/bin/env bash
set -u
state=${TEST_PACMAN_STATE:?}
printf 'caveman %s\n' "$*" >> "$state/harness.log"
case "${1:-}" in
    setup)
        if [[ " $* " == *" --install "* ]]; then
            mkdir -p "$HOME/.caveman/bin"
            for bin in caveman-proxy caveman-engine caveman-mcp cavemem caveman-shrink; do
                printf '#!/bin/sh\nexit 0\n' >"$HOME/.caveman/bin/$bin"
                chmod +x "$HOME/.caveman/bin/$bin"
            done
        fi
        ;;
    enable)
        if [[ ${2:-} == opencode ]]; then
            mkdir -p "$HOME/.config/opencode/plugins"
            printf '// Caveman OpenCode plugin\n' >"$HOME/.config/opencode/plugins/caveman-native.js"
        fi
        ;;
esac
exit 0
CAVEMAN
    chmod +x "$prefix/bin/caveman"
fi
exit 0
EOF
    chmod +x "$T_STUB/npm"

    cat >"$T_STUB/npx" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
state=${TEST_PACMAN_STATE:?}
printf 'npx %s\n' "$*" >> "$state/harness.log"
if [[ ${TEST_SKILLS_FAIL:-0} == 1 ]]; then
    printf 'npx: simulated failure\n' >&2
    exit 1
fi
mkdir -p "$HOME/.config/opencode/skills"
prev=""
for arg in "$@"; do
    if [[ $prev == --skill ]]; then
        mkdir -p "$HOME/.config/opencode/skills/$arg"
        printf -- '---\nname: %s\ndescription: stub skill\n---\n' "$arg" >"$HOME/.config/opencode/skills/$arg/SKILL.md"
    fi
    prev=$arg
done
exit 0
EOF
    chmod +x "$T_STUB/npx"

    cat >"$T_TEMPLATES/opencode" <<'EOF'
#!/usr/bin/env bash
set -u
state=${TEST_PACMAN_STATE:?}
printf 'opencode %s\n' "$*" >> "$state/harness.log"
if [[ ${1:-} == plugin && ${2:-} == add && ${TEST_OPENCODE_PLUGIN_FAIL:-0} == 1 ]]; then
    printf 'opencode: simulated plugin failure\n' >&2
    exit 1
fi
if [[ ${1:-} == --version ]]; then
    printf 'opencode v2.6.7\n'
fi
exit 0
EOF
    chmod +x "$T_TEMPLATES/opencode"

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
        uwsm) cmd=uwsm ;;
        sddm) cmd=sddm ;;
        thunar) cmd=thunar ;;
        swaylock) cmd=swaylock ;;
        xwayland-satellite) cmd=xwayland-satellite ;;
        pipewire) cmd=pipewire ;;
        pipewire-pulse) cmd=pipewire-pulse ;;
        wireplumber) cmd=wpctl ;;
        playerctl) cmd=playerctl ;;
        kitty) cmd=kitty ;;
        fish) cmd=fish ;;
        starship) cmd=starship ;;
        btop) cmd=btop ;;
        htop) cmd=htop ;;
        fastfetch) cmd=fastfetch ;;
        nano) cmd=nano ;;
        opencode) cmd=opencode ;;
        zed) cmd=zeditor ;;
        spicetify-cli) cmd=spicetify ;;
        code) cmd=code ;;
        vscodium-bin) cmd=codium ;;
        neovim) cmd=nvim ;;
        helix) cmd=hx ;;
        vim) cmd=vim ;;
        emacs) cmd=emacs ;;
        sublime-text-4) cmd=subl ;;
    esac
    [[ -n $cmd ]] || return 0
    [[ -e $TEST_STUB_DIR/$cmd || -L $TEST_STUB_DIR/$cmd ]] && return 0
    cp "$TEST_TEMPLATES/$cmd" "$TEST_STUB_DIR/$cmd"
    chmod +x "$TEST_STUB_DIR/$cmd"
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
    *" status --porcelain "*)
        if [[ ${TEST_GIT_DIRTY:-0} == 1 ]]; then
            printf ' M dirty-file\n'
        fi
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

    cat >"$T_TEMPLATES/spicetify" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
state=${TEST_PACMAN_STATE:?}
printf 'spicetify %s\n' "$*" >>"$state/spicetify.log"
if [[ ${TEST_SPICETIFY_FAIL:-0} == 1 && " $* " == *" apply "* ]]; then
    printf 'spicetify: simulated apply failure\n' >&2
    exit 1
fi
while (($#)) && [[ $1 == -* ]]; do
    shift
done
config_dir=${SPICETIFY_CONFIG:-$HOME/.config/spicetify}
config_file="$config_dir/config-xpui.ini"
if [[ ! -f $config_file ]]; then
    mkdir -p "$config_dir"
    printf '[Setting]\n\n[AdditionalOptions]\n' >"$config_file"
fi
get_key() {
    local key=$1 line value=""
    while IFS= read -r line || [[ -n $line ]]; do
        if [[ $line =~ ^[[:space:]]*$key[[:space:]]*=[[:space:]]*(.*)$ ]]; then
            value=${BASH_REMATCH[1]}
        fi
    done <"$config_file"
    printf '%s\n' "$value"
}
set_key() {
    local key=$1 value=$2 tmp="$config_file.tmp.$$" line found=0
    while IFS= read -r line || [[ -n $line ]]; do
        if [[ $line =~ ^[[:space:]]*$key[[:space:]]*= ]]; then
            if (( ! found )); then
                printf '%s = %s\n' "$key" "$value"
                found=1
            fi
        else
            printf '%s\n' "$line"
        fi
    done <"$config_file" >"$tmp"
    if (( ! found )); then
        printf '%s = %s\n' "$key" "$value" >>"$tmp"
    fi
    mv -f "$tmp" "$config_file"
}
case "${1:-}" in
    config)
        shift
        if (($# == 0)); then
            exit 0
        fi
        if (($# == 1)); then
            if [[ $1 == extensions ]]; then
                current=$(get_key extensions)
                if [[ -n $current ]]; then
                    printf '%s\n' "$current" | tr '|' '\n' | LC_ALL=C sort -u
                fi
                exit 0
            fi
            get_key "$1"
            exit 0
        fi
        while (($#)); do
            key=${1:-}
            value=${2:-}
            shift 2 2>/dev/null || shift
            if [[ $key == extensions && -n $value ]]; then
                current=$(get_key extensions)
                if [[ -z $current ]]; then
                    set_key extensions "$value"
                elif [[ "|$current|" != *"|$value|"* ]]; then
                    set_key extensions "$current|$value"
                fi
            else
                set_key "$key" "$value"
            fi
        done
        exit 0
        ;;
    backup)
        mkdir -p "${XDG_STATE_HOME:-$HOME/.local/state}/spicetify/Backup"
        printf 'backup\n' >"${XDG_STATE_HOME:-$HOME/.local/state}/spicetify/Backup/xpui.spa"
        exit 0
        ;;
    *)
        exit 0
        ;;
esac
EOF
    chmod +x "$T_TEMPLATES/spicetify"

    local name
    for name in uwsm sddm thunar swaylock xwayland-satellite pipewire pipewire-pulse \
        wpctl playerctl kitty fish nano starship btop htop fastfetch \
        zeditor code codium nvim vim hx emacs subl; do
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
        "TEST_FONTS=${TEST_FONTS:-1}"
        "TEST_NIRI_FAIL=${TEST_NIRI_FAIL:-0}"
        "TEST_NOCTALIA_FAIL=${TEST_NOCTALIA_FAIL:-0}"
        "TEST_NOCTALIA_RUNNING=${TEST_NOCTALIA_RUNNING:-0}"
        "TEST_NOCTALIA_SET_FAIL=${TEST_NOCTALIA_SET_FAIL:-0}"
        "TEST_NOCTALIA_PALETTE=${TEST_NOCTALIA_PALETTE:-NocturneCrimson}"
        "TEST_NOCTALIA_RESOLVED=${TEST_NOCTALIA_RESOLVED:-dark}"
        "TEST_GIT_PULL_FAIL=${TEST_GIT_PULL_FAIL:-0}"
        "TEST_GIT_DIRTY=${TEST_GIT_DIRTY:-0}"
        "TEST_SYSTEMCTL_FAIL=${TEST_SYSTEMCTL_FAIL:-0}"
        "TEST_CHSH_FAIL=${TEST_CHSH_FAIL:-0}"
        "TEST_NPM_FAIL=${TEST_NPM_FAIL:-0}"
        "TEST_CURL_FAIL=${TEST_CURL_FAIL:-0}"
        "TEST_SKILLS_FAIL=${TEST_SKILLS_FAIL:-0}"
        "TEST_OPENCODE_PLUGIN_FAIL=${TEST_OPENCODE_PLUGIN_FAIL:-0}"
        "TEST_SPICETIFY_FAIL=${TEST_SPICETIFY_FAIL:-0}"
        "TEST_SPICETIFY_DOWNLOAD_FAIL=${TEST_SPICETIFY_DOWNLOAD_FAIL:-0}"
        "SHELL=${TEST_SHELL:-}"
        "NOCTURNE_BACKUP_RETENTION=${NOCTURNE_BACKUP_RETENTION:-}"
        "NOCTURNE_SDDM_THEME_DIR=$T_HOME/.test-sddm/themes/nocturne"
        "NOCTURNE_SDDM_CONFIG_DIR=$T_HOME/.test-sddm/sddm.conf.d"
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
    preinstall_aur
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
    assert_contains "$install_line" "kitty"
    assert_contains "$install_line" "fish"
    assert_contains "$install_line" "fastfetch"
    assert_contains "$install_line" "nano"
    assert_contains "$install_line" "opencode"
    assert_contains "$install_line" "vkd3d"
    assert_contains "$install_line" "noto-fonts"
    assert_copy_of "$T_HOME/.config/nocturne/niri/config.kdl" "$REPO_ROOT/stow/niri/.config/nocturne/niri/config.kdl"
    assert_copy_of "$T_HOME/.config/nocturne/noctalia/config.toml" "$REPO_ROOT/stow/noctalia/.config/nocturne/noctalia/config.toml"
    assert_copy_of "$T_HOME/.config/nocturne/noctalia/assets/shark.svg" "$REPO_ROOT/stow/noctalia/.config/nocturne/noctalia/assets/shark.svg"
    assert_copy_of "$T_HOME/.config/nocturne/kitty/kitty.conf" "$REPO_ROOT/stow/kitty/.config/nocturne/kitty/kitty.conf"
    assert_copy_of "$T_HOME/.config/nocturne/fish/config.fish" "$REPO_ROOT/stow/fish/.config/nocturne/fish/config.fish"
    assert_copy_of "$T_HOME/.config/nocturne/starship/starship.toml" "$REPO_ROOT/stow/starship/.config/nocturne/starship/starship.toml"
    assert_copy_of "$T_HOME/.config/nocturne/fastfetch/config.jsonc" "$REPO_ROOT/stow/fastfetch/.config/nocturne/fastfetch/config.jsonc"
    assert_copy_of "$T_HOME/.config/nocturne/fastfetch/ellen-joe.ans" "$REPO_ROOT/stow/fastfetch/.config/nocturne/fastfetch/ellen-joe.ans"
    assert_copy_of "$T_HOME/.config/nocturne/btop/btop.conf" "$REPO_ROOT/stow/btop/.config/nocturne/btop/btop.conf"
    assert_copy_of "$T_HOME/.config/fish/conf.d/nocturne.fish" "$REPO_ROOT/data/integration/fish-nocturne.fish"
    assert_copy_of "$T_HOME/.config/systemd/user/niri.service.d/nocturne.conf" "$REPO_ROOT/data/integration/niri.service.conf"
    assert_copy_of "$T_HOME/.config/uwsm/env-niri.d/nocturne" "$REPO_ROOT/data/integration/uwsm-niri-env.sh"
    # shellcheck disable=SC2016 # Assert the literal export written to the env file.
    assert_contains "$(cat "$T_HOME/.config/uwsm/env-niri.d/nocturne")" 'export NIRI_CONFIG="${HOME}/.config/nocturne/niri/config.kdl"'
    # shellcheck disable=SC2016 # Assert the literal export written to the env file.
    assert_contains "$(cat "$T_HOME/.config/uwsm/env-niri.d/nocturne")" 'export NOCTALIA_CONFIG_HOME="${HOME}/.config/nocturne"'
    # shellcheck disable=SC2016 # Assert the literal export written to the env file.
    assert_contains "$(cat "$T_HOME/.config/uwsm/env-niri.d/nocturne")" 'export KITTY_CONFIG_DIRECTORY="${HOME}/.config/nocturne/kitty"'
    # shellcheck disable=SC2016 # Assert the literal export written to the env file.
    assert_contains "$(cat "$T_HOME/.config/uwsm/env-niri.d/nocturne")" 'export TERMINAL="kitty"'
    assert_contains "$(cat "$T_HOME/.config/gtk-3.0/gtk.css")" '@import "thunar.css";'
    assert_contains "$(cat "$T_HOME/.config/gtk-4.0/gtk.css")" '@define-color accent_color #EA5367;'
    assert_copy_of "$T_HOME/.local/bin/noctalia" "$REPO_ROOT/data/integration/wrapper.sh"
    assert_copy_of "$T_HOME/.local/bin/kitty" "$REPO_ROOT/data/integration/wrapper.sh"
    assert_copy_of "$T_HOME/.local/bin/starship" "$REPO_ROOT/data/integration/wrapper.sh"
    assert_copy_of "$T_HOME/.local/bin/fastfetch" "$REPO_ROOT/data/integration/wrapper.sh"
    assert_copy_of "$T_HOME/.local/bin/btop" "$REPO_ROOT/data/integration/wrapper.sh"
    assert_copy_of "$T_HOME/.local/bin/htop" "$REPO_ROOT/data/integration/wrapper.sh"
    assert_copy_of "$T_HOME/.local/bin/nocturne-wallpaper-focus" "$REPO_ROOT/data/integration/wallpaper-focus.py"
    [[ -x $T_HOME/.local/bin/nocturne-wallpaper-focus ]] || fail "wallpaper focus daemon should be executable"
    assert_contains "$(cat "$T_HOME/.config/nocturne/niri/config.kdl")" 'nocturne-wallpaper-focus'
    assert_copy_of "$T_HOME/.local/bin/nocturne" "$REPO_ROOT/cli/bin/nocturne"
    assert_copy_of "$T_HOME/.local/share/fish/completions/nocturne.fish" "$REPO_ROOT/cli/completions/nocturne.fish"
    assert_absent "$T_HOME/.local/bin/alacritty"
    assert_absent "$T_HOME/.local/bin/ghostty"
    assert_absent "$T_HOME/.local/bin/foot"
    assert_absent "$T_HOME/.local/bin/wezterm"
    assert_contains "$(cat "$T_HOME/.config/systemd/user/niri.service.d/nocturne.conf")" 'NIRI_CONFIG=%h/.config/nocturne/niri/config.kdl'
    assert_contains "$(cat "$T_HOME/.config/systemd/user/niri.service.d/nocturne.conf")" 'NOCTALIA_CONFIG_HOME=%h/.config/nocturne'
    assert_contains "$(cat "$T_HOME/.config/systemd/user/niri.service.d/nocturne.conf")" 'KITTY_CONFIG_DIRECTORY=%h/.config/nocturne/kitty'
    assert_contains "$(cat "$T_HOME/.config/systemd/user/niri.service.d/nocturne.conf")" 'TERMINAL=kitty'
    assert_absent "$T_HOME/.config/niri"
    assert_absent "$T_HOME/.config/noctalia"
    assert_absent "$T_HOME/.config/alacritty"
    assert_absent "$T_HOME/.config/kitty"
    assert_absent "$T_HOME/.config/fish/config.fish"
    assert_file "$T_PACMAN/systemctl.log"
    assert_absent "$T_HOME/.local/state/nocturne/backups"
    assert_file "$T_HOME/.local/state/nocturne/theme/state"
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/state")" "profile=nocturne-crimson"
    local file
    for file in niri-colors.kdl kitty-colors.conf gtk.css thunar.css nocturne.theme htoprc; do
        assert_file "$T_HOME/.local/state/nocturne/theme/$file"
    done
    assert_absent "$T_HOME/.local/state/nocturne/theme/nvim.lua"
    assert_absent "$T_HOME/.local/state/nocturne/theme/vim.vim"
    assert_absent "$T_HOME/.local/state/nocturne/theme/alacritty.toml"
    assert_absent "$T_HOME/.local/state/nocturne/theme/ghostty-colors"
    assert_absent "$T_HOME/.local/state/nocturne/theme/foot-colors.ini"
    assert_absent "$T_HOME/.local/state/nocturne/theme/wezterm-colors.lua"
    assert_copy_of "$T_HOME/.config/nocturne/noctalia/palettes/NocturneCrimson.json" "$REPO_ROOT/stow/noctalia/.config/nocturne/noctalia/palettes/NocturneCrimson.json"
    assert_eq "$(cat "$T_HOME/.local/state/nocturne/default-shell.tsv")" "$(printf '/usr/bin/bash\t%s' "$T_STUB/fish")" "saved login shell state"
    assert_eq "$(cat "$T_PACMAN/login-shell")" "$T_STUB/fish" "applied login shell"
    assert_contains "$(cat "$T_PACMAN/chsh.log")" "-s $T_STUB/fish $(id -un)"
    assert_contains "$LAST_OUT" "Login shell: $T_STUB/fish (fish: $T_STUB/fish)"
    assert_file "$T_HOME/.local/state/nocturne/managed-files.tsv"
    assert_eq "$(cat "$T_HOME/.local/state/nocturne/root")" "$REPO_ROOT" "install root state"
    local cli_out
    cli_out=$(env -i HOME="$T_HOME" XDG_STATE_HOME="$T_HOME/.local/state" \
        PATH="$SANDBOX_BIN" "$T_HOME/.local/bin/nocturne" help 2>&1)
    assert_contains "$cli_out" "Usage: ./install.sh"
}

test_default_wallpaper_install_and_sync() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/Pictures/Wallpapers" "$T_HOME/.local/state/noctalia"
    printf 'old wallpaper\n' >"$T_HOME/Pictures/Wallpapers/Ellen.png"
    cat >"$T_HOME/.local/state/noctalia/settings.toml" <<'EOF'
config_version = 20

[theme]
mode = "dark"

[wallpaper.default]
path = "/tmp/old.png"

[wallpaper.last]
path = "/tmp/old.png"

[wallpaper.monitors.eDP-1]
path = "/tmp/old.png"
enabled = true

[[wallpaper.favorite]]
path = "/tmp/old.png"

[other]
path = "/tmp/keep.png"
EOF

    TEST_NOCTALIA_RUNNING=1 run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "setup exit code"
    assert_file "$T_HOME/Pictures/Wallpapers/Ellen.png"
    cmp -s "$T_HOME/Pictures/Wallpapers/Ellen.png" "$REPO_ROOT/data/wallpapers/Ellen.png" ||
        fail "installed wallpaper should match the shipped asset"
    assert_eq "$(stat -c %a "$T_HOME/Pictures/Wallpapers/Ellen.png")" 644 "wallpaper mode"
    assert_contains "$LAST_OUT" "Default wallpaper installed: $T_HOME/Pictures/Wallpapers/Ellen.png"
    assert_contains "$(cat "$T_HOME/.config/nocturne/noctalia/config.toml")" 'path = "~/Pictures/Wallpapers/Ellen.png"'
    assert_contains "$(cat "$T_PACMAN/noctalia.log")" "wallpaper-set $T_HOME/Pictures/Wallpapers/Ellen.png"
    assert_file "$T_HOME/Pictures/Wallpapers/Ellen.mp4"
    cmp -s "$T_HOME/Pictures/Wallpapers/Ellen.mp4" "$REPO_ROOT/data/wallpapers/Ellen.mp4" ||
        fail "installed animated wallpaper should match the shipped asset"
    assert_eq "$(stat -c %a "$T_HOME/Pictures/Wallpapers/Ellen.mp4")" 644 "animated wallpaper mode"
    assert_contains "$LAST_OUT" "Animated wallpaper installed: $T_HOME/Pictures/Wallpapers/Ellen.mp4"
    local assignments="$T_HOME/.local/state/noctalia/mpvpaper/assignments.json"
    assert_file "$assignments"
    assert_eq "$(stat -c %a "$assignments")" 644 "mpvpaper assignment mode"
    assert_contains "$(cat "$assignments")" '"*": "'"$T_HOME"'/Pictures/Wallpapers/Ellen.mp4"'
    assert_contains "$(cat "$assignments")" '"lastAssignments": {'
    assert_contains "$(cat "$assignments")" '"launchedAsSystemd": {}'
    assert_contains "$LAST_OUT" "mpvpaper animated wallpaper assigned: $T_HOME/Pictures/Wallpapers/Ellen.mp4"

    local settings
    settings=$(cat "$T_HOME/.local/state/noctalia/settings.toml")
    [[ $settings != *"/tmp/old.png"* ]] || fail "saved wallpaper overrides should be cleared"
    [[ $settings != *'mode = "dark"'* ]] || fail "shipped theme overrides should be cleared"
    assert_contains "$settings" 'config_version = 20'
    assert_contains "$settings" 'enabled = true'
    assert_contains "$settings" 'path = "/tmp/keep.png"'

    cat >"$T_HOME/.local/state/noctalia/settings.toml" <<'EOF'
[wallpaper.default]
path = "/tmp/offline.png"

[shell]
show_on_start = true
EOF
    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "offline setup exit code"
    assert_contains "$LAST_OUT" "default wallpaper applies on the next start"
    settings=$(cat "$T_HOME/.local/state/noctalia/settings.toml")
    [[ $settings != *"/tmp/offline.png"* ]] || fail "offline setup should clear saved wallpaper overrides"
    assert_contains "$settings" "show_on_start = true"
}

test_noctalia_state_overrides_cleared_on_setup() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.local/state/noctalia"
    cat >"$T_HOME/.local/state/noctalia/settings.toml" <<'EOF'
config_version = 20

[bar.default]
background_opacity = 0.5
thickness = 40

[widget.clock]
format = "{:%H:%M}"
tooltip_format = "old"

[widget.workspaces]
style = "regular"

[dock]
background_opacity = 0.5
active_monitor_only = true

[plugin_settings."noctalia/mpvpaper"]
auto_pause = "always"
unrelated = true

[theme]
mode = "light"
community_palette = "Oxocarbon"

[shell]
show_on_start = true
EOF
    chmod 600 "$T_HOME/.local/state/noctalia/settings.toml"
    TEST_NOCTALIA_RUNNING=1 run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "setup exit code"
    local file="$T_HOME/.local/state/noctalia/settings.toml" settings
    settings=$(cat "$file")
    [[ $settings != *"background_opacity = 0.5"* ]] || fail "shipped bar and dock overrides should be cleared"
    [[ $settings != *"thickness = 40"* ]] || fail "shipped bar overrides should be cleared"
    [[ $settings != *'format = "{:%H:%M}"'* ]] || fail "shipped clock format should be cleared"
    [[ $settings != *'tooltip_format = "old"'* ]] || fail "shipped clock tooltip should be cleared"
    [[ $settings != *'style = "regular"'* ]] || fail "shipped workspace style should be cleared"
    [[ $settings != *'mode = "light"'* ]] || fail "shipped theme mode should be cleared"
    [[ $settings != *'auto_pause = "always"'* ]] || fail "shipped plugin override should be cleared"
    assert_contains "$settings" "config_version = 20"
    assert_contains "$settings" "active_monitor_only = true"
    assert_contains "$settings" "unrelated = true"
    assert_contains "$settings" 'community_palette = "Oxocarbon"'
    assert_contains "$settings" "show_on_start = true"
    assert_eq "$(stat -c %a "$file")" 600 "settings mode preserved"
    assert_contains "$(cat "$T_PACMAN/noctalia.log")" "config-reload"
}

test_all_installed_skips_pacman() {
    export TEST_FONTS=1
    preinstall_all
    run_installer
    assert_eq "$LAST_RC" 0 "setup exit code"
    assert_no_install_call
    assert_contains "$(cat "$T_PACMAN/sudo.log")" "systemctl enable sddm.service"
    assert_copy_of "$T_HOME/.config/nocturne/niri/config.kdl" "$REPO_ROOT/stow/niri/.config/nocturne/niri/config.kdl"
    assert_copy_of "$T_HOME/.config/nocturne/noctalia/config.toml" "$REPO_ROOT/stow/noctalia/.config/nocturne/noctalia/config.toml"
    assert_copy_of "$T_HOME/.config/nocturne/kitty/kitty.conf" "$REPO_ROOT/stow/kitty/.config/nocturne/kitty/kitty.conf"
    assert_copy_of "$T_HOME/.config/nocturne/fish/config.fish" "$REPO_ROOT/stow/fish/.config/nocturne/fish/config.fish"
    assert_copy_of "$T_HOME/.config/nocturne/starship/starship.toml" "$REPO_ROOT/stow/starship/.config/nocturne/starship/starship.toml"
}

test_backup_idempotent_uninstall_restore() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.config/nocturne/niri" "$T_HOME/.config/nocturne/noctalia" \
        "$T_HOME/.config/nocturne/kitty" "$T_HOME/.config/niri"
    printf 'old niri\n' >"$T_HOME/.config/nocturne/niri/config.kdl"
    printf 'old noctalia\n' >"$T_HOME/.config/nocturne/noctalia/config.toml"
    printf 'old kitty\n' >"$T_HOME/.config/nocturne/kitty/kitty.conf"
    printf 'keep\n' >"$T_HOME/.config/nocturne/niri/extra.conf"
    printf 'native niri\n' >"$T_HOME/.config/niri/config.kdl"

    run_installer
    assert_eq "$LAST_RC" 0 "setup exit code"
    local backup_root="$T_HOME/.local/state/nocturne/backups"
    local snap
    snap=$(find "$backup_root" -mindepth 1 -maxdepth 1 -type d | head -n 1)
    assert_file "$snap/manifest.tsv"
    assert_file "$snap/.config/nocturne/niri/config.kdl"
    assert_file "$snap/.config/nocturne/noctalia/config.toml"
    assert_file "$snap/.config/nocturne/kitty/kitty.conf"
    assert_contains "$(cat "$snap/.config/nocturne/niri/config.kdl")" "old niri"
    assert_contains "$(cat "$snap/.config/nocturne/kitty/kitty.conf")" "old kitty"
    assert_copy_of "$T_HOME/.config/nocturne/niri/config.kdl" "$REPO_ROOT/stow/niri/.config/nocturne/niri/config.kdl"
    assert_copy_of "$T_HOME/.config/nocturne/kitty/kitty.conf" "$REPO_ROOT/stow/kitty/.config/nocturne/kitty/kitty.conf"
    assert_file "$T_HOME/.config/nocturne/niri/extra.conf"
    assert_contains "$(cat "$T_HOME/.config/niri/config.kdl")" "native niri"

    run_installer
    assert_eq "$LAST_RC" 0 "second setup exit code"
    local count
    count=$(find "$backup_root" -mindepth 1 -maxdepth 1 -type d | wc -l)
    assert_eq "$count" 1 "backup snapshot count after rerun"

    run_installer uninstall
    assert_eq "$LAST_RC" 0 "uninstall exit code"
    assert_absent "$T_HOME/.config/nocturne/niri/config.kdl"
    assert_absent "$T_HOME/.config/nocturne/noctalia"
    assert_absent "$T_HOME/.config/nocturne/kitty/kitty.conf"
    assert_absent "$T_HOME/.local/bin/noctalia"
    assert_absent "$T_HOME/.local/bin/kitty"
    assert_absent "$T_HOME/.local/bin/starship"
    assert_absent "$T_HOME/.local/bin/btop"
    assert_absent "$T_HOME/.local/bin/htop"
    assert_absent "$T_HOME/.config/systemd/user/niri.service.d/nocturne.conf"
    assert_file "$T_HOME/.config/nocturne/niri/extra.conf"
    assert_contains "$(cat "$T_HOME/.config/niri/config.kdl")" "native niri"

    run_installer restore
    assert_eq "$LAST_RC" 0 "restore exit code"
    assert_file "$T_HOME/.config/nocturne/niri/config.kdl"
    [[ ! -L $T_HOME/.config/nocturne/niri/config.kdl ]] || fail "restored niri config should not be a symlink"
    assert_contains "$(cat "$T_HOME/.config/nocturne/niri/config.kdl")" "old niri"
    assert_contains "$(cat "$T_HOME/.config/nocturne/noctalia/config.toml")" "old noctalia"
    assert_contains "$(cat "$T_HOME/.config/nocturne/kitty/kitty.conf")" "old kitty"
    assert_file "$T_HOME/.config/nocturne/niri/extra.conf"
    assert_contains "$(cat "$T_HOME/.config/niri/config.kdl")" "native niri"
}

test_stale_and_folded_symlinks() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.config/nocturne/niri" "$T_HOME/.config/noctalia"
    ln -s /tmp/foreign-nocturne-niri "$T_HOME/.config/nocturne/niri/config.kdl"
    ln -s "$REPO_ROOT/stow/noctalia/.config/nocturne/noctalia" "$T_HOME/.config/nocturne/noctalia"
    printf 'native noctalia\n' >"$T_HOME/.config/noctalia/config.toml"

    run_installer
    assert_eq "$LAST_RC" 0 "setup exit code"
    [[ -d $T_HOME/.config/nocturne/noctalia && ! -L $T_HOME/.config/nocturne/noctalia ]] || fail "folded symlink should be replaced by a real directory"
    assert_copy_of "$T_HOME/.config/nocturne/niri/config.kdl" "$REPO_ROOT/stow/niri/.config/nocturne/niri/config.kdl"
    assert_copy_of "$T_HOME/.config/nocturne/noctalia/config.toml" "$REPO_ROOT/stow/noctalia/.config/nocturne/noctalia/config.toml"
    assert_contains "$(cat "$T_HOME/.config/noctalia/config.toml")" "native noctalia"

    local snap
    snap=$(find "$T_HOME/.local/state/nocturne/backups" -mindepth 1 -maxdepth 1 -type d | head -n 1)
    assert_contains "$(cat "$snap/manifest.tsv")" "/tmp/foreign-nocturne-niri"
    [[ -L $snap/.config/nocturne/noctalia ]] || fail "folded directory symlink should be preserved in backup"
}

test_current_repo_symlinks_migrate_to_copies() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.config/nocturne/niri" "$T_HOME/.config/nocturne/fastfetch" \
        "$T_HOME/.local/bin"
    ln -s "$REPO_ROOT/stow/niri/.config/nocturne/niri/config.kdl" \
        "$T_HOME/.config/nocturne/niri/config.kdl"
    ln -s "$REPO_ROOT/stow/fastfetch/.config/nocturne/fastfetch/config.jsonc" \
        "$T_HOME/.config/nocturne/fastfetch/config.jsonc"
    ln -s "$REPO_ROOT/stow/fastfetch/.config/nocturne/fastfetch/ellen-joe.ans" \
        "$T_HOME/.config/nocturne/fastfetch/ellen-joe.ans"
    ln -s "$REPO_ROOT/data/integration/wrapper.sh" "$T_HOME/.local/bin/kitty"

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "migration exit code"
    assert_copy_of "$T_HOME/.config/nocturne/niri/config.kdl" "$REPO_ROOT/stow/niri/.config/nocturne/niri/config.kdl"
    assert_copy_of "$T_HOME/.config/nocturne/fastfetch/config.jsonc" "$REPO_ROOT/stow/fastfetch/.config/nocturne/fastfetch/config.jsonc"
    assert_copy_of "$T_HOME/.config/nocturne/fastfetch/ellen-joe.ans" "$REPO_ROOT/stow/fastfetch/.config/nocturne/fastfetch/ellen-joe.ans"
    assert_copy_of "$T_HOME/.local/bin/kitty" "$REPO_ROOT/data/integration/wrapper.sh"
    local snap
    snap=$(find "$T_HOME/.local/state/nocturne/backups" -mindepth 1 -maxdepth 1 -type d | head -n 1)
    [[ -L $snap/.config/nocturne/niri/config.kdl ]] || fail "old repo symlink should be preserved in backup"
    [[ -L $snap/.local/bin/kitty ]] || fail "old wrapper symlink should be preserved in backup"

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "idempotent rerun exit code"
    local count
    count=$(find "$T_HOME/.local/state/nocturne/backups" -mindepth 1 -maxdepth 1 -type d | wc -l)
    assert_eq "$count" 1 "idempotent rerun creates no new backups"
}

test_uninstall_preserves_modified_files() {
    export TEST_FONTS=1
    preinstall_all
    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "setup exit code"
    printf '\n# user edit\n' >>"$T_HOME/.config/nocturne/kitty/kitty.conf"
    run_installer uninstall
    assert_eq "$LAST_RC" 0 "uninstall exit code"
    assert_contains "$(cat "$T_HOME/.config/nocturne/kitty/kitty.conf")" "# user edit"
    assert_absent "$T_HOME/.config/nocturne/niri/config.kdl"
    assert_absent "$T_HOME/.local/bin/fastfetch"
    assert_absent "$T_HOME/.local/state/nocturne/managed-files.tsv"
    assert_absent "$T_HOME/.local/state/nocturne/root"
}

test_legacy_layout_symlinks_migrate() {
    export TEST_FONTS=1
    preinstall_all
    local theme_dir="$T_HOME/.local/state/nocturne/theme"
    mkdir -p "$T_HOME/.config/niri" "$T_HOME/.config/alacritty" \
        "$T_HOME/.config/fish" "$T_HOME/.config/kitty" "$T_HOME/.local/bin" \
        "$T_HOME/.local/share/bash-completion/completions" \
        "$T_HOME/.local/share/zsh/site-functions" \
        "$T_HOME/.config/nocturne/alacritty" "$theme_dir"
    ln -s "$REPO_ROOT/stow/niri/.config/niri/config.kdl" "$T_HOME/.config/niri/config.kdl"
    ln -s "$REPO_ROOT/stow/noctalia/.config/noctalia" "$T_HOME/.config/noctalia"
    ln -s "$REPO_ROOT/alacritty/.config/alacritty/alacritty.toml" "$T_HOME/.config/alacritty/alacritty.toml"
    ln -s "$REPO_ROOT/bin/nocturne" "$T_HOME/.local/bin/nocturne"
    ln -s "$REPO_ROOT/data/integration/wrapper.sh" "$T_HOME/.local/bin/alacritty"
    ln -s "$REPO_ROOT/data/integration/wrapper.sh" "$T_HOME/.local/bin/ghostty"
    ln -s "$REPO_ROOT/cli/completions/nocturne.bash" \
        "$T_HOME/.local/share/bash-completion/completions/nocturne"
    ln -s "$REPO_ROOT/cli/completions/_nocturne" \
        "$T_HOME/.local/share/zsh/site-functions/_nocturne"
    ln -s "$REPO_ROOT/stow/bash/.bashrc" "$T_HOME/.bashrc"
    ln -s "$REPO_ROOT/stow/fish/.config/fish/config.fish" "$T_HOME/.config/fish/config.fish"
    ln -s "$REPO_ROOT/stow/kitty/.config/kitty/kitty.conf" "$T_HOME/.config/kitty/kitty.conf"
    ln -s "$REPO_ROOT/stow/alacritty/.config/nocturne/alacritty/alacritty.toml" \
        "$T_HOME/.config/nocturne/alacritty/alacritty.toml"
    printf 'native niri\n' >"$T_HOME/.config/niri/native.conf"
    printf '# Generated by Nocturne theme: nocturne-crimson (dark).\nbackground = "#0B0E13"\n' \
        >"$theme_dir/alacritty.toml"
    printf 'user owned terminal theme\n' >"$theme_dir/ghostty-colors"

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "legacy layout migration exit code"
    [[ $LAST_OUT != *"Existing configs to back up before installing"* ]] || fail "legacy symlinks should be removed before conflict scanning"
    assert_absent "$T_HOME/.config/niri/config.kdl"
    assert_absent "$T_HOME/.config/noctalia"
    assert_absent "$T_HOME/.config/alacritty/alacritty.toml"
    assert_absent "$T_HOME/.config/fish/config.fish"
    assert_absent "$T_HOME/.config/kitty/kitty.conf"
    assert_absent "$T_HOME/.config/nocturne/alacritty/alacritty.toml"
    assert_absent "$T_HOME/.config/nocturne/alacritty"
    assert_absent "$T_HOME/.bashrc"
    assert_absent "$T_HOME/.local/bin/alacritty"
    assert_absent "$T_HOME/.local/bin/ghostty"
    assert_absent "$T_HOME/.local/share/bash-completion/completions/nocturne"
    assert_absent "$T_HOME/.local/share/zsh/site-functions/_nocturne"
    assert_absent "$theme_dir/alacritty.toml"
    assert_file "$theme_dir/ghostty-colors"
    assert_contains "$(cat "$theme_dir/ghostty-colors")" "user owned terminal theme"
    assert_file "$T_HOME/.config/niri/native.conf"
    assert_copy_of "$T_HOME/.config/nocturne/niri/config.kdl" "$REPO_ROOT/stow/niri/.config/nocturne/niri/config.kdl"
    assert_copy_of "$T_HOME/.config/nocturne/noctalia/config.toml" "$REPO_ROOT/stow/noctalia/.config/nocturne/noctalia/config.toml"
    assert_copy_of "$T_HOME/.config/nocturne/kitty/kitty.conf" "$REPO_ROOT/stow/kitty/.config/nocturne/kitty/kitty.conf"
    assert_copy_of "$T_HOME/.config/nocturne/fish/config.fish" "$REPO_ROOT/stow/fish/.config/nocturne/fish/config.fish"
    assert_copy_of "$T_HOME/.config/nocturne/starship/starship.toml" "$REPO_ROOT/stow/starship/.config/nocturne/starship/starship.toml"
    assert_copy_of "$T_HOME/.local/bin/nocturne" "$REPO_ROOT/cli/bin/nocturne"
    assert_copy_of "$T_HOME/.local/bin/kitty" "$REPO_ROOT/data/integration/wrapper.sh"
    assert_absent "$T_HOME/.local/state/nocturne/backups"
    assert_absent "$T_HOME/.local/state/nocturne/shell-backups"
}

test_validation_failure_rolls_back() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.config/nocturne/niri" "$T_HOME/.config/niri"
    printf 'old niri\n' >"$T_HOME/.config/nocturne/niri/config.kdl"
    printf 'native niri\n' >"$T_HOME/.config/niri/config.kdl"
    TEST_NIRI_FAIL=1 run_installer
    [[ $LAST_RC -ne 0 ]] || fail "setup should fail when niri validation fails"
    assert_file "$T_HOME/.config/nocturne/niri/config.kdl"
    [[ ! -L $T_HOME/.config/nocturne/niri/config.kdl ]] || fail "rolled back config should be a regular file"
    assert_contains "$(cat "$T_HOME/.config/nocturne/niri/config.kdl")" "old niri"
    assert_contains "$(cat "$T_HOME/.config/niri/config.kdl")" "native niri"
    assert_absent "$T_HOME/.config/nocturne/noctalia"
    assert_absent "$T_HOME/.local/bin/noctalia"
    assert_absent "$T_HOME/.local/bin/kitty"
    assert_absent "$T_HOME/.local/bin/starship"
    assert_absent "$T_HOME/.local/bin/nocturne"
    assert_absent "$T_HOME/.config/fish/conf.d/nocturne.fish"
    assert_absent "$T_HOME/.config/systemd/user/niri.service.d/nocturne.conf"
    assert_eq "$(cat "$T_PACMAN/login-shell")" "/usr/bin/bash" "login shell unchanged after rollback"
    assert_absent "$T_PACMAN/chsh.log"
    assert_absent "$T_HOME/.local/state/nocturne/default-shell.tsv"
    local remaining=0
    if [[ -d $T_HOME/.local/state/nocturne/backups ]]; then
        remaining=$(find "$T_HOME/.local/state/nocturne/backups" -mindepth 1 | wc -l)
    fi
    assert_eq "$remaining" 0 "leftover backup entries after rollback"
}

test_restore_preserves_current_files() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.config/nocturne/niri"
    printf 'old niri\n' >"$T_HOME/.config/nocturne/niri/config.kdl"
    run_installer
    assert_eq "$LAST_RC" 0 "setup exit code"

    rm -- "$T_HOME/.config/nocturne/niri/config.kdl"
    printf 'new current\n' >"$T_HOME/.config/nocturne/niri/config.kdl"
    run_installer restore
    assert_eq "$LAST_RC" 0 "restore exit code"
    assert_contains "$(cat "$T_HOME/.config/nocturne/niri/config.kdl")" "old niri"
    local pre_snap
    pre_snap=$(find "$T_HOME/.local/state/nocturne/backups" -mindepth 1 -maxdepth 1 -type d -name '*-pre-restore' | head -n 1)
    [[ -n $pre_snap ]] || fail "expected a pre-restore snapshot"
    assert_file "$pre_snap/.config/nocturne/niri/config.kdl"
    assert_contains "$(cat "$pre_snap/.config/nocturne/niri/config.kdl")" "new current"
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
    assert_absent "$T_HOME/Pictures"
    assert_contains "$LAST_OUT" "[dry-run] install default wallpaper to $T_HOME/Pictures/Wallpapers/Ellen.png"
    assert_contains "$LAST_OUT" "[dry-run] install animated wallpaper to $T_HOME/Pictures/Wallpapers/Ellen.mp4"
    assert_contains "$LAST_OUT" "[dry-run] write mpvpaper default assignment for $T_HOME/Pictures/Wallpapers/Ellen.mp4"
    assert_contains "$LAST_OUT" "[dry-run] replace global OpenCode skills with 27 mandatory skills"
    [[ ! -e $T_STUB/niri ]] || fail "dry-run should not install package commands"
    [[ ! -e $T_STUB/fastfetch ]] || fail "dry-run should not install fastfetch"
}

test_custom_xdg_config_home_rejected() {
    export TEST_FONTS=1
    preinstall_all
    export TEST_XDG_CONFIG_HOME="$T_HOME/custom-config"
    run_installer
    [[ $LAST_RC -ne 0 ]] || fail "setup should reject a custom XDG_CONFIG_HOME"
    assert_contains "$LAST_OUT" "XDG_CONFIG_HOME"
    assert_absent "$T_HOME/custom-config"
    assert_absent "$T_HOME/.config/nocturne"
    assert_absent "$T_HOME/.config/niri"
    assert_absent "$T_HOME/.config/noctalia"
}

test_non_arch_fallback_with_commands() {
    export TEST_FONTS=1
    rm -- "$T_STUB/pacman"
    preinstall niri
    preinstall noctalia
    preinstall kitty
    preinstall fish
    preinstall fastfetch
    preinstall starship
    preinstall swaylock
    run_installer
    assert_eq "$LAST_RC" 0 "non-Arch setup exit code"
    assert_contains "$LAST_OUT" "pacman not found"
    assert_copy_of "$T_HOME/.config/nocturne/niri/config.kdl" "$REPO_ROOT/stow/niri/.config/nocturne/niri/config.kdl"
}

test_non_arch_missing_core_fails() {
    export TEST_FONTS=1
    rm -- "$T_STUB/pacman"
    run_installer
    [[ $LAST_RC -ne 0 ]] || fail "non-Arch setup should fail without core commands"
    assert_contains "$LAST_OUT" "Missing required commands"
    assert_absent "$T_HOME/.config/nocturne"
}

test_skip_packages_installs_dotfiles() {
    export TEST_FONTS=1
    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "skip-packages exit code"
    assert_no_install_call
    assert_absent "$T_PACMAN/sudo.log"
    assert_copy_of "$T_HOME/.config/nocturne/niri/config.kdl" "$REPO_ROOT/stow/niri/.config/nocturne/niri/config.kdl"
}

test_skip_packages_installs_fastfetch_without_stow() {
    export TEST_FONTS=1
    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "skip-packages exit code without stow"
    assert_absent "$T_STUB/stow"
    assert_copy_of "$T_HOME/.config/nocturne/fastfetch/config.jsonc" \
        "$REPO_ROOT/stow/fastfetch/.config/nocturne/fastfetch/config.jsonc"
    assert_copy_of "$T_HOME/.config/nocturne/fastfetch/ellen-joe.ans" \
        "$REPO_ROOT/stow/fastfetch/.config/nocturne/fastfetch/ellen-joe.ans"
    assert_copy_of "$T_HOME/.local/bin/fastfetch" "$REPO_ROOT/data/integration/wrapper.sh"
}

test_doctor_is_read_only() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.config/nocturne/niri"
    printf 'existing\n' >"$T_HOME/.config/nocturne/niri/config.kdl"
    run_installer doctor
    assert_eq "$LAST_RC" 0 "doctor exit code"
    assert_contains "$LAST_OUT" "Packages"
    assert_contains "$LAST_OUT" "Dotfiles"
    assert_contains "$LAST_OUT" "Theme"
    assert_contains "$LAST_OUT" "not installed"
    [[ ! -L $T_HOME/.config/nocturne/niri/config.kdl ]] || fail "doctor should not link configs"
    assert_contains "$(cat "$T_HOME/.config/nocturne/niri/config.kdl")" "existing"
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
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/niri-colors.kdl")" 'active-color "#EA5367B3"'
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/kitty-colors.conf")" 'background #0B0E13'

    local theme_dir="$T_HOME/.local/state/nocturne/theme" file
    for file in niri-colors.kdl kitty-colors.conf gtk.css thunar.css nocturne.theme htoprc; do
        assert_file "$theme_dir/$file"
        assert_eq "$(stat -c %a "$theme_dir/$file")" 644 "mode of $file"
    done
    assert_absent "$theme_dir/alacritty.toml"
    assert_absent "$theme_dir/ghostty-colors"
    assert_absent "$theme_dir/foot-colors.ini"
    assert_absent "$theme_dir/wezterm-colors.lua"
    assert_contains "$(cat "$theme_dir/kitty-colors.conf")" 'background #0B0E13'
    assert_contains "$(cat "$theme_dir/kitty-colors.conf")" 'color1 #F05A68'
    assert_contains "$(cat "$theme_dir/kitty-colors.conf")" 'active_tab_background #141922'
    assert_contains "$(cat "$theme_dir/nocturne.theme")" 'theme[hi_fg]="#EA5367"'
    assert_contains "$(cat "$theme_dir/htoprc")" 'color_highlight=#EA5367'
    assert_contains "$(cat "$theme_dir/htoprc")" 'color_background=#0B0E13'
    printf -- '-- Generated by Nocturne theme: nocturne-crimson (dark).\n' >"$theme_dir/nvim.lua"
    printf 'user file\n' >"$theme_dir/vim.vim"
    sed -i 's/^sort_key=46$/sort_key=99/' "$theme_dir/htoprc"

    : >"$T_PACMAN/noctalia.log"
    TEST_NOCTALIA_RUNNING=1 run_installer theme set nocturne-monochrome light
    assert_eq "$LAST_RC" 0 "theme set exit code"
    assert_contains "$LAST_OUT" "Theme set to nocturne-monochrome (light, resolved light)."
    assert_contains "$LAST_OUT" "Noctalia palette updated: NocturneMonochrome, mode light."
    assert_eq "$(cat "$T_HOME/.local/state/nocturne/theme/state")" $'profile=nocturne-monochrome\nmode=light\nresolved=light' "theme state"
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/niri-colors.kdl")" 'active-color "#2B3038B3"'
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/kitty-colors.conf")" 'background #F2F1EE'
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/kitty-colors.conf")" 'foreground #15171A'
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/nocturne.theme")" 'theme[hi_fg]="#2B3038"'
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/htoprc")" 'color_highlight=#2B3038'
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/htoprc")" 'sort_key=99'
    assert_absent "$theme_dir/nvim.lua"
    assert_contains "$(cat "$theme_dir/vim.vim")" "user file"
    log=$(cat "$T_PACMAN/noctalia.log")
    assert_contains "$log" "color-scheme-set custom NocturneMonochrome"
    assert_contains "$log" "theme-mode-set light"

    : >"$T_PACMAN/noctalia.log"
    TEST_NOCTALIA_RUNNING=1 run_installer
    assert_eq "$LAST_RC" 0 "second setup exit code"
    assert_contains "$LAST_OUT" "Resetting theme to default nocturne-crimson (dark)."
    assert_eq "$(cat "$T_HOME/.local/state/nocturne/theme/state")" $'profile=nocturne-crimson\nmode=dark\nresolved=dark' "setup resets theme to default"
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/niri-colors.kdl")" 'active-color "#EA5367B3"'
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/kitty-colors.conf")" 'background #0B0E13'
    log=$(cat "$T_PACMAN/noctalia.log")
    assert_contains "$log" "color-scheme-set custom NocturneCrimson"
    assert_contains "$log" "theme-mode-set dark"
    assert_contains "$LAST_OUT" "Noctalia theme applied: NocturneCrimson, mode dark."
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
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/kitty-colors.conf")" 'background #F4EFE8'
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
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/kitty-colors.conf")" 'background #0B0E13'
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
    local before_state before_niri before_kitty
    before_state=$(cat "$theme_dir/state")
    before_niri=$(cat "$theme_dir/niri-colors.kdl")
    before_kitty=$(cat "$theme_dir/kitty-colors.conf")

    TEST_NIRI_FAIL=1 run_installer theme set nocturne-monochrome light
    [[ $LAST_RC -ne 0 ]] || fail "theme set should fail when niri validation fails"
    assert_contains "$LAST_OUT" "Generated Niri colors failed validation"
    assert_eq "$(cat "$theme_dir/state")" "$before_state" "state unchanged after failed validation"
    assert_eq "$(cat "$theme_dir/niri-colors.kdl")" "$before_niri" "niri colors unchanged after failed validation"
    assert_eq "$(cat "$theme_dir/kitty-colors.conf")" "$before_kitty" "kitty colors unchanged after failed validation"
    local leftovers
    leftovers=$(find "$theme_dir" -maxdepth 1 -name '.render.*' | wc -l)
    assert_eq "$leftovers" 0 "no temporary render directories left behind"

    run_installer theme mode light
    assert_eq "$LAST_RC" 0 "theme mode light"
    assert_contains "$LAST_OUT" "Noctalia is not running; only generated theme files were updated"
    assert_contains "$(cat "$theme_dir/state")" "mode=light"
    assert_contains "$(cat "$theme_dir/state")" "resolved=light"
    assert_contains "$(cat "$theme_dir/kitty-colors.conf")" 'background #F4EFE8'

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

test_fixed_package_list() {
    local out
    out=$(
        export NOCTURNE_ROOT="$REPO_ROOT"
        # shellcheck source=/dev/null
        source "$REPO_ROOT/lib/common.sh"
        # shellcheck source=/dev/null
        source "$REPO_ROOT/lib/packages.sh"
        local pkg
        local -A seen=()
        for pkg in "${CORE_PACKAGES[@]}" "${OFFICIAL_PACKAGES[@]}" "${AUR_PACKAGES[@]}"; do
            valid_name_token "$pkg" || printf 'invalid:%s\n' "$pkg"
            if [[ -n ${seen[$pkg]:-} ]]; then printf 'duplicate:%s\n' "$pkg"; fi
            seen[$pkg]=1
        done
        printf 'counts %s %s %s\n' \
            "${#CORE_PACKAGES[@]}" "${#OFFICIAL_PACKAGES[@]}" "${#AUR_PACKAGES[@]}"
    )
    assert_contains "$out" "counts 17 104 9"
    [[ $out != *invalid:* ]] || fail "invalid package name in fixed list: $out"
    [[ $out != *duplicate:* ]] || fail "duplicate package in fixed list: $out"

    local option
    for option in --packages --groups --components --wizard --no-wizard; do
        run_installer "$option" x --dry-run
        [[ $LAST_RC -ne 0 ]] || fail "$option should be rejected"
        assert_contains "$LAST_OUT" "unknown option: $option"
    done
    run_installer catalog
    [[ $LAST_RC -ne 0 ]] || fail "catalog command should be rejected"
    assert_contains "$LAST_OUT" "unknown command: catalog"
}

test_fixed_core_components_and_theme() {
    export TEST_FONTS=1
    preinstall_all
    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "core setup exit code"
    assert_contains "$LAST_OUT" "Official packages: 104 required"
    assert_contains "$LAST_OUT" "Dotfile components: niri noctalia kitty fish starship fastfetch btop opencode"
    assert_contains "$LAST_OUT" "AUR packages: brave-origin-bin dxvk-bin feroxbuster ffuf mpvpaper proton-ge-custom-bin spicetify-cli spotify suricata"

    assert_copy_of "$T_HOME/.config/nocturne/niri/config.kdl" "$REPO_ROOT/stow/niri/.config/nocturne/niri/config.kdl"
    assert_copy_of "$T_HOME/.config/nocturne/noctalia/config.toml" "$REPO_ROOT/stow/noctalia/.config/nocturne/noctalia/config.toml"
    assert_copy_of "$T_HOME/.config/nocturne/kitty/kitty.conf" "$REPO_ROOT/stow/kitty/.config/nocturne/kitty/kitty.conf"
    assert_copy_of "$T_HOME/.config/nocturne/fish/config.fish" "$REPO_ROOT/stow/fish/.config/nocturne/fish/config.fish"
    assert_copy_of "$T_HOME/.config/nocturne/starship/starship.toml" "$REPO_ROOT/stow/starship/.config/nocturne/starship/starship.toml"
    assert_copy_of "$T_HOME/.config/nocturne/btop/btop.conf" "$REPO_ROOT/stow/btop/.config/nocturne/btop/btop.conf"
    assert_copy_of "$T_HOME/.config/systemd/user/niri.service.d/nocturne.conf" "$REPO_ROOT/data/integration/niri.service.conf"
    assert_copy_of "$T_HOME/.config/uwsm/env-niri.d/nocturne" "$REPO_ROOT/data/integration/uwsm-niri-env.sh"
    assert_copy_of "$T_HOME/.config/fish/conf.d/nocturne.fish" "$REPO_ROOT/data/integration/fish-nocturne.fish"
    assert_copy_of "$T_HOME/.local/bin/noctalia" "$REPO_ROOT/data/integration/wrapper.sh"
    assert_copy_of "$T_HOME/.local/bin/kitty" "$REPO_ROOT/data/integration/wrapper.sh"
    assert_copy_of "$T_HOME/.local/bin/starship" "$REPO_ROOT/data/integration/wrapper.sh"
    assert_copy_of "$T_HOME/.local/bin/btop" "$REPO_ROOT/data/integration/wrapper.sh"
    assert_copy_of "$T_HOME/.local/bin/htop" "$REPO_ROOT/data/integration/wrapper.sh"
    assert_copy_of "$T_HOME/.local/bin/nocturne" "$REPO_ROOT/cli/bin/nocturne"
    assert_copy_of "$T_HOME/.local/share/fish/completions/nocturne.fish" "$REPO_ROOT/cli/completions/nocturne.fish"
    assert_absent "$T_HOME/.local/bin/alacritty"
    assert_absent "$T_HOME/.local/bin/ghostty"
    assert_absent "$T_HOME/.local/bin/foot"
    assert_absent "$T_HOME/.local/bin/wezterm"
    assert_absent "$T_HOME/.local/bin/zeditor"
    assert_absent "$T_HOME/.local/share/bash-completion/completions/nocturne"
    assert_absent "$T_HOME/.local/share/zsh/site-functions/_nocturne"
    assert_absent "$T_HOME/.config/nocturne/alacritty/alacritty.toml"
    assert_absent "$T_HOME/.config/nocturne/bash/bashrc"
    assert_absent "$T_HOME/.config/nocturne/zsh/zshrc"
    assert_absent "$T_HOME/.config/nocturne/zed/settings.json"
    assert_absent "$T_HOME/.config/niri"
    assert_absent "$T_HOME/.config/noctalia"
    assert_absent "$T_HOME/.config/kitty"
    assert_absent "$T_HOME/.config/fish/config.fish"
    assert_absent "$T_HOME/.config/starship.toml"

    local theme_dir="$T_HOME/.local/state/nocturne/theme"
    local file
    for file in niri-colors.kdl kitty-colors.conf gtk.css thunar.css nocturne.theme htoprc; do
        assert_file "$theme_dir/$file"
        assert_eq "$(stat -c %a "$theme_dir/$file")" 644 "mode of $file"
    done
    assert_absent "$theme_dir/alacritty.toml"
    assert_absent "$theme_dir/ghostty-colors"
    assert_absent "$theme_dir/foot-colors.ini"
    assert_absent "$theme_dir/wezterm-colors.lua"
    assert_contains "$(cat "$theme_dir/kitty-colors.conf")" 'background #0B0E13'
    assert_contains "$(cat "$theme_dir/niri-colors.kdl")" 'active-color "#EA5367B3"'

    run_installer uninstall
    assert_eq "$LAST_RC" 0 "uninstall core components exit code"
    assert_absent "$T_HOME/.config/nocturne/niri/config.kdl"
    assert_absent "$T_HOME/.config/nocturne/noctalia/config.toml"
    assert_absent "$T_HOME/.config/nocturne/kitty/kitty.conf"
    assert_absent "$T_HOME/.config/nocturne/fish/config.fish"
    assert_absent "$T_HOME/.config/nocturne/starship/starship.toml"
    assert_absent "$T_HOME/.config/nocturne/btop/btop.conf"
    assert_absent "$T_HOME/.config/systemd/user/niri.service.d/nocturne.conf"
    assert_absent "$T_HOME/.config/uwsm/env-niri.d/nocturne"
    assert_absent "$T_HOME/.config/fish/conf.d/nocturne.fish"
    assert_absent "$T_HOME/.local/bin/noctalia"
    assert_absent "$T_HOME/.local/bin/kitty"
    assert_absent "$T_HOME/.local/bin/starship"
    assert_absent "$T_HOME/.local/bin/btop"
    assert_absent "$T_HOME/.local/bin/htop"
    assert_absent "$T_HOME/.local/bin/nocturne"
    assert_absent "$T_HOME/.local/share/fish/completions/nocturne.fish"
    assert_eq "$(cat "$T_PACMAN/login-shell")" "/usr/bin/bash" "uninstall restores login shell"
    assert_absent "$T_HOME/.local/state/nocturne/default-shell.tsv"
}





test_gtk_thunar_sddm_and_uwsm_setup() {
    export TEST_FONTS=1
    preinstall_all
    local sddm_theme="$T_HOME/.test-sddm/themes/nocturne"
    local sddm_conf_dir="$T_HOME/.test-sddm/sddm.conf.d"
    local sddm_conf="$sddm_conf_dir/99-nocturne.conf"
    mkdir -p "$T_HOME/.config/gtk-3.0" "$T_HOME/.config/gtk-4.0" "$sddm_theme" "$sddm_conf_dir"
    printf 'original gtk3
' >"$T_HOME/.config/gtk-3.0/gtk.css"
    printf 'original thunar3
' >"$T_HOME/.config/gtk-3.0/thunar.css"
    printf 'original gtk4
' >"$T_HOME/.config/gtk-4.0/gtk.css"
    printf 'original thunar4
' >"$T_HOME/.config/gtk-4.0/thunar.css"
    printf 'legacy sddm theme
' >"$sddm_theme/legacy.txt"
    printf '[Theme]\nCurrent=legacy\n' >"$sddm_conf"

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "setup exit code"
    assert_copy_of "$T_HOME/.config/uwsm/env-niri.d/nocturne" "$REPO_ROOT/data/integration/uwsm-niri-env.sh"

    local rel
    for rel in gtk-3.0/gtk.css gtk-3.0/thunar.css gtk-4.0/gtk.css gtk-4.0/thunar.css; do
        assert_file "$T_HOME/.config/$rel"
        assert_eq "$(stat -c %a "$T_HOME/.config/$rel")" 644 "mode of $rel"
        assert_contains "$(cat "$T_HOME/.config/$rel")" "Generated by Nocturne theme: nocturne-crimson (dark)."
    done
    assert_contains "$(cat "$T_HOME/.config/gtk-3.0/gtk.css")" '@define-color accent_color #EA5367;'
    assert_contains "$(cat "$T_HOME/.config/gtk-4.0/gtk.css")" '@import "thunar.css";'
    assert_contains "$(cat "$T_HOME/.config/gtk-3.0/thunar.css")" '.thunar .frame.standard-view'
    assert_contains "$(cat "$T_HOME/.config/gtk-4.0/thunar.css")" 'background-color: #0B0E13;'
    assert_file "$T_HOME/.local/state/nocturne/gtk-backups/$(ls "$T_HOME/.local/state/nocturne/gtk-backups")/.config/gtk-3.0/gtk.css"

    local file
    for file in metadata.desktop Main.qml theme.conf Ellen.png .nocturne-theme; do
        assert_file "$sddm_theme/$file"
    done
    assert_eq "$(stat -c %a "$sddm_theme/Main.qml")" 644 "SDDM Main.qml mode"
    cmp -s "$sddm_theme/Ellen.png" "$REPO_ROOT/data/wallpapers/Ellen.png" ||
        fail "SDDM theme should contain the shipped Ellen.png"
    assert_contains "$(cat "$sddm_theme/metadata.desktop")" "Author=Evren"
    assert_contains "$(cat "$sddm_conf")" "Current=nocturne"
    assert_contains "$(cat "$T_PACMAN/systemctl.log")" "enable sddm.service"
    assert_contains "$(cat "$T_PACMAN/sudo.log")" "systemctl enable sddm.service"

    run_installer theme set nocturne-monochrome light
    assert_eq "$LAST_RC" 0 "theme set exit code"
    assert_contains "$(cat "$T_HOME/.config/gtk-3.0/gtk.css")" "Generated by Nocturne theme: nocturne-monochrome (light)."
    assert_contains "$(cat "$T_HOME/.config/gtk-4.0/thunar.css")" "Generated by Nocturne theme: nocturne-monochrome (light)."

    run_installer uninstall
    assert_eq "$LAST_RC" 0 "uninstall exit code"
    assert_absent "$T_HOME/.config/uwsm/env-niri.d/nocturne"
    assert_eq "$(cat "$T_HOME/.config/gtk-3.0/gtk.css")" "original gtk3" "restored gtk3 css"
    assert_eq "$(cat "$T_HOME/.config/gtk-3.0/thunar.css")" "original thunar3" "restored thunar3 css"
    assert_eq "$(cat "$T_HOME/.config/gtk-4.0/gtk.css")" "original gtk4" "restored gtk4 css"
    assert_eq "$(cat "$T_HOME/.config/gtk-4.0/thunar.css")" "original thunar4" "restored thunar4 css"
    assert_file "$sddm_theme/legacy.txt"
    assert_absent "$sddm_theme/Main.qml"
    assert_eq "$(cat "$sddm_conf")" $'[Theme]\nCurrent=legacy' "restored SDDM config"
    assert_absent "$T_HOME/.local/state/nocturne/gtk-theme.backup"
    assert_absent "$T_HOME/.local/state/nocturne/sddm-system.backup"
}

test_gtk_and_sddm_rollback_on_failure() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.config/gtk-3.0"
    printf 'original gtk3\n' >"$T_HOME/.config/gtk-3.0/gtk.css"
    printf 'not a directory\n' >"$T_HOME/.config/gtk-4.0"
    run_installer --skip-packages
    [[ $LAST_RC -ne 0 ]] || fail "setup should fail when GTK theme installation fails"
    assert_contains "$LAST_OUT" "previous files were restored"
    assert_eq "$(cat "$T_HOME/.config/gtk-3.0/gtk.css")" "original gtk3" "gtk3 css restored after failure"
    assert_absent "$T_HOME/.config/gtk-3.0/thunar.css"
    assert_eq "$(cat "$T_HOME/.config/gtk-4.0")" "not a directory" "unrelated file preserved"
    assert_absent "$T_HOME/.local/state/nocturne/gtk-backups"
    local leftovers
    leftovers=$(find "$T_HOME/.local/state/nocturne" -maxdepth 1 -name '.gtk-*' | wc -l)
    assert_eq "$leftovers" 0 "no GTK staging or rollback directories left behind"

    rm -f "$T_HOME/.config/gtk-4.0"
    rm -rf "$T_HOME/.config/gtk-3.0" "$T_HOME/.config/gtk-4.0"
    local sddm_theme="$T_HOME/.test-sddm/themes/nocturne"
    local sddm_conf_dir="$T_HOME/.test-sddm/sddm.conf.d"
    local sddm_conf="$sddm_conf_dir/99-nocturne.conf"
    mkdir -p "$sddm_theme" "$sddm_conf_dir"
    printf 'legacy sddm theme\n' >"$sddm_theme/legacy.txt"
    printf '[Theme]\nCurrent=legacy\n' >"$sddm_conf"
    TEST_SYSTEMCTL_FAIL=1 run_installer --skip-packages
    [[ $LAST_RC -ne 0 ]] || fail "setup should fail when systemctl enable sddm fails"
    assert_contains "$LAST_OUT" "Rolling back."
    assert_file "$sddm_theme/legacy.txt"
    assert_absent "$sddm_theme/Main.qml"
    assert_eq "$(cat "$sddm_conf")" $'[Theme]\nCurrent=legacy' "SDDM config restored after failure"
    assert_absent "$T_HOME/.local/state/nocturne/sddm-system.backup"
    assert_absent "$T_HOME/.local/state/nocturne/sddm-backups"
    leftovers=$(find "$T_HOME/.local/state/nocturne" -maxdepth 1 -name '.sddm.*' | wc -l)
    assert_eq "$leftovers" 0 "no SDDM rollback directories left behind"
}

test_theme_backup_refresh_and_preserve_user_state() {
    export TEST_FONTS=1
    preinstall_all
    local gtk3="$T_HOME/.config/gtk-3.0/gtk.css"
    local gtk4="$T_HOME/.config/gtk-4.0/gtk.css"
    local sddm_theme="$T_HOME/.test-sddm/themes/nocturne"
    local sddm_conf_dir="$T_HOME/.test-sddm/sddm.conf.d"
    local sddm_conf="$sddm_conf_dir/99-nocturne.conf"

    mkdir -p "${gtk3%/*}" "${gtk4%/*}" "$sddm_theme" "$sddm_conf_dir"
    printf 'original gtk3\n' >"$gtk3"
    printf 'original gtk4\n' >"$gtk4"
    printf 'legacy theme v1\n' >"$sddm_theme/legacy.txt"
    printf '[Theme]\nCurrent=legacy-v1\n' >"$sddm_conf"

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "first setup exit code"

    printf 'user gtk3 v2\n' >"$gtk3"
    rm -rf "$sddm_theme"
    mkdir -p "$sddm_theme"
    printf 'custom theme v2\n' >"$sddm_theme/custom.txt"
    printf '[Theme]\nCurrent=custom-v2\n' >"$sddm_conf"

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "second setup exit code"
    local gtk_snap sddm_snap
    gtk_snap=$(find "$T_HOME/.local/state/nocturne/gtk-backups" -mindepth 1 -maxdepth 1 -type d | head -n 1)
    sddm_snap=$(find "$T_HOME/.local/state/nocturne/sddm-backups" -mindepth 1 -maxdepth 1 -type d | head -n 1)
    assert_eq "$(cat "$gtk_snap/.config/gtk-3.0/gtk.css")" "user gtk3 v2" "GTK backup refreshed"
    assert_eq "$(cat "$sddm_snap/theme/custom.txt")" "custom theme v2" "SDDM theme backup refreshed"
    assert_eq "$(cat "$sddm_snap/99-nocturne.conf")" $'[Theme]\nCurrent=custom-v2' "SDDM config backup refreshed"
    assert_contains "$(cat "$gtk3")" "Generated by Nocturne theme:"
    assert_file "$sddm_theme/.nocturne-theme"

    run_installer uninstall
    assert_eq "$LAST_RC" 0 "first uninstall exit code"
    assert_eq "$(cat "$gtk3")" "user gtk3 v2" "GTK restore uses latest backup"
    assert_eq "$(cat "$gtk4")" "original gtk4" "GTK4 original restored"
    assert_absent "$sddm_theme/.nocturne-theme"
    assert_eq "$(cat "$sddm_theme/custom.txt")" "custom theme v2" "SDDM restore uses latest backup"
    assert_eq "$(cat "$sddm_conf")" $'[Theme]\nCurrent=custom-v2' "SDDM config restore uses latest backup"
    assert_absent "$T_HOME/.local/state/nocturne/gtk-backups"
    assert_absent "$T_HOME/.local/state/nocturne/sddm-backups"

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "third setup exit code"
    printf 'user gtk3 v3\n' >"$gtk3"
    rm -rf "$sddm_theme"
    mkdir -p "$sddm_theme"
    printf 'custom theme v3\n' >"$sddm_theme/custom.txt"
    printf '[Theme]\nCurrent=custom-v3\n' >"$sddm_conf"

    run_installer uninstall
    assert_eq "$LAST_RC" 0 "second uninstall exit code"
    assert_eq "$(cat "$gtk3")" "user gtk3 v3" "uninstall preserves current GTK files"
    assert_eq "$(cat "$gtk4")" "original gtk4" "uninstall restores only missing GTK files"
    assert_eq "$(cat "$sddm_theme/custom.txt")" "custom theme v3" "uninstall preserves current SDDM theme"
    assert_eq "$(cat "$sddm_conf")" $'[Theme]\nCurrent=custom-v3' "uninstall preserves current SDDM config"
    assert_absent "$T_HOME/.local/state/nocturne/gtk-backups"
    assert_absent "$T_HOME/.local/state/nocturne/gtk-theme.backup"
    assert_absent "$T_HOME/.local/state/nocturne/sddm-backups"
    assert_absent "$T_HOME/.local/state/nocturne/sddm-system.backup"
}

test_aur_default_paru_bootstrap_dry_run() {
    export TEST_FONTS=1
    preinstall_official
    run_installer --dry-run
    assert_eq "$LAST_RC" 0 "AUR dry-run exit code"
    assert_contains "$LAST_OUT" "Missing AUR packages: brave-origin-bin dxvk-bin feroxbuster ffuf mpvpaper proton-ge-custom-bin spicetify-cli spotify suricata"
    assert_contains "$LAST_OUT" "https://aur.archlinux.org/paru.git"
    assert_contains "$LAST_OUT" "makepkg -si --noconfirm"
    assert_contains "$LAST_OUT" "paru -S --needed --noconfirm brave-origin-bin dxvk-bin feroxbuster ffuf mpvpaper proton-ge-custom-bin spicetify-cli spotify suricata"
    [[ $LAST_OUT != *"approved"* ]] || fail "bootstrap should not ask for confirmation"
    assert_absent "$T_HOME/.local/bin/nocturne"
}

test_aur_uses_installed_yay() {
    export TEST_FONTS=1
    preinstall_official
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
if grep -qxF spicetify-cli "$TEST_PACMAN_STATE/installed"; then
    cp "$TEST_TEMPLATES/spicetify" "$TEST_STUB_DIR/spicetify"
    chmod +x "$TEST_STUB_DIR/spicetify"
fi
exit 0
EOF
    chmod +x "$T_STUB/yay"
    run_installer
    assert_eq "$LAST_RC" 0 "AUR install exit code"
    assert_contains "$LAST_OUT" "Missing AUR packages: brave-origin-bin dxvk-bin feroxbuster ffuf mpvpaper proton-ge-custom-bin spicetify-cli spotify suricata"
    assert_contains "$LAST_OUT" "Installing AUR packages with yay: brave-origin-bin dxvk-bin feroxbuster ffuf mpvpaper proton-ge-custom-bin spicetify-cli spotify suricata"
    assert_contains "$LAST_OUT" "AUR packages ready."
    assert_file "$T_PACMAN/yay.log"
    assert_contains "$(cat "$T_PACMAN/yay.log")" "-S --needed --noconfirm brave-origin-bin dxvk-bin feroxbuster ffuf mpvpaper proton-ge-custom-bin spicetify-cli spotify suricata"
    assert_copy_of "$T_HOME/.config/nocturne/niri/config.kdl" "$REPO_ROOT/stow/niri/.config/nocturne/niri/config.kdl"
}

test_aur_prefers_paru_when_both_installed() {
    export TEST_FONTS=1
    preinstall_official
    cat >"$T_STUB/paru" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$TEST_PACMAN_STATE/paru.log"
for arg in "$@"; do
    case "$arg" in
        -*) ;;
        *) grep -qxF -- "$arg" "$TEST_PACMAN_STATE/installed" || printf '%s\n' "$arg" >> "$TEST_PACMAN_STATE/installed" ;;
    esac
done
if grep -qxF spicetify-cli "$TEST_PACMAN_STATE/installed"; then
    cp "$TEST_TEMPLATES/spicetify" "$TEST_STUB_DIR/spicetify"
    chmod +x "$TEST_STUB_DIR/spicetify"
fi
exit 0
EOF
    chmod +x "$T_STUB/paru"
    cat >"$T_STUB/yay" <<'EOF'
#!/usr/bin/env bash
exit 99
EOF
    chmod +x "$T_STUB/yay"
    run_installer
    assert_eq "$LAST_RC" 0 "AUR install with both helpers exit code"
    assert_contains "$LAST_OUT" "Installing AUR packages with paru: brave-origin-bin dxvk-bin feroxbuster ffuf mpvpaper proton-ge-custom-bin spicetify-cli spotify suricata"
    assert_file "$T_PACMAN/paru.log"
    assert_absent "$T_PACMAN/yay.log"
}

test_profiles_save_load_delete() {
    export TEST_FONTS=1
    preinstall_all
    run_installer --skip-packages --backup-retention 5 --save-profile workstation
    assert_eq "$LAST_RC" 0 "profile save setup exit code"
    local profile_file="$T_HOME/.config/nocturne/install.conf"
    assert_file "$profile_file"
    local content
    content=$(cat "$profile_file")
    assert_contains "$content" "[profile workstation]"
    assert_contains "$content" "backup_retention=5"
    [[ $content != *"packages="* ]] || fail "profile should not store package selection"
    [[ $content != *"components="* ]] || fail "profile should not store component selection"
    [[ $content != *"aur_helper="* ]] || fail "profile should not store an AUR helper"

    run_installer profile list
    assert_eq "$LAST_RC" 0 "profile list exit code"
    assert_contains "$LAST_OUT" "workstation"

    run_installer profile show workstation
    assert_eq "$LAST_RC" 0 "profile show exit code"
    assert_contains "$LAST_OUT" "Backup retention: 5"

    run_installer --skip-packages --profile workstation --dry-run
    assert_eq "$LAST_RC" 0 "profile load exit code"
    assert_contains "$LAST_OUT" "Backup retention: 5 snapshot(s)"

    run_installer profile delete workstation
    assert_eq "$LAST_RC" 0 "profile delete exit code"
    assert_contains "$LAST_OUT" "Deleted install profile: workstation"
    run_installer profile list
    assert_contains "$LAST_OUT" "No install profiles saved"
}

test_doctor_reports_packages() {
    export TEST_FONTS=1
    preinstall_all
    cat >"$T_STUB/yay" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
    chmod +x "$T_STUB/yay"
    run_installer doctor
    assert_eq "$LAST_RC" 0 "doctor exit code"
    assert_contains "$LAST_OUT" "AUR helper: yay"
    assert_contains "$LAST_OUT" "AUR helper: paru not installed"
    assert_contains "$LAST_OUT" "Required packages satisfied: 113 of 113"
    assert_contains "$LAST_OUT" "All required packages are installed."
}

test_update_reapplies_profile() {
    export TEST_FONTS=1
    preinstall_all
    run_installer --skip-packages --backup-retention 5 --save-profile default
    assert_eq "$LAST_RC" 0 "default profile setup exit code"
    : >"$T_PACMAN/git.log"

    run_installer update
    assert_eq "$LAST_RC" 0 "update exit code"
    assert_contains "$LAST_OUT" "Repository updated."
    assert_contains "$LAST_OUT" "Dotfiles installed."
    assert_contains "$LAST_OUT" "Backup retention: 5 snapshot(s)"
    assert_contains "$(cat "$T_PACMAN/git.log")" "pull --ff-only"

    TEST_GIT_PULL_FAIL=1 run_installer update
    [[ $LAST_RC -ne 0 ]] || fail "update should fail when pull fails"
    assert_contains "$LAST_OUT" "git pull --ff-only failed. Nothing was reapplied."
}

test_non_tty_setup_dry_run() {
    run_installer --dry-run </dev/null
    assert_eq "$LAST_RC" 0 "non-TTY setup exit code"
    assert_contains "$LAST_OUT" "Official packages: 104 required"
    assert_contains "$LAST_OUT" "Next steps:"
    assert_absent "$T_HOME/.config"
}

test_legacy_shell_blocks_and_uninstall_ownership() {
    export TEST_FONTS=1
    preinstall_all
    local state_dir="$T_HOME/.local/state/nocturne"
    local bashrc="$T_HOME/.bashrc"
    local zshrc="$T_HOME/.zshrc"
    local fish_path="$T_HOME/.config/fish/conf.d/nocturne-path.fish"
    mkdir -p "${fish_path%/*}" "$state_dir/shell-backups"
    printf "alias ll='ls -l'\n" >"$bashrc"
    printf '# >>> nocturne source >>>\n. x\n# <<< nocturne source <<<\n' >>"$bashrc"
    # shellcheck disable=SC2016 # Assert the literal block content from v0.1.0.
    printf '# >>> nocturne path >>>\nexport PATH="$HOME/.local/bin:$PATH"\n# <<< nocturne path <<<\n' >>"$bashrc"
    printf 'keep zsh\n# >>> nocturne source >>>\nsource x\n# <<< nocturne source <<<\n' >"$zshrc"
    # shellcheck disable=SC2016 # Assert the literal block content from v0.1.0.
    printf '# >>> nocturne path >>>\nfish_add_path --global $HOME/.local/bin\n# <<< nocturne path <<<\n' >"$fish_path"
    printf 'backup\n' >"$state_dir/shell-backups/.bashrc.bak"
    printf '.bashrc\t0\t%s\n.zshrc\t0\t%s\n.config/fish/conf.d/nocturne-path.fish\t1\t%s\n' \
        "$state_dir/shell-backups/.bashrc.bak" "$state_dir/shell-backups/zshrc.bak" \
        "$state_dir/shell-backups/nocturne-path.fish.bak" >"$state_dir/path-blocks.tsv"
    printf '.bashrc\t0\t-\n.zshrc\t0\t-\n' >"$state_dir/source-blocks.tsv"

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "setup exit code"
    assert_eq "$(cat "$bashrc")" "alias ll='ls -l'" "bashrc user content preserved"
    assert_eq "$(cat "$zshrc")" "keep zsh" "zshrc user content preserved"
    [[ $(cat "$bashrc") != *"# >>> nocturne"* ]] || fail "setup should remove legacy bash blocks"
    [[ $(cat "$zshrc") != *"# >>> nocturne"* ]] || fail "setup should remove legacy zsh blocks"
    assert_absent "$fish_path"
    assert_absent "$state_dir/path-blocks.tsv"
    assert_absent "$state_dir/source-blocks.tsv"
    assert_absent "$state_dir/shell-backups"
    assert_absent "$T_HOME/.local/state/nocturne/backups"
    assert_copy_of "$T_HOME/.local/bin/nocturne" "$REPO_ROOT/cli/bin/nocturne"
    assert_copy_of "$T_HOME/.local/share/fish/completions/nocturne.fish" \
        "$REPO_ROOT/cli/completions/nocturne.fish"
    assert_absent "$T_HOME/.local/share/bash-completion/completions/nocturne"
    assert_absent "$T_HOME/.local/share/zsh/site-functions/_nocturne"

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "idempotent setup exit code"
    assert_eq "$(cat "$bashrc")" "alias ll='ls -l'" "bashrc unchanged on rerun"
    assert_absent "$fish_path"

    rm -- "$T_HOME/.local/bin/nocturne"
    printf 'user wrapper\n' >"$T_HOME/.local/bin/nocturne"
    run_installer uninstall
    assert_eq "$LAST_RC" 0 "uninstall exit code"
    assert_eq "$(cat "$bashrc")" "alias ll='ls -l'" "uninstall leaves bashrc untouched"
    assert_eq "$(cat "$zshrc")" "keep zsh" "uninstall leaves zshrc untouched"
    assert_absent "$state_dir/path-blocks.tsv"
    assert_absent "$state_dir/source-blocks.tsv"
    assert_absent "$T_HOME/.local/share/bash-completion/completions/nocturne"
    assert_absent "$T_HOME/.local/share/zsh/site-functions/_nocturne"
    assert_absent "$T_HOME/.local/share/fish/completions/nocturne.fish"
    assert_file "$T_HOME/.local/bin/nocturne"
    assert_contains "$(cat "$T_HOME/.local/bin/nocturne")" "user wrapper"
    assert_eq "$(cat "$T_PACMAN/login-shell")" "/usr/bin/bash" "uninstall restores login shell"
}

test_default_shell_setup_and_restore() {
    export TEST_FONTS=1
    preinstall_all
    local state_file="$T_HOME/.local/state/nocturne/default-shell.tsv"
    local user
    user=$(id -un)

    run_installer --skip-packages --dry-run
    assert_eq "$LAST_RC" 0 "dry-run default shell exit code"
    assert_contains "$LAST_OUT" "[dry-run] chsh -s $T_STUB/fish $user"
    assert_absent "$T_PACMAN/chsh.log"
    assert_eq "$(cat "$T_PACMAN/login-shell")" "/usr/bin/bash" "dry-run leaves login shell unchanged"
    assert_absent "$state_file"

    TEST_CHSH_FAIL=1 run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "chsh failure should not fail setup"
    assert_contains "$LAST_OUT" "Could not change login shell to $T_STUB/fish."
    assert_eq "$(cat "$T_PACMAN/login-shell")" "/usr/bin/bash" "failed chsh leaves login shell unchanged"
    assert_absent "$state_file"

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "setup applies fish login shell"
    assert_eq "$(cat "$T_PACMAN/login-shell")" "$T_STUB/fish" "login shell set to fish"
    assert_eq "$(cat "$state_file")" "$(printf '/usr/bin/bash\t%s' "$T_STUB/fish")" "saved shell state"
    assert_contains "$LAST_OUT" "Login shell set to $T_STUB/fish (was /usr/bin/bash)."
    assert_contains "$LAST_OUT" "Login shell: $T_STUB/fish (fish: $T_STUB/fish)"

    : >"$T_PACMAN/chsh.log"
    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "idempotent setup exit code"
    assert_contains "$LAST_OUT" "Login shell is already $T_STUB/fish."
    assert_eq "$(wc -l <"$T_PACMAN/chsh.log")" 0 "rerun should not invoke chsh"
    assert_eq "$(cat "$state_file")" "$(printf '/usr/bin/bash\t%s' "$T_STUB/fish")" "state preserved on rerun"

    printf '/usr/bin/zsh\n' >"$T_PACMAN/login-shell"
    run_installer uninstall
    assert_eq "$LAST_RC" 0 "uninstall with user-changed shell"
    assert_contains "$LAST_OUT" "Login shell is /usr/bin/zsh, not the Nocturne-managed $T_STUB/fish; leaving it unchanged."
    assert_eq "$(cat "$T_PACMAN/login-shell")" "/usr/bin/zsh" "user-changed shell preserved"
    assert_absent "$state_file"

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "setup after user shell change"
    assert_eq "$(cat "$state_file")" "$(printf '/usr/bin/zsh\t%s' "$T_STUB/fish")" "saved shell state for changed previous shell"
    run_installer uninstall
    assert_eq "$LAST_RC" 0 "uninstall restores previous shell"
    assert_eq "$(cat "$T_PACMAN/login-shell")" "/usr/bin/zsh" "restored previous login shell"
    assert_contains "$LAST_OUT" "Restored login shell to /usr/bin/zsh."
    assert_absent "$state_file"

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "setup before restore failure"
    TEST_CHSH_FAIL=1 run_installer uninstall
    assert_eq "$LAST_RC" 0 "uninstall survives restore failure"
    assert_contains "$LAST_OUT" "Could not restore login shell to /usr/bin/zsh."
    assert_eq "$(cat "$T_PACMAN/login-shell")" "$T_STUB/fish" "failed restore leaves login shell unchanged"
    assert_file "$state_file"
    run_installer uninstall
    assert_eq "$LAST_RC" 0 "uninstall retries restore"
    assert_eq "$(cat "$T_PACMAN/login-shell")" "/usr/bin/zsh" "restored login shell after retry"
    assert_absent "$state_file"
}

test_prune_rotation() {
    local backup_root="$T_HOME/.local/state/nocturne/backups"
    local name
    for name in 20260101-000001 20260102-000001 20260103-000001 20260103-000002-pre-restore; do
        mkdir -p "$backup_root/$name/.config/nocturne/niri"
        printf 'file\t.config/nocturne/niri/config.kdl\t-\n' >"$backup_root/$name/manifest.tsv"
        printf '%s\n' "$name" >"$backup_root/$name/.config/nocturne/niri/config.kdl"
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

    run_installer prune 1234567
    [[ $LAST_RC -ne 0 ]] || fail "prune with overlong retention should fail"
    assert_contains "$LAST_OUT" "Backup retention must be a positive integer: 1234567"
}

test_restore_retention_and_ownership() {
    export TEST_FONTS=1
    mkdir -p "$T_HOME/.config/nocturne/niri" "$T_HOME/.config/nocturne/kitty"
    printf 'old niri\n' >"$T_HOME/.config/nocturne/niri/config.kdl"
    run_installer --skip-packages --backup-retention 1
    assert_eq "$LAST_RC" 0 "setup exit code"
    local backup_root="$T_HOME/.local/state/nocturne/backups"
    local snap
    snap=$(find "$backup_root" -mindepth 1 -maxdepth 1 -type d | head -n 1)
    [[ -n $snap ]] || fail "expected setup backup snapshot"

    rm -- "$T_HOME/.config/nocturne/niri/config.kdl"
    printf 'current niri\n' >"$T_HOME/.config/nocturne/niri/config.kdl"
    rm -- "$T_HOME/.config/nocturne/kitty/kitty.conf"
    ln -s /tmp/foreign-kitty "$T_HOME/.config/nocturne/kitty/kitty.conf"

    NOCTURNE_BACKUP_RETENTION=1 run_installer restore
    assert_eq "$LAST_RC" 0 "restore exit code"
    assert_contains "$(cat "$T_HOME/.config/nocturne/niri/config.kdl")" "old niri"
    [[ ! -L $T_HOME/.config/nocturne/niri/config.kdl ]] || fail "restored niri config must not be a symlink"
    local pre_snap
    pre_snap=$(find "$backup_root" -mindepth 1 -maxdepth 1 -type d -name '*-pre-restore' | head -n 1)
    [[ -n $pre_snap ]] || fail "expected a pre-restore snapshot"
    assert_contains "$(cat "$pre_snap/.config/nocturne/niri/config.kdl")" "current niri"
    [[ -L $T_HOME/.config/nocturne/kitty/kitty.conf ]] || fail "foreign symlink should remain"
    assert_eq "$(readlink "$T_HOME/.config/nocturne/kitty/kitty.conf")" "/tmp/foreign-kitty" "foreign symlink target"
    local count
    count=$(find "$backup_root" -mindepth 1 -maxdepth 1 -type d | wc -l)
    assert_eq "$count" 2 "restore keeps source and pre-restore snapshots"
    assert_file "$snap/manifest.tsv"
}

test_integration_wrappers_and_conflicts() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.config/niri" "$T_HOME/.config/noctalia" \
        "$T_HOME/.config/kitty" "$T_HOME/.local/bin" \
        "$T_HOME/.config/systemd/user/niri.service.d"
    printf 'native niri\n' >"$T_HOME/.config/niri/config.kdl"
    printf 'native noctalia\n' >"$T_HOME/.config/noctalia/config.toml"
    printf 'native kitty config\n' >"$T_HOME/.config/kitty/kitty.conf"
    printf 'native kitty wrapper\n' >"$T_HOME/.local/bin/kitty"
    printf 'native niri drop-in\n' >"$T_HOME/.config/systemd/user/niri.service.d/nocturne.conf"
    printf "alias keep='true'\n" >"$T_HOME/.bashrc"

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "integration setup exit code"
    assert_contains "$(cat "$T_HOME/.config/niri/config.kdl")" "native niri"
    assert_contains "$(cat "$T_HOME/.config/noctalia/config.toml")" "native noctalia"
    assert_contains "$(cat "$T_HOME/.config/kitty/kitty.conf")" "native kitty config"
    assert_eq "$(cat "$T_HOME/.bashrc")" "alias keep='true'" "user bashrc preserved"
    assert_copy_of "$T_HOME/.config/nocturne/niri/config.kdl" "$REPO_ROOT/stow/niri/.config/nocturne/niri/config.kdl"
    assert_copy_of "$T_HOME/.config/nocturne/kitty/kitty.conf" "$REPO_ROOT/stow/kitty/.config/nocturne/kitty/kitty.conf"
    assert_copy_of "$T_HOME/.local/bin/kitty" "$REPO_ROOT/data/integration/wrapper.sh"
    assert_copy_of "$T_HOME/.local/bin/noctalia" "$REPO_ROOT/data/integration/wrapper.sh"
    assert_copy_of "$T_HOME/.local/bin/starship" "$REPO_ROOT/data/integration/wrapper.sh"
    assert_copy_of "$T_HOME/.local/bin/btop" "$REPO_ROOT/data/integration/wrapper.sh"
    assert_copy_of "$T_HOME/.local/bin/htop" "$REPO_ROOT/data/integration/wrapper.sh"
    assert_copy_of "$T_HOME/.config/systemd/user/niri.service.d/nocturne.conf" "$REPO_ROOT/data/integration/niri.service.conf"

    local snap
    snap=$(find "$T_HOME/.local/state/nocturne/backups" -mindepth 1 -maxdepth 1 -type d | head -n 1)
    assert_file "$snap/manifest.tsv"
    assert_contains "$(cat "$snap/manifest.tsv")" ".local/bin/kitty"
    assert_contains "$(cat "$snap/manifest.tsv")" ".config/systemd/user/niri.service.d/nocturne.conf"
    assert_contains "$(cat "$snap/.local/bin/kitty")" "native kitty wrapper"
    assert_contains "$(cat "$snap/.config/systemd/user/niri.service.d/nocturne.conf")" "native niri drop-in"
    assert_absent "$T_HOME/.local/state/nocturne/shell-backups"

    local cmd
    for cmd in kitty noctalia starship fastfetch btop htop; do
        cat >"$T_STUB/$cmd" <<'EOF'
#!/usr/bin/env bash
{
    printf 'args=%s\n' "$*"
    printf 'KITTY_CONFIG_DIRECTORY=%s\n' "${KITTY_CONFIG_DIRECTORY-}"
    printf 'NOCTALIA_CONFIG_HOME=%s\n' "${NOCTALIA_CONFIG_HOME-}"
    printf 'STARSHIP_CONFIG=%s\n' "${STARSHIP_CONFIG-}"
    printf 'HTOPRC=%s\n' "${HTOPRC-}"
} >>"$TEST_WRAPPER_LOG"
EOF
        chmod +x "$T_STUB/$cmd"
    done
    local root="$T_HOME/.config/nocturne"
    local wlog="$T_PACMAN/wrapper.log"
    wrapper_run() {
        local cmd=$1
        shift
        : >"$wlog"
        env -i HOME="$T_HOME" PATH="$T_HOME/.local/bin:$T_STUB:$SANDBOX_BIN" \
            TEST_WRAPPER_LOG="$wlog" "$T_HOME/.local/bin/$cmd" "$@"
        cat "$wlog"
    }
    local out
    out=$(wrapper_run kitty --version)
    assert_contains "$out" "args=--version"
    assert_contains "$out" "KITTY_CONFIG_DIRECTORY=$root/kitty"
    out=$(wrapper_run noctalia msg)
    assert_contains "$out" "NOCTALIA_CONFIG_HOME=$root"
    out=$(wrapper_run starship --version)
    assert_contains "$out" "STARSHIP_CONFIG=$root/starship/starship.toml"
    out=$(wrapper_run fastfetch --logo-only)
    assert_contains "$out" "args=--config $root/fastfetch/config.jsonc --logo-only"
    out=$(wrapper_run btop --version)
    assert_contains "$out" "args=--config $root/btop/btop.conf --themes-dir $T_HOME/.local/state/nocturne/theme --version"
    out=$(wrapper_run htop --version)
    assert_contains "$out" "args=--version"
    assert_contains "$out" "HTOPRC=$T_HOME/.local/state/nocturne/theme/htoprc"

    run_installer uninstall
    assert_eq "$LAST_RC" 0 "integration uninstall exit code"
    assert_contains "$(cat "$T_HOME/.config/niri/config.kdl")" "native niri"
    assert_contains "$(cat "$T_HOME/.config/noctalia/config.toml")" "native noctalia"
    assert_contains "$(cat "$T_HOME/.config/kitty/kitty.conf")" "native kitty config"
    assert_eq "$(cat "$T_HOME/.bashrc")" "alias keep='true'" "uninstall preserves user bashrc"
    assert_absent "$T_HOME/.config/nocturne/niri/config.kdl"
    assert_absent "$T_HOME/.config/nocturne/kitty/kitty.conf"
    assert_absent "$T_HOME/.local/bin/kitty"
    assert_absent "$T_HOME/.local/bin/noctalia"
    assert_absent "$T_HOME/.local/bin/starship"
    assert_absent "$T_HOME/.config/systemd/user/niri.service.d/nocturne.conf"

    run_installer restore
    assert_eq "$LAST_RC" 0 "integration restore exit code"
    assert_file "$T_HOME/.local/bin/kitty"
    [[ ! -L $T_HOME/.local/bin/kitty ]] || fail "restored wrapper conflict should be a regular file"
    assert_contains "$(cat "$T_HOME/.local/bin/kitty")" "native kitty wrapper"
    assert_contains "$(cat "$T_HOME/.config/systemd/user/niri.service.d/nocturne.conf")" "native niri drop-in"
    assert_contains "$(cat "$T_HOME/.config/niri/config.kdl")" "native niri"
}

test_restore_rejects_unsafe_snapshots() {
    local backup_root="$T_HOME/.local/state/nocturne/backups"
    local marker="$T_HOME/.config/nocturne/niri/config.kdl"
    mkdir -p "$backup_root" "${marker%/*}"
    printf 'current config\n' >"$marker"

    run_installer restore ../outside
    [[ $LAST_RC -ne 0 ]] || fail "restore should reject traversal snapshot names"
    assert_contains "$LAST_OUT" "Backup snapshot must be a snapshot directory inside"

    mkdir -p "$backup_root/target" "$T_HOME/elsewhere"
    printf 'file\t.config/nocturne/niri/config.kdl\t-\n' >"$backup_root/target/manifest.tsv"
    ln -s "$backup_root/target" "$backup_root/linkedsnap"
    run_installer restore linkedsnap
    [[ $LAST_RC -ne 0 ]] || fail "restore should reject snapshot directory symlinks"
    assert_contains "$LAST_OUT" "Backup snapshot must be a snapshot directory inside"

    printf 'file\t.config/nocturne/niri/config.kdl\t-\n' >"$T_HOME/elsewhere/manifest.tsv"
    mkdir -p "$backup_root/linkedmanifest"
    ln -s "$T_HOME/elsewhere/manifest.tsv" "$backup_root/linkedmanifest/manifest.tsv"
    run_installer restore linkedmanifest
    [[ $LAST_RC -ne 0 ]] || fail "restore should reject manifest symlinks"
    assert_contains "$LAST_OUT" "Backup snapshot must be a snapshot directory inside"

    mkdir -p "$backup_root/bad-tabs"
    printf 'file\t.config/x\t-\textra\n' >"$backup_root/bad-tabs/manifest.tsv"
    run_installer restore bad-tabs
    [[ $LAST_RC -ne 0 ]] || fail "restore should reject manifest rows with extra fields"
    assert_contains "$LAST_OUT" "Malformed entry in manifest"

    mkdir -p "$backup_root/bad-path"
    printf 'file\t../escape\t-\n' >"$backup_root/bad-path/manifest.tsv"
    run_installer restore bad-path
    [[ $LAST_RC -ne 0 ]] || fail "restore should reject manifest path traversal"
    assert_contains "$LAST_OUT" "Invalid path in manifest: ../escape"

    mkdir -p "$backup_root/bad-extra"
    printf 'file\t.config/x\tnot-dash\n' >"$backup_root/bad-extra/manifest.tsv"
    run_installer restore bad-extra
    [[ $LAST_RC -ne 0 ]] || fail "restore should reject invalid extra fields"
    assert_contains "$LAST_OUT" "Invalid extra field for file manifest entry"

    mkdir -p "$backup_root/bad-type"
    printf 'fifo\t.config/x\t-\n' >"$backup_root/bad-type/manifest.tsv"
    run_installer restore bad-type
    [[ $LAST_RC -ne 0 ]] || fail "restore should reject unknown manifest types"
    assert_contains "$LAST_OUT" "Invalid entry type in manifest: fifo"

    mkdir -p "$backup_root/bad-target"
    printf 'symlink\t.config/nocturne/link\tbad\001target\n' >"$backup_root/bad-target/manifest.tsv"
    run_installer restore bad-target
    [[ $LAST_RC -ne 0 ]] || fail "restore should reject control characters in symlink targets"
    assert_contains "$LAST_OUT" "Invalid symlink target in manifest entry: .config/nocturne/link"

    mkdir -p "$backup_root/bad-kind/.config/nocturne/niri"
    ln -s /etc/passwd "$backup_root/bad-kind/.config/nocturne/niri/config.kdl"
    printf 'file\t.config/nocturne/niri/config.kdl\t-\n' >"$backup_root/bad-kind/manifest.tsv"
    run_installer restore bad-kind
    [[ $LAST_RC -ne 0 ]] || fail "restore should reject manifest type mismatches"
    assert_contains "$LAST_OUT" "Snapshot entry does not match its manifest type"

    mkdir -p "$backup_root/bad-parent" "$T_HOME/outside-parent/nocturne/niri"
    printf 'outside\n' >"$T_HOME/outside-parent/nocturne/niri/config.kdl"
    ln -s "$T_HOME/outside-parent" "$backup_root/bad-parent/.config"
    printf 'file\t.config/nocturne/niri/config.kdl\t-\n' >"$backup_root/bad-parent/manifest.tsv"
    run_installer restore bad-parent
    [[ $LAST_RC -ne 0 ]] || fail "restore should reject symlinked snapshot parent components"
    assert_contains "$LAST_OUT" "Snapshot entry does not match its manifest type"

    mkdir -p "$backup_root/duplicate/.config/nocturne"
    printf 'snapshot\n' >"$backup_root/duplicate/.config/nocturne/file"
    printf 'file\t.config/nocturne/file\t-\nfile\t.config/nocturne/file\t-\n' >"$backup_root/duplicate/manifest.tsv"
    run_installer restore duplicate
    [[ $LAST_RC -ne 0 ]] || fail "restore should reject duplicate manifest paths"
    assert_contains "$LAST_OUT" "Duplicate path in manifest: .config/nocturne/file"

    mkdir -p "$backup_root/empty"
    : >"$backup_root/empty/manifest.tsv"
    run_installer restore empty
    [[ $LAST_RC -ne 0 ]] || fail "restore should reject empty manifests"
    assert_contains "$LAST_OUT" "Snapshot manifest is empty"

    assert_eq "$(cat "$marker")" "current config" "current config after rejected restores"
    local pre_restore
    pre_restore=$(find "$backup_root" -mindepth 1 -maxdepth 1 -type d -name '*-pre-restore*' | wc -l)
    assert_eq "$pre_restore" 0 "no pre-restore snapshots after rejected restores"
}

test_restore_failure_rolls_back() {
    local backup_root="$T_HOME/.local/state/nocturne/backups"
    local snap="$backup_root/20260101-000001"
    local niri="$T_HOME/.config/nocturne/niri/config.kdl"
    local kitty="$T_HOME/.config/nocturne/kitty/kitty.conf"
    mkdir -p "${niri%/*}" "${kitty%/*}" "$snap/.config/nocturne/niri" \
        "$snap/.config/nocturne/kitty"
    printf 'current niri\n' >"$niri"
    printf 'current kitty\n' >"$kitty"
    printf 'snapshot niri\n' >"$snap/.config/nocturne/niri/config.kdl"
    printf 'snapshot kitty\n' >"$snap/.config/nocturne/kitty/kitty.conf"
    printf 'file\t.config/nocturne/niri/config.kdl\t-\nfile\t.config/nocturne/kitty/kitty.conf\t-\n' \
        >"$snap/manifest.tsv"

    cat >"$T_STUB/cp" <<'EOF'
#!/usr/bin/env bash
for arg in "$@"; do
    case "$arg" in
        */kitty.conf)
            printf 'simulated copy failure\n' >&2
            exit 1
            ;;
    esac
done
exec /usr/bin/cp "$@"
EOF
    chmod +x "$T_STUB/cp"

    run_installer restore 20260101-000001
    [[ $LAST_RC -ne 0 ]] || fail "restore should fail when a copy fails"
    assert_contains "$LAST_OUT" "Restore failed after 1 of 2 entries. Rolling back."
    assert_contains "$(cat "$niri")" "current niri"
    assert_contains "$(cat "$kitty")" "current kitty"
    assert_contains "$(cat "$snap/.config/nocturne/niri/config.kdl")" "snapshot niri"
    local pre_restore
    pre_restore=$(find "$backup_root" -mindepth 1 -maxdepth 1 -type d -name '*-pre-restore*' | wc -l)
    assert_eq "$pre_restore" 0 "pre-restore snapshot after successful rollback"
}

test_backup_failure_handling() {
    local home="$T_HOME/backup-home"
    local state="$T_HOME/backup-state"
    mkdir -p "$home/.config"
    printf 'precious\n' >"$home/.config/one"
    local out

    if out=$(
        exec 2>&1
        export HOME="$home" XDG_STATE_HOME="$state" PATH="$SANDBOX_BIN" NOCTURNE_ROOT="$REPO_ROOT"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/backup.sh"
        DRY_RUN=0
        pending_reset
        pending_add ".config/one" file
        pending_add ".config/missing" file
        backup_pending_conflicts
    ); then
        fail "backup should fail when a pending entry is missing"
    fi
    assert_contains "$out" "Could not move every conflicting entry; changes were reversed."
    assert_contains "$(cat "$home/.config/one")" "precious"
    local leftovers
    leftovers=$(find "$state/nocturne/backups" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l)
    assert_eq "$leftovers" 0 "snapshot after reversed backup failure"

    mkdir -p "$T_HOME/mv-stub"
    cat >"$T_HOME/mv-stub/mv" <<'EOF'
#!/usr/bin/env bash
args=()
for arg in "$@"; do
    [[ $arg == -* ]] || args+=("$arg")
done
if ((${#args[@]} >= 2)) && [[ ${args[0]} == "$TEST_FAIL_MV_SRC"* && ${args[1]} == "$TEST_FAIL_MV_DEST"* ]]; then
    exit 1
fi
exec /usr/bin/mv "$@"
EOF
    chmod +x "$T_HOME/mv-stub/mv"

    if out=$(
        exec 2>&1
        export HOME="$home" XDG_STATE_HOME="$state" NOCTURNE_ROOT="$REPO_ROOT"
        export PATH="$T_HOME/mv-stub:$SANDBOX_BIN"
        export TEST_FAIL_MV_SRC="$state/nocturne/backups/"
        export TEST_FAIL_MV_DEST="$home/.config/"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/backup.sh"
        DRY_RUN=0
        pending_reset
        pending_add ".config/one" file
        pending_add ".config/missing" file
        backup_pending_conflicts
    ); then
        fail "backup should fail when reversal fails"
    fi
    assert_contains "$out" "Snapshot kept at"
    local snap
    snap=$(find "$state/nocturne/backups" -mindepth 1 -maxdepth 1 -type d | head -n 1)
    [[ -n $snap ]] || fail "expected retained snapshot after failed reversal"
    assert_file "$snap/manifest.tsv"
    assert_file "$snap/.config/one"
    assert_contains "$(cat "$snap/.config/one")" "precious"
    assert_absent "$home/.config/one"

    local latest_root="$T_HOME/latest-state/nocturne/backups"
    local name
    for name in 20260101-000001 20260102-000001-pre-restore 20260103-000001-pre-restore-1; do
        mkdir -p "$latest_root/$name"
        : >"$latest_root/$name/manifest.tsv"
    done
    out=$(
        export HOME="$home" XDG_STATE_HOME="$T_HOME/latest-state" PATH="$SANDBOX_BIN"
        export NOCTURNE_ROOT="$REPO_ROOT"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/backup.sh"
        backup_latest_normal
    )
    assert_eq "$out" "$latest_root/20260101-000001" "latest normal snapshot"
}

test_shell_block_hardening() {
    local work="$T_HOME/blocks"
    mkdir -p "$work"
    local file out

    file="$work/incomplete-apply"
    printf 'keep\n# >>> nocturne path >>>\nstale\n' >"$file"
    if out=$(
        exec 2>&1
        export HOME="$work" PATH="$SANDBOX_BIN"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/rc-block.sh"
        rc_block_stage_apply "$file" $'# >>> nocturne path >>>\nblock\n# <<< nocturne path <<<' \
            '# >>> nocturne path >>>' '# <<< nocturne path <<<'
    ); then
        fail "incomplete start marker should fail block apply"
    fi
    assert_contains "$out" "Incomplete Nocturne block markers in $file."
    assert_eq "$(cat "$file")" $'keep\n# >>> nocturne path >>>\nstale' "file after incomplete apply"

    file="$work/incomplete-remove"
    printf 'keep\n# >>> nocturne path >>>\nstale\n' >"$file"
    if out=$(
        exec 2>&1
        export HOME="$work" PATH="$SANDBOX_BIN"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/rc-block.sh"
        rc_block_stage_remove "$file" '# >>> nocturne path >>>' '# <<< nocturne path <<<'
    ); then
        fail "incomplete start marker should fail block removal"
    fi
    assert_contains "$out" "Incomplete Nocturne block markers in $file."
    assert_eq "$(cat "$file")" $'keep\n# >>> nocturne path >>>\nstale' "file after incomplete remove"

    file="$work/unexpected-end"
    printf 'keep\n# <<< nocturne path <<<\n' >"$file"
    if out=$(
        exec 2>&1
        export HOME="$work" PATH="$SANDBOX_BIN"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/rc-block.sh"
        rc_block_stage_apply "$file" $'# >>> nocturne path >>>\nblock\n# <<< nocturne path <<<' \
            '# >>> nocturne path >>>' '# <<< nocturne path <<<'
    ); then
        fail "unexpected end marker should fail block apply"
    fi
    assert_contains "$out" "Unexpected Nocturne block end marker in $file."
    assert_eq "$(cat "$file")" $'keep\n# <<< nocturne path <<<' "file after unexpected end"
    local tmp_count
    tmp_count=$(find "$work" -maxdepth 1 -name '.*.nocturne.*' | wc -l)
    assert_eq "$tmp_count" 0 "rc block temporary files"

    local shome="$T_HOME/state-home"
    local sstate="$shome/.local/state/nocturne"
    mkdir -p "$sstate"
    local bashrc="$shome/.bashrc"
    printf 'keep\n# >>> nocturne source >>>\n. x\n# <<< nocturne source <<<\n' >"$bashrc"
    printf '.bashrc\t0\t-\n../escape\t0\t-\n' >"$sstate/source-blocks.tsv"
    if out=$(
        exec 2>&1
        export HOME="$shome" XDG_STATE_HOME="$shome/.local/state" PATH="$SANDBOX_BIN"
        export NOCTURNE_ROOT="$REPO_ROOT"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/rc-block.sh"
        source "$REPO_ROOT/lib/shell-block-cleanup.sh"
        DRY_RUN=0
        legacy_shell_blocks_remove_all
    ); then
        fail "legacy shell block removal should reject traversal state entries"
    fi
    assert_contains "$out" "Invalid path in source block state: ../escape"
    assert_contains "$(cat "$bashrc")" "# >>> nocturne source >>>"

    printf 'keep\n# >>> nocturne path >>>\nexport PATH=x\n# <<< nocturne path <<<\n' >"$bashrc"
    printf '.bashrc\t0\t-\n.local/bin/nocturne\t0\t-\n' >"$sstate/path-blocks.tsv"
    if out=$(
        exec 2>&1
        export HOME="$shome" XDG_STATE_HOME="$shome/.local/state" PATH="$SANDBOX_BIN"
        export NOCTURNE_ROOT="$REPO_ROOT"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/rc-block.sh"
        source "$REPO_ROOT/lib/shell-block-cleanup.sh"
        DRY_RUN=0
        legacy_shell_blocks_remove_all
    ); then
        fail "legacy PATH block removal should reject unexpected state targets"
    fi
    assert_contains "$out" "Unexpected target in PATH block state: .local/bin/nocturne"
    assert_contains "$(cat "$bashrc")" "# >>> nocturne path >>>"
}

test_integration_and_input_validation() {
    local root out
    root="$T_HOME/integration-invalid"
    mkdir -p "$root/stow/niri/.config/nocturne/niri" "$root/data/integration"
    printf 'config\n' >"$root/stow/niri/.config/nocturne/niri/config.kdl"
    printf 'wrapper\n' >"$root/data/integration/wrapper.sh"
    printf 'outside\n' >"$T_HOME/outside-asset"
    ln -s "$T_HOME/outside-asset" "$root/data/integration/escape.conf"
    local links="$root/data/integration/links.tsv"

    printf 'niri\t.config/systemd/user/x.conf\n' >"$links"
    if out=$(
        exec 2>&1
        export HOME="$T_HOME/val-home" PATH="$SANDBOX_BIN" NOCTURNE_ROOT="$root"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/managed.sh"
        DOTFILES_PACKAGES=(niri)
        load_managed_paths
    ); then
        fail "integration map should reject malformed rows"
    fi
    assert_contains "$out" "Malformed integration map row"

    printf 'niri\t../escape\tdata/integration/wrapper.sh\n' >"$links"
    if out=$(
        exec 2>&1
        export HOME="$T_HOME/val-home" PATH="$SANDBOX_BIN" NOCTURNE_ROOT="$root"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/managed.sh"
        DOTFILES_PACKAGES=(niri)
        load_managed_paths
    ); then
        fail "integration map should reject traversal targets"
    fi
    assert_contains "$out" "Invalid integration path: ../escape"

    printf 'niri\t.config/x\t../../outside\n' >"$links"
    if out=$(
        exec 2>&1
        export HOME="$T_HOME/val-home" PATH="$SANDBOX_BIN" NOCTURNE_ROOT="$root"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/managed.sh"
        DOTFILES_PACKAGES=(niri)
        load_managed_paths
    ); then
        fail "integration map should reject traversal assets"
    fi
    assert_contains "$out" "Invalid integration asset path: ../../outside"

    printf 'niri\t.config/x\tdata/integration/escape.conf\n' >"$links"
    if out=$(
        exec 2>&1
        export HOME="$T_HOME/val-home" PATH="$SANDBOX_BIN" NOCTURNE_ROOT="$root"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/managed.sh"
        DOTFILES_PACKAGES=(niri)
        load_managed_paths
    ); then
        fail "integration map should reject assets escaping the repository"
    fi
    assert_contains "$out" "Integration asset escapes repository: data/integration/escape.conf"

    printf 'niri\t.config/x\tdata/integration/wrapper.sh\nniri\t.config/x\tdata/integration/wrapper.sh\n' >"$links"
    if out=$(
        exec 2>&1
        export HOME="$T_HOME/val-home" PATH="$SANDBOX_BIN" NOCTURNE_ROOT="$root"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/managed.sh"
        DOTFILES_PACKAGES=(niri)
        load_managed_paths
    ); then
        fail "integration map should reject duplicate managed paths"
    fi
    assert_contains "$out" "Duplicate managed path in integration map: .config/x"

    root="$T_HOME/legacy-root"
    local lhome="$T_HOME/legacy-home"
    mkdir -p "$root/data/integration" "$root/stow/niri/.config/niri" "$lhome/.config/niri"
    printf 'fixture\n' >"$root/stow/niri/.config/niri/config.kdl"
    ln -s "$root/stow/niri/.config/niri/config.kdl" "$lhome/.config/niri/config.kdl"
    printf 'niri\t.config/niri/config.kdl\nbad row\n' >"$root/data/integration/legacy.tsv"
    if out=$(
        exec 2>&1
        # shellcheck disable=SC2030 # Subshell-local override for the validation run.
        export HOME="$lhome" PATH="$SANDBOX_BIN" NOCTURNE_ROOT="$root"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/legacy.sh"
        DRY_RUN=0
        legacy_migrate
    ); then
        fail "legacy map should reject malformed rows"
    fi
    assert_contains "$out" "Malformed legacy map row"
    [[ -L $lhome/.config/niri/config.kdl ]] || fail "legacy link should remain when the map is malformed"

    printf 'niri\t.config/niri/config.kdl\n' >"$root/data/integration/legacy.tsv"
    if ! out=$(
        exec 2>&1
        # shellcheck disable=SC2030 # Subshell-local override for the validation run.
        export HOME="$lhome" PATH="$SANDBOX_BIN" NOCTURNE_ROOT="$root"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/legacy.sh"
        DRY_RUN=0
        legacy_migrate
    ); then
        fail "valid legacy map should migrate: $out"
    fi
    [[ ! -L $lhome/.config/niri/config.kdl ]] || fail "valid legacy link should be removed"

    if out=$(
        exec 2>&1
        export HOME="$T_HOME/val-home" PATH="$SANDBOX_BIN"
        # shellcheck disable=SC2030 # Subshell-local override for the validation run.
        DRY_RUN=2
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/cli-args.sh"
    ); then
        fail "cli-args should reject invalid DRY_RUN"
    fi
    assert_contains "$out" "DRY_RUN must be 0 or 1: 2"

    if out=$(
        exec 2>&1
        export HOME="$T_HOME/val-home" PATH="$SANDBOX_BIN"
        SKIP_PACKAGES=yes
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/cli-args.sh"
    ); then
        fail "cli-args should reject invalid SKIP_PACKAGES"
    fi
    assert_contains "$out" "SKIP_PACKAGES must be 0 or 1: yes"

    if out=$(
        exec 2>&1
        export HOME="$T_HOME/val-home" PATH="$SANDBOX_BIN"
        XDG_STATE_HOME="relative/state"
        source "$REPO_ROOT/lib/common.sh"
    ); then
        fail "common should reject relative XDG_STATE_HOME"
    fi
    assert_contains "$out" "XDG_STATE_HOME must be an absolute path: relative/state"

    if out=$(
        exec 2>&1
        export HOME="$T_HOME/val-home" PATH="$SANDBOX_BIN"
        XDG_STATE_HOME="/tmp/../state"
        source "$REPO_ROOT/lib/common.sh"
    ); then
        fail "common should reject dot segments in XDG_STATE_HOME"
    fi
    assert_contains "$out" "XDG_STATE_HOME must not contain dot path segments: /tmp/../state"
}

test_profiles_and_theme_hardening() {
    export TEST_FONTS=1
    local prof_home="$T_HOME/profile-home"
    local prof_file="$prof_home/.config/nocturne/install.conf"
    mkdir -p "${prof_file%/*}"
    local rc out

    profile_probe_rc() {
        local name=$1
        (
            export HOME="$prof_home" PATH="$SANDBOX_BIN"
            source "$REPO_ROOT/lib/common.sh"
            source "$REPO_ROOT/lib/profiles.sh"
            profile_read "$name"
        ) >/dev/null 2>&1
    }

    printf '[profile crlf]\r\nbackup_retention=5\r\n' >"$prof_file"
    rc=0
    profile_probe_rc crlf || rc=$?
    assert_eq "$rc" 0 "valid CRLF profile"

    printf '[profile p]\nbackup_retention=5\nbackup_retention=6\n' >"$prof_file"
    rc=0
    profile_probe_rc p || rc=$?
    assert_eq "$rc" 2 "duplicate profile key"

    printf '[profile p]\nunknown_key=1\n' >"$prof_file"
    rc=0
    profile_probe_rc p || rc=$?
    assert_eq "$rc" 2 "unsupported profile key"

    printf '[profile p]\nbackup_retention=0\n' >"$prof_file"
    rc=0
    profile_probe_rc p || rc=$?
    assert_eq "$rc" 2 "invalid profile retention"

    printf '[profile p]\nbackup_retention=5\n[profile p]\nbackup_retention=6\n' >"$prof_file"
    rc=0
    profile_probe_rc p || rc=$?
    assert_eq "$rc" 2 "duplicate profile header"

    printf '[profile p]\nnot-a-pair\n' >"$prof_file"
    rc=0
    profile_probe_rc p || rc=$?
    assert_eq "$rc" 2 "malformed profile line"

    printf '[profile crlf]\r\nbackup_retention=5\r\n' >"$prof_file"
    if ! out=$(
        exec 2>&1
        export HOME="$prof_home" NOCTURNE_ROOT="$REPO_ROOT" PATH="$SANDBOX_BIN"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/profiles.sh"
        DRY_RUN=0
        BACKUP_RETENTION=5
        profile_save fresh
    ); then
        fail "profile save should succeed: $out"
    fi
    if grep -q $'\r' "$prof_file"; then
        fail "profile rewrite should strip CR characters"
    fi
    assert_contains "$(cat "$prof_file")" "[profile crlf]"
    assert_contains "$(cat "$prof_file")" "[profile fresh]"
    assert_contains "$(cat "$prof_file")" "backup_retention=5"
    [[ $(cat "$prof_file") != *"packages="* ]] || fail "profile rewrite should drop legacy package fields"

    local cli_profiles="$T_HOME/.config/nocturne/install.conf"
    mkdir -p "${cli_profiles%/*}"
    printf '[profile good]\nbackup_retention=5\n[profile bad name]\n' \
        >"$cli_profiles"
    run_installer profile list
    assert_eq "$LAST_RC" 0 "profile list exit code"
    assert_contains "$LAST_OUT" "good"
    [[ $LAST_OUT != *"bad name"* ]] || fail "profile list should ignore invalid profile names"

    run_installer profile show ../evil
    [[ $LAST_RC -ne 0 ]] || fail "profile show should reject unsafe profile names"
    assert_contains "$LAST_OUT" "Invalid profile name"

    local theme_home="$T_HOME/theme-home"
    mkdir -p "$theme_home"
    if out=$(
        exec 2>&1
        # shellcheck disable=SC2030 # Subshell-local override for the validation run.
        export HOME="$theme_home" NOCTURNE_ROOT="$REPO_ROOT" PATH="$SANDBOX_BIN"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/theme-core.sh"
        source "$REPO_ROOT/lib/theme-state.sh"
        source "$REPO_ROOT/lib/theme-render-terminals.sh"
        source "$REPO_ROOT/lib/theme-render-tui.sh"
        source "$REPO_ROOT/lib/theme-render.sh"
        DRY_RUN=0
        theme_write_state_files nocturne-crimson dark light
    ); then
        fail "theme_write_state_files should reject mismatched resolved modes"
    fi
    assert_contains "$out" "Invalid theme selection"
    assert_absent "$theme_home/.local/state/nocturne/theme"

    local tok="$T_HOME/dup.theme"
    printf 'primary=#112233\nprimary=#445566\n' >"$tok"
    if out=$(
        exec 2>&1
        export HOME="$theme_home" PATH="$SANDBOX_BIN"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/theme-core.sh"
        source "$REPO_ROOT/lib/theme-state.sh"
        theme_load_tokens "$tok"
    ); then
        fail "theme token loader should reject duplicate tokens"
    fi
    assert_contains "$out" "Duplicate theme token primary"

    printf 'primary=#112233\n' >"$T_HOME/token-real"
    ln -s "$T_HOME/token-real" "$T_HOME/token-link"
    if out=$(
        exec 2>&1
        export HOME="$theme_home" PATH="$SANDBOX_BIN"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/theme-core.sh"
        source "$REPO_ROOT/lib/theme-state.sh"
        theme_load_tokens "$T_HOME/token-link"
    ); then
        fail "theme token loader should reject symlinked token files"
    fi
    assert_contains "$out" "Theme tokens not found: $T_HOME/token-link"

    local dup_state="$T_HOME/dup.state"
    printf 'profile=nocturne-crimson\nprofile=nocturne-crimson\nmode=dark\n' >"$dup_state"
    local state_rc=0
    (
        export HOME="$theme_home" PATH="$SANDBOX_BIN"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/theme-core.sh"
        source "$REPO_ROOT/lib/theme-state.sh"
        THEME_STATE_FILE="$dup_state"
        theme_read_state
    ) >/dev/null 2>&1 || state_rc=$?
    assert_eq "$state_rc" 2 "duplicate theme state keys"

    mkdir -p "$T_HOME/.local" "$T_HOME/theme-external"
    ln -s "$T_HOME/theme-external" "$T_HOME/.local/state"
    run_installer theme set nocturne-crimson dark
    [[ $LAST_RC -ne 0 ]] || fail "theme set should reject a symlinked state parent"
    assert_contains "$LAST_OUT" "Theme state path contains a symlink"
    assert_absent "$T_HOME/theme-external/nocturne"
    rm -- "$T_HOME/.local/state"

    mkdir -p "$T_HOME/.local/state/nocturne/theme"
    printf 'secret\n' >"$T_HOME/external-state"
    ln -s "$T_HOME/external-state" "$T_HOME/.local/state/nocturne/theme/state"
    run_installer theme show
    assert_eq "$LAST_RC" 0 "theme show with symlinked state"
    assert_contains "$LAST_OUT" "Theme state is invalid"
    [[ $LAST_OUT != *secret* ]] || fail "theme show should not read symlinked state"

    run_installer theme mode dark
    assert_eq "$LAST_RC" 0 "theme mode replacing symlinked state"
    assert_contains "$LAST_OUT" "Ignoring invalid theme state"
    [[ ! -L $T_HOME/.local/state/nocturne/theme/state ]] || fail "theme state symlink should be replaced"
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/theme/state")" "profile=nocturne-crimson"
    assert_contains "$(cat "$T_HOME/external-state")" "secret"
}

test_aur_hardening() {
    export TEST_FONTS=1
    local out
    if out=$(
        exec 2>&1
        export HOME="$T_HOME/aur-home" PATH="$SANDBOX_BIN"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/aur.sh"
        aur_bootstrap_helper sh
    ); then
        fail "aur_bootstrap_helper should reject unsupported helpers"
    fi
    assert_contains "$out" "Unsupported AUR helper: sh"

    out=$(
        export HOME="$T_HOME/aur-home" PATH="$SANDBOX_BIN"
        source "$REPO_ROOT/lib/common.sh"
        source "$REPO_ROOT/lib/aur.sh"
        aur_resolve_helper
    )
    assert_eq "$out" "paru" "AUR helper fallback when none installed"

    run_installer --aur-helper yay --dry-run
    [[ $LAST_RC -ne 0 ]] || fail "CLI should reject the removed AUR helper flag"
    assert_contains "$LAST_OUT" "unknown option: --aur-helper"
}

test_wrapper_recursion_and_relative_path() {
    local selfbin="$T_HOME/selfbin"
    mkdir -p "$selfbin"
    ln -s "$REPO_ROOT/data/integration/wrapper.sh" "$selfbin/kitty"
    cat >"$T_STUB/kitty" <<'EOF'
#!/usr/bin/env bash
printf 'stub args=%s config=%s\n' "$*" "${KITTY_CONFIG_DIRECTORY-}"
EOF
    chmod +x "$T_STUB/kitty"

    local out
    out=$(env -i HOME="$T_HOME" PATH="$selfbin:$T_STUB:$SANDBOX_BIN" \
        "$selfbin/kitty" --version)
    assert_contains "$out" "stub args=--version config=$T_HOME/.config/nocturne/kitty"

    mkdir -p "$T_HOME/selfbin2" "$T_HOME/work/bin"
    ln -s "$REPO_ROOT/data/integration/wrapper.sh" "$T_HOME/selfbin2/kitty"
    cat >"$T_HOME/work/bin/kitty" <<'EOF'
#!/usr/bin/env bash
printf 'relative args=%s config=%s\n' "$*" "${KITTY_CONFIG_DIRECTORY-}"
EOF
    chmod +x "$T_HOME/work/bin/kitty"
    out=$(
        cd "$T_HOME/work"
        env -i HOME="$T_HOME" PATH="bin:$T_STUB:$SANDBOX_BIN" \
            "$T_HOME/selfbin2/kitty" --version
    )
    assert_contains "$out" "relative args=--version config=$T_HOME/.config/nocturne/kitty"
}

test_harness_setup_and_mandatory_skills() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.config/opencode" "$T_HOME/.config/rtk" \
        "$T_HOME/.agents/skills/old-skill" "$T_HOME/.claude/skills" \
        "$T_HOME/.local/state/skills"
    cat >"$T_HOME/.config/opencode/opencode.json" <<'EOF'
{
  "instructions": ["/keep/policy.md"],
  "rtk_instruction": true,
  "rtk_compress": true,
  "ponytail": "ultra",
  "caveman": "ultra",
  "custom": {"keep": true}
}
EOF
    printf 'old skill\n' >"$T_HOME/.agents/skills/old-skill/SKILL.md"
    ln -s ../../.agents/skills/old-skill "$T_HOME/.claude/skills/old-skill"
    printf '{"version":3,"skills":{"old-skill":{}}}\n' >"$T_HOME/.local/state/skills/.skill-lock.json"
    printf 'schema_version = 1\n' >"$T_HOME/.config/rtk/pipeline.toml"

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "harness setup exit code"
    assert_contains "$LAST_OUT" "OpenCode harness ready."
    assert_contains "$LAST_OUT" "Harness: OpenCode, Caveman, RTK, Ponytail"
    assert_contains "$LAST_OUT" "Harness skills: 27 required"
    assert_contains "$LAST_OUT" "Backed up previous skills to"

    assert_copy_of "$T_HOME/.config/opencode/cli.json" \
        "$REPO_ROOT/stow/opencode/.config/opencode/cli.json"
    assert_copy_of "$T_HOME/.config/ponytail/config.json" \
        "$REPO_ROOT/stow/opencode/.config/ponytail/config.json"
    assert_copy_of "$T_HOME/.local/bin/caveman" \
        "$REPO_ROOT/stow/opencode/.local/bin/caveman"
    [[ -x $T_HOME/.local/bin/caveman ]] || fail "caveman wrapper should be executable"
    [[ $(cat "$T_HOME/.config/opencode/cli.json") != *rtk_instruction* ]] ||
        fail "cli.json should not contain unused rtk_instruction"
    [[ $(cat "$T_HOME/.config/opencode/cli.json") != *ponytail* ]] ||
        fail "cli.json should not contain unused ponytail key"
    assert_eq "$(cat "$T_HOME/.config/ponytail/config.json" | tr -d '\n ')" '{"defaultMode":"ultra"}' "ponytail mode"

    local cfg="$T_HOME/.config/opencode/opencode.json"
    assert_eq "$(jq -r '.provider.openai.options.baseURL' "$cfg")" \
        "http://127.0.0.1:8787/w/opencode/openai/v1" "openai proxy route"
    assert_eq "$(jq -r '.provider.anthropic.options.baseURL' "$cfg")" \
        "http://127.0.0.1:8787/w/opencode/anthropic/v1" "anthropic proxy route"
    assert_eq "$(jq -r '.provider["opencode-go"].options.baseURL' "$cfg")" \
        "http://127.0.0.1:8787/w/opencode/compat/opencode-go/v1" "opencode-go proxy route"
    assert_eq "$(jq -r '.mcp.caveman.command[0]' "$cfg")" \
        "$T_HOME/.caveman/bin/caveman-mcp" "caveman MCP path"
    assert_eq "$(jq -r '.mcp.caveman.enabled' "$cfg")" "true" "caveman MCP enabled"
    assert_eq "$(jq -r '.plugins | index("@dietrichgebert/ponytail") != null' "$cfg")" \
        "true" "ponytail plugin listed"
    assert_eq "$(jq -r '.custom.keep' "$cfg")" "true" "existing user config preserved"
    assert_eq "$(jq -r '.instructions[0]' "$cfg")" "/keep/policy.md" "existing instructions preserved"
    assert_eq "$(jq -r 'has("rtk_instruction") or has("rtk_compress") or has("ponytail") or has("caveman")' "$cfg")" \
        "false" "unused OpenCode keys removed"
    assert_contains "$(cat "$T_HOME/.local/state/nocturne/harness-backups/opencode.json")" \
        '"custom": {"keep": true}'
    assert_contains "$(cat "$T_HOME/.caveman/caveman.yaml")" 'mode: compress'
    assert_contains "$(cat "$T_HOME/.caveman/caveman.yaml")" 'savings_profile: max'
    assert_contains "$(cat "$T_HOME/.caveman/caveman.yaml")" 'trim_level: smart_max'
    assert_eq "$(jq -r '.modules["waste-fixes"]' "$T_HOME/.caveman/cloud.json")" "true" "caveman waste-fixes"
    assert_eq "$(jq -r '.modules.routing' "$T_HOME/.caveman/cloud.json")" "false" "caveman routing off"
    assert_eq "$(jq -r '.telemetry.enabled' "$T_HOME/.caveman/cloud.json")" "false" "caveman telemetry off"
    assert_file "$T_HOME/.config/opencode/plugins/caveman-native.js"
    assert_file "$T_HOME/.config/opencode/plugins/rtk.ts"
    assert_file "$T_HOME/.claude/RTK.md"
    assert_contains "$(cat "$T_HOME/.claude/CLAUDE.md")" "@RTK"
    assert_absent "$T_HOME/.config/rtk/pipeline.toml"

    local skills_dir="$T_HOME/.config/opencode/skills"
    local count
    count=$(find "$skills_dir" -mindepth 1 -maxdepth 1 -type d | wc -l)
    assert_eq "$count" 27 "mandatory skill directory count"
    local skill
    for skill in audit-context-building codeql gh-cli obsidian-markdown defuddle doc-coauthoring skill-creator; do
        assert_file "$skills_dir/$skill/SKILL.md"
    done
    assert_absent "$skills_dir/old-skill"
    assert_absent "$T_HOME/.agents/skills/old-skill"
    assert_absent "$T_HOME/.claude/skills/old-skill"
    [[ -z $(find "$T_HOME/.agents/skills" -mindepth 1 -maxdepth 1 2>/dev/null) ]] ||
        fail "compatibility skills directory should be empty"
    [[ -z $(find "$T_HOME/.claude/skills" -mindepth 1 -maxdepth 1 2>/dev/null) ]] ||
        fail "Claude skills directory should be empty"
    assert_absent "$T_HOME/.local/state/skills/.skill-lock.json"
    local backup_skill backup_count backup_count_after
    backup_skill=$(find "$T_HOME/.local/state/nocturne/harness-backups" -path '*/agents/old-skill/SKILL.md' | head -n 1)
    assert_file "$backup_skill"
    backup_count=$(find "$T_HOME/.local/state/nocturne/harness-backups" -mindepth 1 -maxdepth 1 -type d | wc -l)

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "harness rerun exit code"
    assert_eq "$(jq -r '.custom.keep' "$cfg")" "true" "user config preserved on rerun"
    assert_eq "$(find "$skills_dir" -mindepth 1 -maxdepth 1 -type d | wc -l)" 27 "skills count on rerun"
    backup_count_after=$(find "$T_HOME/.local/state/nocturne/harness-backups" -mindepth 1 -maxdepth 1 -type d | wc -l)
    assert_eq "$backup_count_after" "$backup_count" "no extra skills backup on rerun"

    local log
    log=$(cat "$T_PACMAN/harness.log")
    assert_contains "$log" "npm install --global --prefix $T_HOME/.caveman/cli @caveman-ai/cli@latest"
    assert_contains "$log" "caveman setup --install"
    assert_contains "$log" "caveman telemetry off"
    assert_contains "$log" "caveman tools config set think.mode compress"
    assert_contains "$log" "caveman tools config set execute.proxy true"
    assert_contains "$log" "caveman enable opencode"
    assert_contains "$log" "curl -fsSL https://raw.githubusercontent.com/rtk-ai/rtk/refs/heads/master/install.sh -o"
    assert_contains "$log" "rtk telemetry disable"
    assert_contains "$log" "rtk config recall sqlite"
    assert_contains "$log" "rtk init -g --opencode --no-patch"
    assert_contains "$log" "opencode plugin add @dietrichgebert/ponytail"
    assert_contains "$log" "npx --yes skills@latest add trailofbits/skills -g -a opencode -y --copy --skill audit-context-building"
    assert_contains "$log" "npx --yes skills@latest add kepano/obsidian-skills -g -a opencode -y --copy --skill obsidian-markdown"
    assert_contains "$log" "npx --yes skills@latest add anthropics/skills -g -a opencode -y --copy --skill doc-coauthoring"
    assert_contains "$log" "--skill skill-creator"
}

test_harness_failure_modes() {
    export TEST_FONTS=1
    preinstall_all

    TEST_NPM_FAIL=1 run_installer --skip-packages
    [[ $LAST_RC -ne 0 ]] || fail "harness setup should fail when npm install fails"
    assert_contains "$LAST_OUT" "Could not install the Caveman CLI with npm."

    TEST_CURL_FAIL=1 run_installer --skip-packages
    [[ $LAST_RC -ne 0 ]] || fail "harness setup should fail when RTK download fails"
    assert_contains "$LAST_OUT" "Could not download the RTK installer."

    TEST_OPENCODE_PLUGIN_FAIL=1 run_installer --skip-packages
    [[ $LAST_RC -ne 0 ]] || fail "harness setup should fail when Ponytail plugin install fails"
    assert_contains "$LAST_OUT" "Could not install the Ponytail plugin"

    TEST_SKILLS_FAIL=1 run_installer --skip-packages
    [[ $LAST_RC -ne 0 ]] || fail "harness setup should fail when skills install fails"
    assert_contains "$LAST_OUT" "Could not install mandatory Trail of Bits skills."

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "harness setup should recover on retry"
    assert_contains "$LAST_OUT" "OpenCode harness ready."
}

test_spicetify_setup_and_idempotence() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.config/spicetify" "$T_HOME/.config/spotify"
    printf 'app.last-launched-version=1.2.3\n' >"$T_HOME/.config/spotify/prefs"
    printf '[Setting]\ncurrent_theme = caelestia\ncustom_setting = keep\n' \
        >"$T_HOME/.config/spicetify/config-xpui.ini"

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "spicetify setup exit code"
    assert_contains "$LAST_OUT" "Spicetify extensions ready: adblock.js spicy-lyrics.mjs"
    assert_contains "$LAST_OUT" "Spicetify theme ready: Nocturne"
    assert_contains "$LAST_OUT" "Spotify no-titlebar shim ready: $T_HOME/.local/lib/nocturne/cef-noframe.so"
    assert_contains "$LAST_OUT" "Spotify launcher override ready: $T_HOME/.local/share/applications/spotify.desktop"
    assert_contains "$LAST_OUT" "Spicetify extensions: adblock.js spicy-lyrics.mjs"
    assert_contains "$LAST_OUT" "Spicetify theme: Nocturne"
    assert_contains "$LAST_OUT" "Spotify no-titlebar shim: $T_HOME/.local/lib/nocturne/cef-noframe.so"

    local extensions="$T_HOME/.config/spicetify/Extensions"
    assert_eq "$(cat "$extensions/adblock.js")" "// adblockify stub" "adblockify file"
    assert_eq "$(cat "$extensions/spicy-lyrics.mjs")" "// spicy lyrics stub" "spicy lyrics file"
    assert_eq "$(stat -c %a "$extensions/adblock.js")" 644 "adblockify mode"
    assert_eq "$(stat -c %a "$extensions/spicy-lyrics.mjs")" 644 "spicy lyrics mode"
    [[ -z $(find "$extensions" -maxdepth 1 -name '.nocturne.*' -print -quit) ]] ||
        fail "staging directory left behind"

    local config="$T_HOME/.config/spicetify/config-xpui.ini"
    assert_contains "$(cat "$config")" "current_theme = Nocturne"
    assert_contains "$(cat "$config")" "color_scheme = Nocturne"
    assert_contains "$(cat "$config")" "inject_css = 1"
    assert_contains "$(cat "$config")" "inject_theme_js = 0"
    assert_contains "$(cat "$config")" "replace_colors = 1"
    assert_contains "$(cat "$config")" "extensions = adblock.js|spicy-lyrics.mjs"
    assert_contains "$(cat "$config")" "custom_setting = keep"

    local theme="$T_HOME/.config/spicetify/Themes/Nocturne"
    assert_copy_of "$theme/color.ini" "$REPO_ROOT/data/spicetify/nocturne/color.ini"
    assert_copy_of "$theme/user.css" "$REPO_ROOT/data/spicetify/nocturne/user.css"
    assert_eq "$(cat "$theme/.nocturne")" "Nocturne" "theme ownership marker"
    assert_eq "$(stat -c %a "$theme/color.ini")" 644 "color.ini mode"
    assert_eq "$(stat -c %a "$theme/user.css")" 644 "user.css mode"

    local shim="$T_HOME/.local/lib/nocturne/cef-noframe.so"
    assert_file "$shim"
    [[ -s $shim ]] || fail "compiled no-titlebar shim should not be empty"
    assert_eq "$(head -c 4 "$shim" | od -An -tx1 | tr -d ' \n')" "7f454c46" "shim ELF magic"
    [[ -z $(find "${shim%/*}" -maxdepth 1 -name '.cef-noframe.*' -print -quit) ]] ||
        fail "shim staging file left behind"

    local desktop="$T_HOME/.local/share/applications/spotify.desktop"
    assert_copy_of "$desktop" "$REPO_ROOT/data/integration/spotify.desktop"
    assert_eq "$(stat -c %a "$desktop")" 644 "desktop override mode"

    assert_file "$T_HOME/.local/state/spicetify/Backup/xpui.spa"
    local log harness
    log=$(cat "$T_PACMAN/spicetify.log")
    harness=$(cat "$T_PACMAN/harness.log")
    assert_contains "$log" "spicetify -n config extensions adblock.js extensions spicy-lyrics.mjs current_theme Nocturne color_scheme Nocturne inject_css 1 inject_theme_js 0 replace_colors 1"
    assert_contains "$log" "spicetify -n backup apply"
    assert_contains "$harness" "https://raw.githubusercontent.com/rxri/spicetify-extensions/main/adblock/adblock.js"
    assert_contains "$harness" "https://raw.githubusercontent.com/Spikerko/spicy-lyrics/main/builds/spicy-lyrics.mjs"

    : >"$T_PACMAN/spicetify.log"
    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "spicetify rerun exit code"
    log=$(cat "$T_PACMAN/spicetify.log")
    assert_contains "$log" "spicetify -n apply"
    [[ $log != *"backup apply"* ]] || fail "rerun should reuse the existing Spicetify backup"
    assert_eq "$(cat "$extensions/adblock.js")" "// adblockify stub" "adblockify updated on rerun"
    assert_eq "$(cat "$theme/.nocturne")" "Nocturne" "theme marker preserved on rerun"
    assert_copy_of "$theme/user.css" "$REPO_ROOT/data/spicetify/nocturne/user.css"
    assert_eq "$(grep -c '^current_theme' "$config")" 1 "single current_theme entry"
    assert_eq "$(grep -c '^extensions' "$config")" 1 "single extensions entry"
    assert_copy_of "$desktop" "$REPO_ROOT/data/integration/spotify.desktop"
}

test_spicetify_preserves_existing_extensions() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.config/spicetify/Extensions" "$T_HOME/.config/spotify"
    printf 'app.last-launched-version=1.2.3\n' >"$T_HOME/.config/spotify/prefs"
    printf 'user adblock\n' >"$T_HOME/.config/spicetify/Extensions/adblock.js"
    printf 'linked lyrics\n' >"$T_HOME/custom-lyrics.mjs"
    ln -s "$T_HOME/custom-lyrics.mjs" "$T_HOME/.config/spicetify/Extensions/spicy-lyrics.mjs"

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "spicetify preserve exit code"
    local extensions="$T_HOME/.config/spicetify/Extensions"
    local backup="$T_HOME/.local/state/nocturne/spicetify-backups/Extensions"
    assert_eq "$(cat "$backup/adblock.js")" "user adblock" "existing adblock backed up"
    [[ -L $backup/spicy-lyrics.mjs ]] || fail "existing lyrics symlink should be backed up as a symlink"
    [[ ! -L $extensions/spicy-lyrics.mjs ]] || fail "extension symlink should be replaced"
    assert_eq "$(cat "$T_HOME/custom-lyrics.mjs")" "linked lyrics" "symlink target untouched"
    assert_eq "$(cat "$extensions/spicy-lyrics.mjs")" "// spicy lyrics stub" "lyrics replaced"

    printf 'user modified\n' >"$extensions/adblock.js"
    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "spicetify second rerun exit code"
    assert_eq "$(cat "$backup/adblock.js")" "user adblock" "original extension backup preserved"
    assert_eq "$(cat "$extensions/adblock.js")" "// adblockify stub" "extension refreshed from upstream"
}

test_spicetify_theme_and_launcher_backups() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.config/spicetify/Themes/Nocturne" \
        "$T_HOME/.config/spotify" "$T_HOME/.local/share/applications"
    printf 'app.last-launched-version=1.2.3\n' >"$T_HOME/.config/spotify/prefs"
    printf 'user theme css\n' >"$T_HOME/.config/spicetify/Themes/Nocturne/user.css"
    printf 'user theme color\n' >"$T_HOME/.config/spicetify/Themes/Nocturne/color.ini"
    printf 'user launcher\n' >"$T_HOME/.local/share/applications/spotify.desktop"

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "spicetify backup exit code"
    local theme="$T_HOME/.config/spicetify/Themes/Nocturne"
    local theme_backup="$T_HOME/.local/state/nocturne/spicetify-backups/Themes/Nocturne"
    assert_eq "$(cat "$theme_backup/user.css")" "user theme css" "existing theme user.css backed up"
    assert_eq "$(cat "$theme_backup/color.ini")" "user theme color" "existing theme color.ini backed up"
    assert_copy_of "$theme/user.css" "$REPO_ROOT/data/spicetify/nocturne/user.css"
    assert_eq "$(cat "$theme/.nocturne")" "Nocturne" "theme ownership marker"
    local desktop="$T_HOME/.local/share/applications/spotify.desktop"
    local desktop_backup="$T_HOME/.local/state/nocturne/spotify-backups/spotify.desktop"
    assert_eq "$(cat "$desktop_backup")" "user launcher" "existing launcher backed up"
    assert_copy_of "$desktop" "$REPO_ROOT/data/integration/spotify.desktop"

    printf 'modified installed theme\n' >"$theme/user.css"
    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "spicetify backup rerun exit code"
    assert_eq "$(cat "$theme_backup/user.css")" "user theme css" "theme backup preserved"
    assert_copy_of "$theme/user.css" "$REPO_ROOT/data/spicetify/nocturne/user.css"
    assert_eq "$(cat "$desktop_backup")" "user launcher" "launcher backup preserved"
}

test_spicetify_skips_apply_without_spotify_prefs() {
    export TEST_FONTS=1
    preinstall_all
    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "uninitialized Spotify exit code"
    assert_contains "$LAST_OUT" "Spotify has not been launched yet"
    assert_file "$T_HOME/.config/spicetify/Extensions/adblock.js"
    assert_file "$T_HOME/.config/spicetify/Extensions/spicy-lyrics.mjs"
    assert_file "$T_HOME/.config/spicetify/Themes/Nocturne/user.css"
    assert_file "$T_HOME/.local/lib/nocturne/cef-noframe.so"
    assert_file "$T_HOME/.local/share/applications/spotify.desktop"
    local log
    log=$(cat "$T_PACMAN/spicetify.log")
    assert_contains "$log" "spicetify -n config extensions adblock.js extensions spicy-lyrics.mjs current_theme Nocturne color_scheme Nocturne inject_css 1 inject_theme_js 0 replace_colors 1"
    [[ $log != *" apply"* ]] || fail "apply should not run before Spotify creates its prefs file"
}

test_spicetify_failure_modes() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.config/spicetify/Extensions" "$T_HOME/.config/spotify"
    printf 'app.last-launched-version=1.2.3\n' >"$T_HOME/.config/spotify/prefs"
    printf 'keep adblock\n' >"$T_HOME/.config/spicetify/Extensions/adblock.js"

    TEST_SPICETIFY_DOWNLOAD_FAIL=1 run_installer --skip-packages
    [[ $LAST_RC -ne 0 ]] || fail "spicetify setup should fail when a download fails"
    assert_contains "$LAST_OUT" "Could not download Spicetify extension adblock.js"
    assert_eq "$(cat "$T_HOME/.config/spicetify/Extensions/adblock.js")" "keep adblock" \
        "download failure preserves the existing extension"
    assert_absent "$T_HOME/.config/spicetify/Extensions/spicy-lyrics.mjs"
    [[ -z $(find "$T_HOME/.config/spicetify/Extensions" -maxdepth 1 -name '.nocturne.*' -print -quit) ]] ||
        fail "failed download should clean the staging directory"

    TEST_SPICETIFY_FAIL=1 run_installer --skip-packages
    [[ $LAST_RC -ne 0 ]] || fail "spicetify setup should fail when backup apply fails"
    assert_contains "$LAST_OUT" "Spicetify backup and apply failed."
    assert_file "$T_HOME/.config/spicetify/Extensions/spicy-lyrics.mjs"

    mkdir -p "$T_HOME/.local/state/spicetify/Backup"
    printf 'backup\n' >"$T_HOME/.local/state/spicetify/Backup/xpui.spa"
    TEST_SPICETIFY_FAIL=1 run_installer --skip-packages
    [[ $LAST_RC -ne 0 ]] || fail "spicetify setup should fail when apply fails"
    assert_contains "$LAST_OUT" "Spicetify apply failed."

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "spicetify retry exit code"
    assert_contains "$LAST_OUT" "Spicetify extensions ready: adblock.js spicy-lyrics.mjs"
}

test_spotify_noframe_build_failure() {
    local empty="$T_HOME/empty-bin"
    mkdir -p "$empty"
    local out
    if out=$(
        exec 2>&1
        export HOME="$T_HOME/compiler-home"
        source "$REPO_ROOT/lib/common.sh"
        export PATH="$empty"
        source "$REPO_ROOT/lib/spotify-noframe.sh"
        spotify_noframe_build
    ); then
        fail "no-titlebar build should fail without a compiler"
    fi
    assert_contains "$out" "C compiler (gcc or cc) is required to build the Spotify no-titlebar shim."
    assert_absent "$T_HOME/compiler-home/.local/lib/nocturne/cef-noframe.so"

    mkdir -p "$T_HOME/badcc"
    printf '#!/bin/sh\nexit 1\n' >"$T_HOME/badcc/gcc"
    chmod +x "$T_HOME/badcc/gcc"
    if out=$(
        exec 2>&1
        export HOME="$T_HOME/compiler-home2"
        source "$REPO_ROOT/lib/common.sh"
        export PATH="$T_HOME/badcc:$SANDBOX_BIN"
        source "$REPO_ROOT/lib/spotify-noframe.sh"
        spotify_noframe_build
    ); then
        fail "no-titlebar build should fail when the compiler fails"
    fi
    assert_contains "$out" "Could not build Spotify no-titlebar shim."
    local libdir="$T_HOME/compiler-home2/.local/lib/nocturne"
    assert_absent "$libdir/cef-noframe.so"
    [[ -z $(find "$libdir" -maxdepth 1 -name '.cef-noframe.*' -print -quit) ]] ||
        fail "failed shim build should clean its staging file"
}

test_spotify_wrapper_and_uninstall() {
    export TEST_FONTS=1
    preinstall_all
    mkdir -p "$T_HOME/.local/share/applications"
    printf 'user launcher\n' >"$T_HOME/.local/share/applications/spotify.desktop"

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "spotify setup exit code"
    local shim="$T_HOME/.local/lib/nocturne/cef-noframe.so"
    assert_copy_of "$T_HOME/.local/bin/spotify" "$REPO_ROOT/data/integration/wrapper.sh"

    cat >"$T_STUB/spotify" <<'EOF'
#!/usr/bin/env bash
printf 'preload=%s args=%s\n' "${LD_PRELOAD-}" "$*"
EOF
    chmod +x "$T_STUB/spotify"
    local out
    out=$(env -i HOME="$T_HOME" PATH="$T_HOME/.local/bin:$T_STUB:$SANDBOX_BIN" \
        "$T_HOME/.local/bin/spotify" --uri=spotify:track:test 2>&1)
    assert_contains "$out" "preload=$shim args=--uri=spotify:track:test"
    out=$(env -i HOME="$T_HOME" PATH="$T_HOME/.local/bin:$T_STUB:$SANDBOX_BIN" \
        LD_PRELOAD="$shim" "$T_HOME/.local/bin/spotify" 2>&1)
    assert_contains "$out" "preload=$shim:$shim args="
    rm -f -- "$shim"
    out=$(env -i HOME="$T_HOME" PATH="$T_HOME/.local/bin:$T_STUB:$SANDBOX_BIN" \
        "$T_HOME/.local/bin/spotify" 2>&1)
    assert_contains "$out" "preload= args="

    run_installer uninstall
    assert_eq "$LAST_RC" 0 "spotify uninstall exit code"
    assert_absent "$T_HOME/.local/bin/spotify"
    assert_absent "$shim"
    assert_eq "$(cat "$T_HOME/.local/share/applications/spotify.desktop")" "user launcher" \
        "backed-up launcher restored on uninstall"

    rm -f -- "$T_HOME/.local/share/applications/spotify.desktop"
    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "spotify reinstall exit code"
    assert_copy_of "$T_HOME/.local/share/applications/spotify.desktop" \
        "$REPO_ROOT/data/integration/spotify.desktop"
    run_installer uninstall
    assert_eq "$LAST_RC" 0 "spotify second uninstall exit code"
    assert_absent "$T_HOME/.local/share/applications/spotify.desktop"
}

test_spicetify_dry_run_and_missing() {
    export TEST_FONTS=1
    run_installer --dry-run
    assert_eq "$LAST_RC" 0 "spicetify dry-run exit code"
    assert_contains "$LAST_OUT" "[dry-run] download and install Spicetify extension adblock.js to $T_HOME/.config/spicetify/Extensions/adblock.js"
    assert_contains "$LAST_OUT" "[dry-run] install Spicetify theme Nocturne to $T_HOME/.config/spicetify/Themes/Nocturne"
    assert_contains "$LAST_OUT" "[dry-run] compile Spotify no-titlebar shim to $T_HOME/.local/lib/nocturne/cef-noframe.so"
    assert_contains "$LAST_OUT" "[dry-run] install Spotify launcher override at $T_HOME/.local/share/applications/spotify.desktop"
    assert_contains "$LAST_OUT" "[dry-run] spicetify -n config extensions adblock.js extensions spicy-lyrics.mjs current_theme Nocturne color_scheme Nocturne inject_css 1 inject_theme_js 0 replace_colors 1"
    assert_contains "$LAST_OUT" "[dry-run] spicetify -n backup apply"
    assert_absent "$T_HOME/.config"

    run_installer --skip-packages
    assert_eq "$LAST_RC" 0 "missing spicetify should not fail skip-packages setup"
    assert_contains "$LAST_OUT" "spicetify is not installed; skipping Spicetify setup."
    assert_absent "$T_HOME/.local/share/applications/spotify.desktop"
    assert_absent "$T_HOME/.local/lib/nocturne/cef-noframe.so"
}

test_curl_bootstrap() {
    local src="$T_HOME/bootstrap-src" bare="$T_HOME/remote.git"
    mkdir -p "$src/lib" "$src/stow"
    cat >"$src/install.sh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" > "$HOME/bootstrap-install-args"
EOF
    chmod +x "$src/install.sh"
    printf 'keep\n' >"$src/lib/.keep"
    printf 'keep\n' >"$src/stow/.keep"
    git -C "$src" init -q -b main
    git -C "$src" add install.sh lib/.keep stow/.keep
    git -C "$src" -c user.name=Test -c user.email=test@example.com commit -qm initial
    git clone -q --bare "$src" "$bare"

    local fresh_home="$T_HOME/bootstrap-home"
    mkdir -p "$fresh_home"
    set +e
    LAST_OUT=$(env -i PATH="$SANDBOX_BIN" HOME="$fresh_home" XDG_STATE_HOME="$fresh_home/.local/state" \
        NOCTURNE_REPO_URL="file://$bare" NOCTURNE_DIR="$fresh_home/nocturne" \
        bash "$REPO_ROOT/bootstrap.sh" --dry-run --skip-packages 2>&1)
    LAST_RC=$?
    set -e
    assert_eq "$LAST_RC" 0 "fresh bootstrap exit code"
    assert_contains "$LAST_OUT" "Cloning Nocturne into $fresh_home/nocturne"
    assert_eq "$(cat "$fresh_home/bootstrap-install-args")" "--dry-run --skip-packages" "bootstrap forwards arguments"
    assert_eq "$(git -C "$fresh_home/nocturne" rev-parse --abbrev-ref HEAD)" "main" "bootstrap checkout branch"

    printf 'v2\n' >"$src/version2"
    git -C "$src" add version2
    git -C "$src" -c user.name=Test -c user.email=test@example.com commit -qm second
    git -C "$src" push -q "$bare" main
    rm -f "$fresh_home/bootstrap-install-args"
    set +e
    LAST_OUT=$(env -i PATH="$SANDBOX_BIN" HOME="$fresh_home" XDG_STATE_HOME="$fresh_home/.local/state" \
        NOCTURNE_REPO_URL="file://$bare" NOCTURNE_DIR="$fresh_home/nocturne" \
        bash "$REPO_ROOT/bootstrap.sh" --skip-packages 2>&1)
    LAST_RC=$?
    set -e
    assert_eq "$LAST_RC" 0 "clean bootstrap update exit code"
    assert_contains "$LAST_OUT" "Updating Nocturne in $fresh_home/nocturne"
    assert_file "$fresh_home/nocturne/version2"
    assert_eq "$(cat "$fresh_home/bootstrap-install-args")" "--skip-packages" "bootstrap update forwards arguments"

    printf 'dirty\n' >"$fresh_home/nocturne/dirty"
    rm -f "$fresh_home/bootstrap-install-args"
    set +e
    LAST_OUT=$(env -i PATH="$SANDBOX_BIN" HOME="$fresh_home" XDG_STATE_HOME="$fresh_home/.local/state" \
        NOCTURNE_REPO_URL="file://$bare" NOCTURNE_DIR="$fresh_home/nocturne" \
        bash "$REPO_ROOT/bootstrap.sh" --skip-packages 2>&1)
    LAST_RC=$?
    set -e
    [[ $LAST_RC -ne 0 ]] || fail "bootstrap should reject a dirty worktree"
    assert_contains "$LAST_OUT" "Nocturne worktree is dirty"
    assert_absent "$fresh_home/bootstrap-install-args"

    local other_home="$T_HOME/bootstrap-other-home" other_dir="$T_HOME/not-nocturne"
    mkdir -p "$other_home" "$other_dir"
    printf 'keep\n' >"$other_dir/keep"
    set +e
    LAST_OUT=$(env -i PATH="$SANDBOX_BIN" HOME="$other_home" XDG_STATE_HOME="$other_home/.local/state" \
        NOCTURNE_REPO_URL="file://$bare" NOCTURNE_DIR="$other_dir" \
        bash "$REPO_ROOT/bootstrap.sh" 2>&1)
    LAST_RC=$?
    set -e
    [[ $LAST_RC -ne 0 ]] || fail "bootstrap should reject a non-Nocturne directory"
    assert_contains "$LAST_OUT" "not a Nocturne Git checkout"
    assert_eq "$(cat "$other_dir/keep")" "keep" "bootstrap leaves foreign directory intact"

    local curl_bin="$T_HOME/bootstrap-curl-bin" piped_home="$T_HOME/bootstrap-piped-home"
    mkdir -p "$curl_bin" "$piped_home"
    printf '#!/usr/bin/env bash\ncat "%s"\n' "$REPO_ROOT/bootstrap.sh" >"$curl_bin/curl"
    chmod +x "$curl_bin/curl"
    set +e
    LAST_OUT=$(cat "$REPO_ROOT/install.sh" | env -i PATH="$curl_bin:$SANDBOX_BIN" HOME="$piped_home" \
        XDG_STATE_HOME="$piped_home/.local/state" NOCTURNE_REPO_URL="file://$bare" \
        NOCTURNE_DIR="$piped_home/nocturne" NOCTURNE_BOOTSTRAP_URL="test" \
        bash -s -- --skip-packages 2>&1)
    LAST_RC=$?
    set -e
    assert_eq "$LAST_RC" 0 "piped install bootstrap exit code"
    assert_contains "$LAST_OUT" "Cloning Nocturne into $piped_home/nocturne"
    assert_file "$piped_home/nocturne/install.sh"
    assert_eq "$(cat "$piped_home/bootstrap-install-args")" "--skip-packages" "piped install forwards arguments"
}

test_wallpaper_focus_daemon() {
    local out
    if ! out=$(python3 "$REPO_ROOT/tests/wallpaper_focus_test.py" 2>&1); then
        fail "wallpaper focus daemon test failed: $out"
    fi
    assert_contains "$out" "wallpaper focus daemon: valid"
}

test_update_rejects_dirty_tree() {
    TEST_GIT_DIRTY=1 run_installer --dry-run update
    [[ $LAST_RC -ne 0 ]] || fail "update should reject a dirty worktree"
    assert_contains "$LAST_OUT" "Repository has uncommitted changes."
    [[ ! -s $T_PACMAN/git.log ]] || ! grep -q 'pull --ff-only' "$T_PACMAN/git.log" ||
        fail "update should not pull from a dirty worktree"
}

# shellcheck disable=SC2034




run_test "fresh minimal Arch installs packages and dotfiles" test_fresh_minimal_arch
run_test "default wallpaper install, overwrite, and Noctalia sync" test_default_wallpaper_install_and_sync
run_test "Noctalia state overrides cleared on setup" test_noctalia_state_overrides_cleared_on_setup
run_test "all packages installed skips pacman install" test_all_installed_skips_pacman
run_test "backup, idempotent rerun, uninstall, restore" test_backup_idempotent_uninstall_restore
run_test "stale symlink and folded directory symlink" test_stale_and_folded_symlinks
run_test "current repo symlinks migrate to copies" test_current_repo_symlinks_migrate_to_copies
run_test "uninstall preserves modified files" test_uninstall_preserves_modified_files
run_test "legacy layout symlinks migrate" test_legacy_layout_symlinks_migrate
run_test "validation failure rolls back" test_validation_failure_rolls_back
run_test "restore preserves current files" test_restore_preserves_current_files
run_test "restore without snapshot fails" test_restore_without_snapshot_fails
run_test "dry-run makes no changes" test_dry_run_makes_no_changes
run_test "custom XDG_CONFIG_HOME rejected" test_custom_xdg_config_home_rejected
run_test "non-Arch fallback works with commands" test_non_arch_fallback_with_commands
run_test "non-Arch fallback fails without core commands" test_non_arch_missing_core_fails
run_test "skip-packages installs dotfiles only" test_skip_packages_installs_dotfiles
run_test "skip-packages installs fastfetch without stow" test_skip_packages_installs_fastfetch_without_stow
run_test "doctor is read-only" test_doctor_is_read_only
run_test "theme set syncs Noctalia and setup resets state" test_theme_set_syncs_noctalia
run_test "theme auto mode uses Noctalia and local fallback" test_theme_auto_mode
run_test "theme preview, list, help, and validation" test_theme_preview_list_help
run_test "theme argument errors" test_theme_argument_errors
run_test "theme rollback and invalid state" test_theme_rollback_and_invalid_state
run_test "theme dry-run and Noctalia failure" test_theme_dry_run_and_set_failure
run_test "fixed packages and removed CLI" test_fixed_package_list
run_test "fixed core components and theme files" test_fixed_core_components_and_theme
run_test "GTK/Thunar, SDDM, and UWSM setup and uninstall" test_gtk_thunar_sddm_and_uwsm_setup
run_test "GTK and SDDM rollback on failure" test_gtk_and_sddm_rollback_on_failure
run_test "theme backup refresh and user state preservation" test_theme_backup_refresh_and_preserve_user_state
run_test "integration wrappers and conflict backups" test_integration_wrappers_and_conflicts
run_test "AUR default paru bootstrap dry-run" test_aur_default_paru_bootstrap_dry_run
run_test "AUR uses installed yay" test_aur_uses_installed_yay
run_test "AUR prefers paru when both installed" test_aur_prefers_paru_when_both_installed
run_test "profiles save, load, delete" test_profiles_save_load_delete
run_test "doctor reports fixed packages" test_doctor_reports_packages
run_test "update reapplies profile" test_update_reapplies_profile
run_test "non-TTY dry run" test_non_tty_setup_dry_run
run_test "legacy shell blocks and uninstall ownership" test_legacy_shell_blocks_and_uninstall_ownership
run_test "default login shell setup and restore" test_default_shell_setup_and_restore
run_test "prune rotation safety" test_prune_rotation
run_test "restore retention and ownership" test_restore_retention_and_ownership
run_test "restore rejects unsafe snapshots" test_restore_rejects_unsafe_snapshots
run_test "restore failure rolls back" test_restore_failure_rolls_back
run_test "backup failure retention and latest snapshot" test_backup_failure_handling
run_test "shell block and state hardening" test_shell_block_hardening
run_test "integration and input validation" test_integration_and_input_validation
run_test "profile and theme hardening" test_profiles_and_theme_hardening
run_test "AUR hardening" test_aur_hardening
run_test "wrapper recursion and relative PATH" test_wrapper_recursion_and_relative_path
run_test "harness setup and mandatory skills" test_harness_setup_and_mandatory_skills
run_test "harness failure modes and retry" test_harness_failure_modes
run_test "Spicetify extension setup and idempotence" test_spicetify_setup_and_idempotence
run_test "Spicetify preserves existing extension files" test_spicetify_preserves_existing_extensions
run_test "Spicetify theme and launcher backups" test_spicetify_theme_and_launcher_backups
run_test "Spicetify skips apply without Spotify prefs" test_spicetify_skips_apply_without_spotify_prefs
run_test "Spicetify failure modes and retry" test_spicetify_failure_modes
run_test "Spotify no-titlebar build failure" test_spotify_noframe_build_failure
run_test "Spotify wrapper preload and uninstall" test_spotify_wrapper_and_uninstall
run_test "Spicetify dry-run and missing command" test_spicetify_dry_run_and_missing
run_test "wallpaper focus daemon pauses and resumes" test_wallpaper_focus_daemon
run_test "curl bootstrap clone, update, and piped install" test_curl_bootstrap
run_test "update rejects dirty worktree" test_update_rejects_dirty_tree

printf '\n%d tests, %d failed\n' "$TOTAL" "$FAILED"
if ((FAILED > 0)); then
    exit 1
fi
