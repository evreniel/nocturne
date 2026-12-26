"""TOML config validation for Nocturne components."""

from __future__ import annotations

import tomllib

from theme_token_checks import ROOT

HELIX_PALETTE = {
    "surface": "surface", "on_surface": "on_surface",
    "surface_container": "surface_container", "on_surface_variant": "on_surface_variant",
    "primary": "primary", "on_primary": "on_primary", "secondary": "secondary",
    "on_secondary": "on_secondary", "tertiary": "tertiary", "on_tertiary": "on_tertiary",
    "error": "error", "selection_bg": "term_selection_bg",
    "selection_fg": "term_selection_fg", "ansi_red": "ansi_red",
    "ansi_green": "ansi_green", "ansi_yellow": "ansi_yellow",
    "ansi_blue": "ansi_blue", "ansi_magenta": "ansi_magenta", "ansi_cyan": "ansi_cyan",
}
HELIX_MODIFIERS = {
    "bold", "italic", "underline", "underlined", "dim", "inverted", "blink", "rapid_blink",
    "slow_blink", "crossed_out", "reversed", "hidden",
}


def _load_toml(relative: str, errors: list[str]) -> dict:
    try:
        return tomllib.loads((ROOT / relative).read_text(encoding="utf-8"))
    except (OSError, tomllib.TOMLDecodeError) as exc:
        errors.append(f"{relative}: invalid TOML: {exc}")
        return {}


def _check_style_refs(label: str, value: object, palette: dict, errors: list[str]) -> None:
    if isinstance(value, str):
        if value not in palette and value not in HELIX_MODIFIERS:
            errors.append(f"{label}: unknown theme reference {value!r}")
    elif isinstance(value, dict):
        for item in value.values():
            _check_style_refs(label, item, palette, errors)
    elif isinstance(value, list):
        for item in value:
            _check_style_refs(label, item, palette, errors)


def _validate_base_toml(dark: dict[str, str], errors: list[str]) -> None:
    noctalia = _load_toml("stow/noctalia/.config/nocturne/noctalia/config.toml", errors)
    expected_theme = {
        "mode": "dark", "shell_mode": "follow", "source": "custom",
        "custom_palette": "NocturneCrimson", "terminal_colors": "palette",
        "sync_color_scheme": True,
    }
    if noctalia.get("theme") != expected_theme:
        errors.append("Noctalia config theme table does not match the Nocturne default")
    alacritty = _load_toml("stow/alacritty/.config/nocturne/alacritty/alacritty.toml", errors)
    if alacritty.get("general", {}).get("import") != [
        "~/.local/state/nocturne/theme/alacritty.toml"
    ]:
        errors.append("Alacritty config does not import the generated theme file")


def _validate_starship(dark: dict[str, str], errors: list[str]) -> None:
    starship = _load_toml("stow/starship/.config/nocturne/starship/starship.toml", errors)
    if starship.get("palette") != "nocturne":
        errors.append("starship config: palette must be nocturne")
    colors = starship.get("palettes", {}).get("nocturne", {})
    for key, token in (
        ("primary", "primary"), ("secondary", "secondary"),
        ("tertiary", "tertiary"), ("error", "error"), ("surface", "surface"),
        ("surface_container", "surface_container"),
        ("on_surface", "on_surface"), ("on_surface_variant", "on_surface_variant"),
    ):
        if str(colors.get(key, "")).upper() != dark[token]:
            errors.append(f"starship palette: {key} must match {token}")
    if "repo_root_style" not in starship.get("directory", {}):
        errors.append("starship config: directory.repo_root_style is required")


def _validate_helix(dark: dict[str, str], errors: list[str]) -> None:
    helix = _load_toml("stow/helix/.config/nocturne/helix/config.toml", errors)
    if helix.get("theme") != "nocturne":
        errors.append("helix config: theme must be nocturne")
    editor = helix.get("editor", {})
    if editor.get("line-number") != "relative" or editor.get("bufferline") != "multiple":
        errors.append("helix config: expected relative line numbers and multiple buffers")
    if editor.get("cursor-shape") != {
        "normal": "block", "insert": "bar", "select": "underline"
    }:
        errors.append("helix config: unexpected cursor-shape settings")
    theme = _load_toml("stow/helix/.config/nocturne/helix/themes/nocturne.toml", errors)
    palette = theme.get("palette", {})
    for name, token in HELIX_PALETTE.items():
        if str(palette.get(name, "")).upper() != dark[token]:
            errors.append(f"helix theme: palette {name} must match {token}")
    for key, value in theme.items():
        if key != "palette":
            _check_style_refs(f"helix theme: {key}", value, palette, errors)


def validate_toml_configs(dark: dict[str, str], errors: list[str]) -> None:
    _validate_base_toml(dark, errors)
    _validate_starship(dark, errors)
    _validate_helix(dark, errors)
