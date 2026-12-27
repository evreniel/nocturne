"""Validate terminal formats produced by the Nocturne theme renderer."""

from __future__ import annotations

import re
import shutil
import subprocess
from pathlib import Path

from theme_check_common import fail

COLORS = ("black", "red", "green", "yellow", "blue", "magenta", "cyan", "white")
HEX_RE = re.compile(r"#[0-9A-Fa-f]{6}")


def check_kitty(label: str, text: str, tokens: dict[str, str], errors: list[str]) -> None:
    values = {}
    for line in text.splitlines():
        if line and not line.startswith("#"):
            key, sep, value = line.partition(" ")
            if not sep or not HEX_RE.fullmatch(value):
                fail(errors, label, f"malformed kitty option line {line!r}")
                continue
            values[key] = value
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
        "active_tab_background": tokens["surface_container"],
        "active_tab_foreground": tokens["on_surface"],
        "inactive_tab_background": tokens["surface"],
        "inactive_tab_foreground": tokens["on_surface_variant"],
    }
    for index, color in enumerate(COLORS):
        expected[f"color{index}"] = tokens[f"ansi_{color}"]
        expected[f"color{index + 8}"] = tokens[f"bright_{color}"]
    if values != expected:
        fail(errors, label, "kitty color values do not match the theme tokens")


def check_kitty_parse(
    label: str, config_path: Path, env: dict[str, str], errors: list[str]
) -> None:
    if shutil.which("kitty") is None:
        return
    script = (
        "import sys\n"
        "from kitty.config import load_config\n"
        "load_config(sys.argv[1])\n"
    )
    result = subprocess.run(
        ["kitty", "+runpy", script, str(config_path)],
        capture_output=True, text=True, env=env, timeout=60,
    )
    combined = f"{result.stdout}\n{result.stderr}"
    if result.returncode != 0:
        detail = combined.strip().splitlines()[-1:]
        fail(errors, label, f"kitty failed: {' '.join(detail)}")
    elif "Ignoring unknown config key" in combined:
        fail(errors, label, "kitty ignored unknown config keys")
