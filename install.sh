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

if ! rust_usable; then
    if ((dry_run)); then
        printf '  [dry-run] Rust toolchain not found; would ensure rustup and stable toolchain\n' >&2
        printf '  [dry-run] cargo build --release --locked --offline --manifest-path %s/Cargo.toml\n' "$NOCTURNE_ROOT" >&2
        printf '  [dry-run] %s --dry-run %s\n' "${XDG_CACHE_HOME:-$HOME/.cache}/nocturne/build/release/nocturne" "$*" >&2
        exit 0
    fi
    if command -v rustup >/dev/null 2>&1; then
        rustup default stable --profile minimal || die "Could not install the stable Rust toolchain with rustup."
    elif command -v pacman >/dev/null 2>&1; then
        if command -v sudo >/dev/null 2>&1; then
            privilege=sudo
        elif command -v doas >/dev/null 2>&1; then
            privilege=doas
        else
            die "Rust is required, and neither sudo nor doas is available to install rustup."
        fi
        "$privilege" pacman -S --needed --noconfirm rustup || die "Could not install rustup."
        if ! command -v rustup >/dev/null 2>&1 ||
            ! rustup default stable --profile minimal; then
            die "Could not install the stable Rust toolchain."
        fi
    else
        command -v curl >/dev/null 2>&1 || die "Rust is required, and curl is unavailable to install rustup."
        curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs |
            sh -s -- -y --profile minimal || die "Could not install Rust with rustup."
    fi
    export PATH="$HOME/.cargo/bin:$PATH"
    hash -r 2>/dev/null || true
    rust_usable || die "Rust toolchain is required; rustc and cargo are still unavailable."
fi

build_dir="${XDG_CACHE_HOME:-$HOME/.cache}/nocturne/build"
mkdir -p -- "$build_dir"
cargo build --release --locked --offline \
    --manifest-path "$NOCTURNE_ROOT/Cargo.toml" \
    --target-dir "$build_dir" >&2 || die "Could not build the Nocturne CLI."

binary="$build_dir/release/nocturne"
[[ -x $binary ]] || die "Nocturne CLI binary was not produced: $binary"
exec "$binary" "$@"
