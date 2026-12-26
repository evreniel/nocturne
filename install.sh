#!/usr/bin/env bash
# Nocturne install script: symlinks the config files into $HOME with GNU Stow.
set -euo pipefail

cd "$(dirname "$0")"

if ! command -v stow >/dev/null 2>&1; then
    echo "GNU Stow is required. Install it with: sudo pacman -S stow"
    exit 1
fi

stow -t "$HOME" -R niri noctalia

echo "Config files installed into $HOME."
echo "Validate with: niri validate"
echo "Start the session with: uwsm start niri-session   (or: niri-session)"
