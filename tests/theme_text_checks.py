"""Text-level wiring checks for shipped Nocturne configs."""

from __future__ import annotations

import re

from theme_token_checks import ROOT

TEXT_CHECKS = {
    "stow/kitty/.config/nocturne/kitty/kitty.conf": [
        "include ~/.local/state/nocturne/theme/kitty-colors.conf",
        "font_family JetBrainsMono Nerd Font",
        "window_padding_width 8",
        "background_opacity 0.82",
        "background_blur 20",
        "hide_window_decorations yes",
    ],
    "stow/fish/.config/nocturne/fish/config.fish": [
        "fish_add_path --global $HOME/.local/bin",
        "function fish_greeting",
        "fastfetch --key-padding-left 5",
        "starship init fish | source",
        "direnv hook fish | source",
        "zoxide init fish | source",
        "fzf --fish | source",
        "alias ls='eza --icons --group-directories-first -1'",
        "abbr gd 'git diff'",
    ],
    "stow/niri/.config/nocturne/niri/config.kdl": [
        'include optional=true "~/.local/state/nocturne/theme/niri-colors.kdl"',
        'TERMINAL "kitty"',
        'spawn-sh "KITTY_CONFIG_DIRECTORY=\\"$HOME/.config/nocturne/kitty\\" exec kitty"',
        "draw-border-with-background false",
        "background-effect",
        "blur true",
        'active-color "#EA5367B3"',
        "width 2",
        "shadow {",
        "softness 45",
        "spread 0",
        "offset x=0 y=10",
        'color "#000000B3"',
    ],
    "stow/starship/.config/nocturne/starship/starship.toml": [
        "palette = \"nocturne\"",
        "primary = \"bright-red\"",
    ],
    "stow/fastfetch/.config/nocturne/fastfetch/config.jsonc": [
        "nocturne/fastfetch/ellen-joe.ans",
        '"type": "title"',
    ],
}

RETIRED_TEXT = {
    "stow/fish/.config/nocturne/fish/config.fish": ["caelestia", "sequences.txt", "foot"],
    "stow/niri/.config/nocturne/niri/config.kdl": ["alacritty", "wezterm"],
}


def _validate_btop(errors: list[str]) -> None:
    relative = "stow/btop/.config/nocturne/btop/btop.conf"
    btop = (ROOT / relative).read_text(encoding="utf-8")
    for line in btop.splitlines():
        if line and not line.startswith("#") and not re.fullmatch(r"[a-z_]+ = .+", line):
            errors.append(f"btop config: malformed line {line!r}")
    for needle in (
        'color_theme = "nocturne"',
        "theme_background = false",
        'shown_boxes = "cpu mem net proc gpu0"',
        "save_config_on_exit = false",
    ):
        if needle not in btop:
            errors.append(f"btop config: missing {needle!r}")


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
    for relative, banned in RETIRED_TEXT.items():
        path = ROOT / relative
        if not path.is_file():
            continue
        text = path.read_text(encoding="utf-8").lower()
        for needle in banned:
            if needle in text:
                errors.append(f"{relative}: unexpected retired reference {needle!r}")
    _validate_btop(errors)
