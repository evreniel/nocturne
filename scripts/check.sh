#!/usr/bin/env bash
# Run local Rust, shell, config, and theme validation without touching the host.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

# Validate real tools instead of installed Nocturne wrappers or session config.
clean_path=""
IFS=: read -r -a path_dirs <<<"${PATH:-}"
for dir in "${path_dirs[@]}"; do
    case "$dir" in
        "" | "$HOME/.local/bin" | "$HOME/.local/bin/") continue ;;
    esac
    clean_path="${clean_path:+$clean_path:}$dir"
done
export PATH="$clean_path"
unset KITTY_CONFIG_DIRECTORY STARSHIP_CONFIG NOCTURNE_ROOT

cargo fmt --check
cargo clippy --all-targets --locked --offline -- -D warnings
cargo test --locked --offline
cargo build --release --locked --offline

for file in bootstrap.sh install.sh scripts/check.sh \
    data/integration/wrapper.sh data/integration/uwsm-niri-env.sh; do
    bash -n "$file"
done
shellcheck -x bootstrap.sh install.sh scripts/check.sh \
    data/integration/wrapper.sh data/integration/uwsm-niri-env.sh

for file in cli/completions/nocturne.fish \
    stow/fish/.config/nocturne/fish/config.fish \
    data/integration/fish-nocturne.fish; do
    fish -n "$file"
done

niri validate -c stow/niri/.config/nocturne/niri/config.kdl
STARSHIP_CONFIG="$PWD/stow/starship/.config/nocturne/starship/starship.toml" \
    starship print-config >/dev/null
fastfetch -c stow/fastfetch/.config/nocturne/fastfetch/config.jsonc --format json >/dev/null

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
kitty_output=$(HOME="$tmp" kitty +runpy 'import sys
from kitty.config import load_config
load_config(sys.argv[1])' "$PWD/stow/kitty/.config/nocturne/kitty/kitty.conf" 2>&1)
if grep -q 'Ignoring unknown config key' <<<"$kitty_output"; then
    printf '%s\n' "$kitty_output" >&2
    exit 1
fi
cp "$(command -v btop)" "$tmp/btop"
"$tmp/btop" --default-config >"$tmp/btop-default.conf"
python3 - "$tmp/btop-default.conf" <<'PY'
import re
import sys
from pathlib import Path

default = Path(sys.argv[1]).read_text(encoding="utf-8")
ours = Path("stow/btop/.config/nocturne/btop/btop.conf").read_text(encoding="utf-8")
default_keys = set(re.findall(r"^([a-z_]+)\s*=", default, re.M))
our_keys = set(re.findall(r"^([a-z_]+)\s*=", ours, re.M))
unknown = sorted(our_keys - default_keys)
assert not unknown, unknown
print("optional configs valid")
PY

python3 tests/theme_assets_test.py
