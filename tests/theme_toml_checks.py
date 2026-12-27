"""TOML config validation for Nocturne components."""

from __future__ import annotations

import tomllib

from theme_token_checks import ROOT


def _load_toml(relative: str, errors: list[str]) -> dict:
    try:
        return tomllib.loads((ROOT / relative).read_text(encoding="utf-8"))
    except (OSError, tomllib.TOMLDecodeError) as exc:
        errors.append(f"{relative}: invalid TOML: {exc}")
        return {}


def _validate_base_toml(dark: dict[str, str], errors: list[str]) -> None:
    noctalia = _load_toml("stow/noctalia/.config/nocturne/noctalia/config.toml", errors)
    expected_theme = {
        "mode": "dark", "shell_mode": "follow", "source": "custom",
        "custom_palette": "NocturneCrimson", "terminal_colors": "palette",
        "sync_color_scheme": True,
    }
    if noctalia.get("theme") != expected_theme:
        errors.append("Noctalia config theme table does not match the Nocturne default")


ANSI_NAMES = {
    "black", "red", "green", "yellow", "blue", "purple", "magenta", "cyan", "white",
    "bright-black", "bright-red", "bright-green", "bright-yellow", "bright-blue",
    "bright-purple", "bright-magenta", "bright-cyan", "bright-white",
}
STARSHIP_PALETTE = {
    "primary": "bright-red",
    "secondary": "blue",
    "tertiary": "cyan",
    "error": "red",
    "on_surface": "white",
    "on_surface_variant": "bright-black",
    "surface": "black",
    "surface_container": "bright-black",
}


def _validate_starship(dark: dict[str, str], errors: list[str]) -> None:
    starship = _load_toml("stow/starship/.config/nocturne/starship/starship.toml", errors)
    if starship.get("palette") != "nocturne":
        errors.append("starship config: palette must be nocturne")
    colors = starship.get("palettes", {}).get("nocturne", {})
    if colors != STARSHIP_PALETTE:
        errors.append("starship palette: must use the expected ANSI color names")
    for key, value in colors.items():
        if not isinstance(value, str) or value not in ANSI_NAMES:
            errors.append(f"starship palette: {key} must be a named ANSI color")
    if "repo_root_style" not in starship.get("directory", {}):
        errors.append("starship config: directory.repo_root_style is required")


def validate_toml_configs(dark: dict[str, str], errors: list[str]) -> None:
    _validate_base_toml(dark, errors)
    _validate_starship(dark, errors)
