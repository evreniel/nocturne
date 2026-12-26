"""Theme token loading and contrast checks for Nocturne."""

from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
HEX_RE = re.compile(r"^#[0-9A-F]{6}$")
PROFILES = {
    "nocturne-crimson": "NocturneCrimson",
    "nocturne-monochrome": "NocturneMonochrome",
}
VARIANTS = ("dark", "light")
UI_KEYS = (
    "primary", "on_primary", "secondary", "on_secondary", "tertiary",
    "on_tertiary", "error", "on_error", "surface", "on_surface",
    "surface_container", "on_surface_variant", "outline_variant", "hover",
    "on_hover", "shadow",
)
ANSI_COLORS = (
    "black", "red", "green", "yellow", "blue", "magenta", "cyan", "white",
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
    ("primary", "on_primary"), ("secondary", "on_secondary"),
    ("tertiary", "on_tertiary"), ("error", "on_error"),
    ("surface", "on_surface"), ("surface_container", "on_surface_variant"),
    ("hover", "on_hover"), ("surface", "primary"),
    ("surface_container", "primary"), ("hover", "primary"),
    ("surface", "error"), ("term_selection_bg", "term_selection_fg"),
    ("term_cursor", "term_cursor_text"),
)
ANSI_CONTRAST_KEYS = (
    "ansi_red", "ansi_green", "ansi_yellow", "ansi_blue", "ansi_magenta",
    "ansi_cyan", "bright_black", "bright_red", "bright_green",
    "bright_yellow", "bright_blue", "bright_magenta", "bright_cyan",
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
    path = ROOT / "data/themes" / profile / f"{variant}.theme"
    tokens: dict[str, str] = {}
    if not path.is_file():
        errors.append(f"missing token file: {path.relative_to(ROOT)}")
        return tokens
    label = path.relative_to(ROOT)
    for number, raw in enumerate(path.read_text(encoding="utf-8").splitlines(), start=1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if "=" not in line:
            errors.append(f"{label}:{number}: expected key=value")
            continue
        key, value = (part.strip() for part in line.split("=", 1))
        if not HEX_RE.fullmatch(value):
            errors.append(f"{label}:{number}: invalid color {value!r}")
        if key in tokens:
            errors.append(f"{label}:{number}: duplicate token {key}")
        tokens[key] = value.upper()
    return tokens


def required_tokens() -> set[str]:
    return (
        set(UI_KEYS)
        | set(TERMINAL_KEYS.values())
        | {f"ansi_{color}" for color in ANSI_COLORS}
        | {f"bright_{color}" for color in ANSI_COLORS}
    )
