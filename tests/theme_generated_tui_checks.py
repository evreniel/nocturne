"""Generated btop theme and htop configuration checks."""

from __future__ import annotations

import re

HEX_RE = re.compile(r"^#[0-9A-Fa-f]{6}$")
BTOP_RE = re.compile(r'^theme\[([a-z_]+)\]="(#[0-9A-Fa-f]{6})"$')

BTOP_TOKENS = {
    "main_bg": "surface",
    "main_fg": "on_surface",
    "title": "on_surface",
    "hi_fg": "primary",
    "selected_bg": "term_selection_bg",
    "selected_fg": "term_selection_fg",
    "inactive_fg": "ansi_white",
    "graph_text": "on_surface",
    "meter_bg": "surface_container",
    "proc_misc": "ansi_white",
    "cpu_box": "primary",
    "mem_box": "primary",
    "net_box": "primary",
    "proc_box": "primary",
    "div_line": "outline_variant",
    "temp_start": "ansi_green",
    "temp_mid": "ansi_yellow",
    "temp_end": "error",
    "cpu_start": "ansi_red",
    "cpu_mid": "primary",
    "cpu_end": "bright_red",
    "free_start": "ansi_green",
    "free_mid": "bright_green",
    "free_end": "bright_green",
    "cached_start": "ansi_magenta",
    "cached_mid": "bright_magenta",
    "cached_end": "ansi_yellow",
    "available_start": "ansi_yellow",
    "available_mid": "bright_yellow",
    "available_end": "on_surface",
    "used_start": "primary",
    "used_mid": "ansi_red",
    "used_end": "bright_red",
    "download_start": "ansi_green",
    "download_mid": "bright_green",
    "download_end": "ansi_yellow",
    "upload_start": "ansi_magenta",
    "upload_mid": "bright_magenta",
    "upload_end": "primary",
    "process_start": "ansi_yellow",
    "process_mid": "primary",
    "process_end": "ansi_red",
    "proc_pause_bg": "term_selection_bg",
    "proc_follow_bg": "hover",
    "proc_banner_bg": "surface_container",
    "proc_banner_fg": "on_surface",
    "followed_bg": "hover",
    "followed_fg": "on_hover",
}

HTOP_COLORS = {
    "color_background": "surface",
    "color_text": "on_surface",
    "color_highlight": "primary",
    "color_selected": "term_selection_bg",
    "color_cpu_low": "ansi_green",
    "color_cpu_med": "ansi_yellow",
    "color_cpu_high": "ansi_red",
    "color_mem_used": "primary",
    "color_mem_buffers": "ansi_magenta",
    "color_mem_cache": "ansi_yellow",
    "color_mem_available": "ansi_green",
    "color_process_normal": "on_surface",
    "color_process_running": "primary",
    "color_process_sleeping": "ansi_white",
    "color_process_zombie": "error",
    "color_process_stopped": "ansi_yellow",
    "color_header": "ansi_white",
    "color_border": "outline_variant",
    "color_separator": "surface_container",
    "color_function_key": "primary",
    "color_function_desc": "on_surface",
    "color_tree_line": "outline_variant",
    "color_tree_collapsed": "primary",
    "color_tree_expanded": "ansi_yellow",
    "color_load_low": "ansi_green",
    "color_load_med": "ansi_yellow",
    "color_load_high": "error",
    "color_priority_high": "error",
    "color_priority_normal": "on_surface",
    "color_priority_low": "ansi_white",
    "color_swap_used": "ansi_magenta",
    "color_swap_cache": "ansi_yellow",
    "color_temp_cool": "ansi_green",
    "color_temp_warm": "ansi_yellow",
    "color_temp_hot": "error",
}

def check_btop_theme(
    label: str, text: str, tokens: dict[str, str], errors: list[str]
) -> None:
    values = {}
    for line in text.splitlines():
        if not line or line.startswith("#"):
            continue
        match = BTOP_RE.fullmatch(line)
        if not match:
            errors.append(f"{label}: malformed line {line!r}")
            continue
        values[match.group(1)] = match.group(2)
    expected = {key: tokens[token] for key, token in BTOP_TOKENS.items()}
    if values != expected:
        errors.append(f"{label}: btop colors do not match the theme tokens")


def check_htoprc(
    label: str, text: str, tokens: dict[str, str], errors: list[str]
) -> None:
    values = {}
    for line in text.splitlines():
        if not line or line.startswith("#"):
            continue
        key, sep, value = line.partition("=")
        if not sep:
            errors.append(f"{label}: malformed line {line!r}")
            continue
        values[key] = value
    if values.get("color_scheme") != "6":
        errors.append(f"{label}: color_scheme must be 6")
    for key in ("fields", "sort_key", "header_margin", "hide_kernel_threads"):
        if key not in values:
            errors.append(f"{label}: missing layout field {key}")
    for key, token in HTOP_COLORS.items():
        if not HEX_RE.fullmatch(values.get(key, "")):
            errors.append(f"{label}: invalid color for {key}")
        elif values[key] != tokens[token]:
            errors.append(f"{label}: {key} must match {token}")
