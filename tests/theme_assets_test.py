#!/usr/bin/env python3
"""Validate Nocturne theme tokens, Noctalia palettes, and shipped configs."""

from __future__ import annotations

import json
import re
import sys
import tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
HEX_RE = re.compile(r"^#[0-9A-F]{6}$")

PROFILES = {
    "nocturne-crimson": "NocturneCrimson",
    "nocturne-monochrome": "NocturneMonochrome",
}
VARIANTS = ("dark", "light")
UI_KEYS = (
    "primary",
    "on_primary",
    "secondary",
    "on_secondary",
    "tertiary",
    "on_tertiary",
    "error",
    "on_error",
    "surface",
    "on_surface",
    "surface_container",
    "on_surface_variant",
    "outline_variant",
    "hover",
    "on_hover",
    "shadow",
)
ANSI_COLORS = (
    "black",
    "red",
    "green",
    "yellow",
    "blue",
    "magenta",
    "cyan",
    "white",
)
TERMINAL_KEYS = {
    "background": "term_background",
    "foreground": "term_foreground",
    "cursor": "term_cursor",
    "cursor_text": "term_cursor_text",
    "selection_bg": "term_selection_bg",
    "selection_fg": "term_selection_fg",
}
CONTRAST_PAIRS = (
    ("primary", "on_primary"),
    ("secondary", "on_secondary"),
    ("tertiary", "on_tertiary"),
    ("error", "on_error"),
    ("surface", "on_surface"),
    ("surface_container", "on_surface_variant"),
    ("hover", "on_hover"),
    ("surface", "primary"),
    ("surface_container", "primary"),
    ("hover", "primary"),
    ("surface", "error"),
    ("term_selection_bg", "term_selection_fg"),
    ("term_cursor", "term_cursor_text"),
)
ANSI_CONTRAST_KEYS = (
    "ansi_red",
    "ansi_green",
    "ansi_yellow",
    "ansi_blue",
    "ansi_magenta",
    "ansi_cyan",
    "bright_black",
    "bright_red",
    "bright_green",
    "bright_yellow",
    "bright_blue",
    "bright_magenta",
    "bright_cyan",
)


def luminance(color: str) -> float:
    channels = [int(color[index : index + 2], 16) / 255 for index in (1, 3, 5)]

    def linear(value: float) -> float:
        if value <= 0.04045:
            return value / 12.92
        return ((value + 0.055) / 1.055) ** 2.4

    red, green, blue = (linear(value) for value in channels)
    return 0.2126 * red + 0.7152 * green + 0.0722 * blue


def contrast(first: str, second: str) -> float:
    high, low = sorted((luminance(first), luminance(second)), reverse=True)
    return (high + 0.05) / (low + 0.05)


def load_tokens(profile: str, variant: str, errors: list[str]) -> dict[str, str]:
    path = ROOT / "themes" / profile / f"{variant}.theme"
    tokens: dict[str, str] = {}
    if not path.is_file():
        errors.append(f"missing token file: {path.relative_to(ROOT)}")
        return tokens
    for number, raw in enumerate(path.read_text(encoding="utf-8").splitlines(), start=1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if "=" not in line:
            errors.append(f"{path.relative_to(ROOT)}:{number}: expected key=value")
            continue
        key, value = (part.strip() for part in line.split("=", 1))
        if not HEX_RE.fullmatch(value):
            errors.append(f"{path.relative_to(ROOT)}:{number}: invalid color {value!r}")
        if key in tokens:
            errors.append(f"{path.relative_to(ROOT)}:{number}: duplicate token {key}")
        tokens[key] = value.upper()
    return tokens


def validate_palette(
    profile: str, tokens_by_variant: dict[str, dict[str, str]], errors: list[str]
) -> None:
    path = ROOT / "noctalia/.config/noctalia/palettes" / f"{PROFILES[profile]}.json"
    if not path.is_file():
        errors.append(f"missing Noctalia palette: {path.relative_to(ROOT)}")
        return
    label = path.relative_to(ROOT)
    try:
        palette = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        errors.append(f"{label}: invalid JSON: {exc}")
        return
    if not isinstance(palette, dict):
        errors.append(f"{label}: top level must be a JSON object")
        return

    if palette.get("version") != 2:
        errors.append(f"{label}: version must be 2")
    if palette.get("base") != "Nocturne":
        errors.append(f"{label}: base must be Nocturne")
    if set(palette) != {"version", "base", "dark", "light"}:
        errors.append(f"{label}: unexpected top-level keys {sorted(palette)}")

    for variant in VARIANTS:
        tokens = tokens_by_variant[variant]
        palette_variant = palette.get(variant)
        if not isinstance(palette_variant, dict):
            errors.append(f"{label}: missing {variant} variant")
            continue
        expected_keys = set(UI_KEYS) | {"terminal"}
        if set(palette_variant) != expected_keys:
            errors.append(f"{label}: {variant} keys do not match the palette schema")
            continue

        for key in UI_KEYS:
            palette_value = palette_variant[key]
            token_value = tokens.get(key)
            if not isinstance(palette_value, str) or not HEX_RE.fullmatch(palette_value):
                errors.append(f"{label}: {key} is not a six digit hex color")
            elif palette_value.upper() != token_value:
                errors.append(
                    f"{label}: {key} is {palette_value}, token file has {token_value}"
                )

        terminal = palette_variant["terminal"]
        expected_terminal = set(TERMINAL_KEYS) | {"normal", "bright"}
        if not isinstance(terminal, dict) or set(terminal) != expected_terminal:
            errors.append(f"{label}: {variant} terminal keys do not match the schema")
            continue
        for palette_key, token_suffix in TERMINAL_KEYS.items():
            value = terminal[palette_key]
            token_value = tokens.get(token_suffix)
            if not isinstance(value, str) or not HEX_RE.fullmatch(value):
                errors.append(f"{label}: terminal.{palette_key} is not a six digit hex color")
            elif value.upper() != token_value:
                errors.append(
                    f"{label}: terminal.{palette_key} is {value}, token file has {token_value}"
                )

        for group, token_prefix in (("normal", "ansi_"), ("bright", "bright_")):
            colors = terminal[group]
            if not isinstance(colors, dict) or set(colors) != set(ANSI_COLORS):
                errors.append(f"{label}: terminal.{group} is missing ANSI colors")
                continue
            for color in ANSI_COLORS:
                value = colors[color]
                token_value = tokens.get(f"{token_prefix}{color}")
                if not isinstance(value, str) or not HEX_RE.fullmatch(value):
                    errors.append(
                        f"{label}: terminal.{group}.{color} is not a six digit hex color"
                    )
                elif value.upper() != token_value:
                    errors.append(
                        f"{label}: terminal.{group}.{color} is {value}, token file has {token_value}"
                    )

        for first, second in CONTRAST_PAIRS:
            if first not in tokens or second not in tokens:
                errors.append(f"{label}: missing contrast tokens {first}/{second}")
                continue
            ratio = contrast(tokens[first], tokens[second])
            if ratio < 4.5:
                errors.append(
                    f"{label}: {variant} {first}/{second} contrast {ratio:.2f} is below 4.5"
                )
        for key in ANSI_CONTRAST_KEYS:
            if key not in tokens:
                errors.append(f"{label}: missing contrast token {key}")
                continue
            ratio = contrast(tokens[key], tokens["term_background"])
            if ratio < 4.5:
                errors.append(
                    f"{label}: {variant} {key} on term_background contrast "
                    f"{ratio:.2f} is below 4.5"
                )


def validate_configs(errors: list[str]) -> None:
    noctalia_path = ROOT / "noctalia/.config/noctalia/config.toml"
    alacritty_path = ROOT / "alacritty/.config/alacritty/alacritty.toml"
    noctalia = tomllib.loads(noctalia_path.read_text(encoding="utf-8"))
    alacritty = tomllib.loads(alacritty_path.read_text(encoding="utf-8"))

    theme = noctalia.get("theme", {})
    expected_theme = {
        "mode": "dark",
        "shell_mode": "follow",
        "source": "custom",
        "custom_palette": "NocturneCrimson",
        "terminal_colors": "palette",
        "sync_color_scheme": True,
    }
    if theme != expected_theme:
        errors.append("Noctalia config theme table does not match the Nocturne default")

    imports = alacritty.get("general", {}).get("import", [])
    if imports != ["~/.local/state/nocturne/theme/alacritty.toml"]:
        errors.append("Alacritty config does not import the generated theme file")


def main() -> int:
    errors: list[str] = []
    required = (
        set(UI_KEYS)
        | set(TERMINAL_KEYS.values())
        | {f"ansi_{color}" for color in ANSI_COLORS}
        | {f"bright_{color}" for color in ANSI_COLORS}
    )

    for profile in PROFILES:
        tokens_by_variant: dict[str, dict[str, str]] = {}
        for variant in VARIANTS:
            tokens = load_tokens(profile, variant, errors)
            tokens_by_variant[variant] = tokens
            missing = sorted(required - set(tokens))
            extra = sorted(set(tokens) - required)
            if missing:
                errors.append(f"themes/{profile}/{variant}.theme: missing {', '.join(missing)}")
            if extra:
                errors.append(f"themes/{profile}/{variant}.theme: unexpected {', '.join(extra)}")
        validate_palette(profile, tokens_by_variant, errors)

    validate_configs(errors)

    for path in (ROOT / "themes", ROOT / "noctalia", ROOT / "alacritty"):
        for file in sorted(path.rglob("*")):
            if not file.is_file():
                continue
            text = file.read_text(encoding="utf-8")
            if "\u2014" in text:
                errors.append(f"{file.relative_to(ROOT)}: contains an em dash")
            if any(ord(char) > 0x1F000 for char in text):
                errors.append(f"{file.relative_to(ROOT)}: contains an emoji")

    if errors:
        for error in errors:
            print(f"FAIL: {error}", file=sys.stderr)
        return 1
    print(f"theme assets valid: {len(PROFILES)} profiles, {len(PROFILES) * len(VARIANTS)} variants")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
