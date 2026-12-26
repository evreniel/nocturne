"""Validate terminal formats produced by the Nocturne theme renderers."""

from __future__ import annotations

import re
import tomllib
from pathlib import Path

from theme_check_common import expect, fail

COLORS = ("black", "red", "green", "yellow", "blue", "magenta", "cyan", "white")


def check_alacritty(
    label: str, path: Path, tokens: dict[str, str], errors: list[str]
) -> None:
    colors = tomllib.loads(path.read_text(encoding="utf-8"))["colors"]
    expected = {
        "primary": {
            "background": tokens["term_background"],
            "foreground": tokens["term_foreground"],
        },
        "cursor": {"text": tokens["term_cursor_text"], "cursor": tokens["term_cursor"]},
        "vi_mode_cursor": {"text": tokens["on_primary"], "cursor": tokens["primary"]},
        "selection": {
            "text": tokens["term_selection_fg"],
            "background": tokens["term_selection_bg"],
        },
        "normal": {color: tokens[f"ansi_{color}"] for color in COLORS},
        "bright": {color: tokens[f"bright_{color}"] for color in COLORS},
    }
    if colors != expected:
        fail(errors, label, "parsed colors do not match the theme tokens")


def check_kitty(label: str, text: str, tokens: dict[str, str], errors: list[str]) -> None:
    values = {}
    for line in text.splitlines():
        if line and not line.startswith("#"):
            key, _, value = line.partition(" ")
            values[key] = value.strip('"')
    expected = {
        "background": tokens["term_background"],
        "foreground": tokens["term_foreground"],
        "cursor": tokens["term_cursor"],
        "cursor_text_color": tokens["term_cursor_text"],
        "selection_background": tokens["term_selection_bg"],
        "selection_foreground": tokens["term_selection_fg"],
        "active_border_color": tokens["primary"],
        "inactive_border_color": tokens["outline_variant"],
        "url_color": tokens["tertiary"],
        "tab_active_background": tokens["surface_container"],
        "tab_active_foreground": tokens["on_surface"],
        "tab_inactive_background": tokens["surface"],
        "tab_inactive_foreground": tokens["on_surface_variant"],
    }
    for index, color in enumerate(COLORS):
        expected[f"color{index}"] = tokens[f"ansi_{color}"]
        expected[f"color{index + 8}"] = tokens[f"bright_{color}"]
    if values != expected:
        fail(errors, label, "kitty color values do not match the theme tokens")


def check_ghostty(label: str, text: str, tokens: dict[str, str], errors: list[str]) -> None:
    for line in (
        f"background = {tokens['term_background']}",
        f"foreground = {tokens['term_foreground']}",
        f"cursor-color = {tokens['term_cursor']}",
        f"cursor-text = {tokens['term_cursor_text']}",
        f"selection-background = {tokens['term_selection_bg']}",
        f"selection-foreground = {tokens['term_selection_fg']}",
    ):
        expect(errors, label, text, line)
    for index, color in enumerate(COLORS):
        expect(errors, label, text, f"palette = {index}={tokens[f'ansi_{color}']}")
        expect(errors, label, text, f"palette = {index + 8}={tokens[f'bright_{color}']}")


def check_foot(label: str, text: str, tokens: dict[str, str], errors: list[str]) -> None:
    sections: dict[str, dict[str, str]] = {}
    current = ""
    for line in text.splitlines():
        if line.startswith("["):
            current = line.strip("[]")
            sections[current] = {}
        elif "=" in line and not line.startswith("#"):
            key, value = line.split("=", 1)
            sections.setdefault(current, {})[key] = value
    for section in ("colors-dark", "colors-light"):
        checks = {
            "foreground": tokens["term_foreground"][1:],
            "background": tokens["term_background"][1:],
            "cursor": f"{tokens['term_cursor_text'][1:]} {tokens['term_cursor'][1:]}",
            "selection-foreground": tokens["term_selection_fg"][1:],
            "selection-background": tokens["term_selection_bg"][1:],
        }
        for index, color in enumerate(COLORS):
            checks[f"regular{index}"] = tokens[f"ansi_{color}"][1:]
            checks[f"bright{index}"] = tokens[f"bright_{color}"][1:]
        if sections.get(section, {}) != checks:
            fail(errors, label, f"[{section}] values do not match the theme tokens")


def check_wezterm(label: str, text: str, tokens: dict[str, str], errors: list[str]) -> None:
    for key, token in (
        ("foreground", "term_foreground"),
        ("background", "term_background"),
        ("cursor_bg", "term_cursor"),
        ("cursor_fg", "term_cursor_text"),
        ("cursor_border", "term_cursor"),
        ("selection_bg", "term_selection_bg"),
        ("selection_fg", "term_selection_fg"),
    ):
        expect(errors, label, text, f'{key} = "{tokens[token]}"')
    expected = {
        tokens[key]
        for key in (
            "term_background", "term_foreground", "term_cursor", "term_cursor_text",
            "term_selection_bg", "term_selection_fg",
        )
    }
    expected |= {tokens[f"ansi_{color}"] for color in COLORS}
    expected |= {tokens[f"bright_{color}"] for color in COLORS}
    if set(re.findall(r"#[0-9A-F]{6}", text)) != expected:
        fail(errors, label, "wezterm colors do not match the theme tokens")
