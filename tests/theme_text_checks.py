"""Text-level wiring checks for shipped Nocturne configs."""

from __future__ import annotations

import re

from theme_token_checks import ROOT

TEXT_CHECKS = {
    "stow/kitty/.config/nocturne/kitty/kitty.conf": [
        "include ~/.local/state/nocturne/theme/kitty-colors.conf",
        "font_family JetBrainsMono Nerd Font",
    ],
    "stow/ghostty/.config/nocturne/ghostty/config": [
        "config-file = ?~/.local/state/nocturne/theme/ghostty-colors",
    ],
    "stow/foot/.config/nocturne/foot/foot.ini": [
        "include=-~/.local/state/nocturne/theme/foot-colors.ini",
    ],
    "stow/wezterm/.config/nocturne/wezterm/wezterm.lua": [
        "/.local/state/nocturne/theme/wezterm-colors.lua",
        "pcall(dofile, theme_path)",
        "config.colors = generated",
    ],
    "stow/neovim/.config/nocturne/neovim/init.lua": [
        "~/.local/state/nocturne/theme/nvim.lua",
        "dofile(theme_file)",
    ],
    "stow/vim/.config/nocturne/vim/vimrc": [
        "~/.local/state/nocturne/theme/vim.vim",
        "source ",
    ],
    "stow/emacs/.config/nocturne/emacs/init.el": [
        '"themes"',
        "nocturne-crimson-theme.el",
        "(load-theme 'nocturne-crimson t)",
    ],
    "stow/bash/.config/nocturne/bash/bashrc": [
        'export PATH="$HOME/.local/bin:$PATH"',
        "starship init bash",
        "zoxide init bash",
        "fzf --bash",
    ],
    "stow/zsh/.config/nocturne/zsh/zshrc": [
        'path=("$HOME/.local/bin" $path)',
        "starship init zsh",
        "zoxide init zsh",
        "fzf --zsh",
    ],
    "stow/fish/.config/nocturne/fish/config.fish": [
        "fish_add_path --global $HOME/.local/bin",
        "starship init fish | source",
        "zoxide init fish | source",
        "fzf --fish | source",
    ],
    "stow/niri/.config/nocturne/niri/config.kdl": [
        'include optional=true "~/.local/state/nocturne/theme/niri-colors.kdl"',
    ],
    "stow/alacritty/.config/nocturne/alacritty/alacritty.toml": [
        "~/.local/state/nocturne/theme/alacritty.toml",
    ],
}


def _validate_btop(errors: list[str]) -> None:
    btop = (ROOT / "stow/btop/.config/nocturne/btop/btop.conf").read_text(encoding="utf-8")
    for line in btop.splitlines():
        if line and not line.startswith("#") and not re.fullmatch(r"[a-z_]+ = .+", line):
            errors.append(f"btop config: malformed line {line!r}")
    if 'color_theme = "nocturne"' not in btop:
        errors.append("btop config: color_theme must be nocturne")
    theme = (ROOT / "stow/btop/.config/nocturne/btop/themes/nocturne.theme").read_text(encoding="utf-8")
    theme_keys = []
    for line in theme.splitlines():
        if not line or line.startswith("#"):
            continue
        match = re.fullmatch(r'theme\[([a-z_]+)\]="#([0-9A-Fa-f]{6})"', line)
        if not match:
            errors.append(f"btop theme: malformed line {line!r}")
        else:
            theme_keys.append(match.group(1))
    required = (
        "main_bg", "main_fg", "title", "hi_fg", "selected_bg", "selected_fg",
        "cpu_start", "cpu_mid", "cpu_end", "proc_pause_bg",
    )
    for key in required:
        if key not in theme_keys:
            errors.append(f"btop theme: missing key {key}")


def validate_text_configs(errors: list[str]) -> None:
    for relative, needles in TEXT_CHECKS.items():
        path = ROOT / relative
        if not path.is_file():
            errors.append(f"missing config file: {relative}")
            continue
        text = path.read_text(encoding="utf-8")
        for needle in needles:
            if needle not in text:
                errors.append(f"{relative}: missing {needle!r}")
    _validate_btop(errors)
