#!/usr/bin/env bash
# Nocturne installer bootstrap: ensure Rust, build the CLI, then exec it.
set -euo pipefail

if [[ -z ${BASH_SOURCE[0]:-} || ! -f ${BASH_SOURCE[0]:-} ]]; then
    bootstrap_url=${NOCTURNE_BOOTSTRAP_URL:-https://raw.githubusercontent.com/evreniel/nocturne/main/bootstrap.sh}
    if ! bootstrap=$(curl -fsSL "$bootstrap_url"); then
        printf 'nocturne: could not download bootstrap script: %s\n' "$bootstrap_url" >&2
        exit 1
    fi
    exec bash -c "$bootstrap" nocturne-bootstrap "$@" </dev/null
fi

NOCTURNE_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export NOCTURNE_ROOT

die() {
    printf 'nocturne: %s\n' "$*" >&2
    exit 1
}

rust_usable() {
    command -v rustc >/dev/null 2>&1 &&
        command -v cargo >/dev/null 2>&1 &&
        rustc --version >/dev/null 2>&1 &&
        cargo --version >/dev/null 2>&1
}

linker_usable() {
    local compiler
    for compiler in cc gcc clang; do
        if command -v "$compiler" >/dev/null 2>&1 &&
            "$compiler" --version >/dev/null 2>&1; then
            return 0
        fi
    done
    return 1
}

privilege_cmd() {
    if command -v sudo >/dev/null 2>&1; then
        printf 'sudo\n'
    elif command -v doas >/dev/null 2>&1; then
        printf 'doas\n'
    else
        return 1
    fi
}

dry_run=0
for arg in "$@"; do
    case "$arg" in
        --dry-run)
            dry_run=1
            ;;
        --)
            break
            ;;
    esac
done

if ! rust_usable || ! linker_usable; then
    if ((dry_run)); then
        if ! rust_usable; then
            printf '  [dry-run] Rust toolchain not found; would ensure rustup and stable toolchain\n' >&2
        fi
        if ! linker_usable; then
            printf '  [dry-run] C linker not found; would ensure gcc\n' >&2
        fi
        printf '  [dry-run] cargo build --release --locked --offline --manifest-path %s/Cargo.toml\n' "$NOCTURNE_ROOT" >&2
        printf '  [dry-run] %s --dry-run %s\n' "${XDG_CACHE_HOME:-$HOME/.cache}/nocturne/build/release/nocturne" "$*" >&2
        exit 0
    fi
    if command -v pacman >/dev/null 2>&1; then
        privilege=$(privilege_cmd) ||
            die "Rust or a C linker is required, and neither sudo nor doas is available to install packages."
        packages=()
        if ! rust_usable; then
            packages+=(rustup)
        fi
        if ! linker_usable; then
            packages+=(gcc)
        fi
        if ((${#packages[@]})); then
            "$privilege" pacman -Syu --needed --noconfirm "${packages[@]}" ||
                die "Could not install required packages: ${packages[*]}."
        fi
        if ! rust_usable; then
            if command -v rustup >/dev/null 2>&1; then
                rustup default stable --profile minimal ||
                    die "Could not install the stable Rust toolchain with rustup."
            else
                die "rustup is unavailable after installation."
            fi
        fi
    elif ! rust_usable; then
        if command -v rustup >/dev/null 2>&1; then
            rustup default stable --profile minimal ||
                die "Could not install the stable Rust toolchain with rustup."
        else
            command -v curl >/dev/null 2>&1 ||
                die "Rust is required, and curl is unavailable to install rustup."
            curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs |
                sh -s -- -y --profile minimal || die "Could not install Rust with rustup."
        fi
    else
        die "A C linker is required to build Nocturne, and no supported linker was found."
    fi
    export PATH="$HOME/.cargo/bin:$PATH"
    hash -r 2>/dev/null || true
    rust_usable || die "Rust toolchain is required; rustc and cargo are still unavailable."
    linker_usable || die "C linker is required to build Nocturne; install gcc or another C compiler."
fi

build_dir="${XDG_CACHE_HOME:-$HOME/.cache}/nocturne/build"
mkdir -p -- "$build_dir"
cargo build --release --locked --offline \
    --manifest-path "$NOCTURNE_ROOT/Cargo.toml" \
    --target-dir "$build_dir" >&2 || die "Could not build the Nocturne CLI."

binary="$build_dir/release/nocturne"
[[ -x $binary ]] || die "Nocturne CLI binary was not produced: $binary"
exec "$binary" "$@"
