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
    expected_bar = {
        "position": "top", "thickness": 28, "background_opacity": 0.38,
        "border": "outline_variant", "border_width": 0,
        "radius": 0, "radius_top_left": 0, "radius_top_right": 0,
        "radius_bottom_left": 0, "radius_bottom_right": 0,
        "concave_edge_corners": False, "margin_ends": 0, "margin_edge": 0,
        "padding": 16, "widget_spacing": 8,
        "font_family": "Inter", "font_scale": 0.95,
        "start": ["control-center", "active_window", "workspaces"],
        "center": [],
        "end": [
            "tray", "notifications", "clipboard", "network", "bluetooth",
            "volume", "battery", "clock",
        ],
    }
    if noctalia.get("bar", {}).get("default") != expected_bar:
        errors.append("Noctalia config bar defaults do not match the Nocturne top bar")
    expected_widgets = {
        "control-center": {
            "custom_image": "~/.config/nocturne/noctalia/assets/shark.svg",
            "custom_image_colorize": True,
        },
        "active_window": {
            "display": "icon_and_text", "icon_size": 16,
            "max_length": 200, "title_scroll": "on_hover",
        },
        "workspaces": {"style": "minimal", "labels_only_when_occupied": True},
        "clock": {
            "format": "{:%a %d %b %H:%M}",
            "tooltip_format": "{:%A, %B %d, %Y}",
        },
        "network": {"show_label": False},
        "bluetooth": {"show_label": False},
        "volume": {"peek": True},
        "battery": {"peek": True},
        "notifications": {"hide_when_no_unread": True},
    }
    if noctalia.get("widget") != expected_widgets:
        errors.append("Noctalia widget config does not match the Nocturne defaults")
    shark = ROOT / "stow/noctalia/.config/nocturne/noctalia/assets/shark.svg"
    if not shark.is_file():
        errors.append("Noctalia shark logo asset is missing")
    expected_dock = {
        "enabled": True, "background_opacity": 0.5, "radius": 20,
        "reserve_space": False, "auto_hide": False, "smart_auto_hide": True,
        "pinned": [
            "brave-origin", "kitty", "thunar", "obsidian",
            "dev.zed.Zed", "com.obsproject.Studio", "steam", "spotify",
        ],
    }
    if noctalia.get("dock") != expected_dock:
        errors.append("Noctalia dock config does not match the Nocturne default")
    if noctalia.get("shell", {}).get("screen_corners", {}).get("enabled") is not True:
        errors.append("Noctalia config screen corners must be enabled")
    if noctalia.get("lockscreen", {}).get("transition") != ["pixel"]:
        errors.append("Noctalia config lockscreen transition must be pixel")
    wallpaper = noctalia.get("wallpaper", {})
    if wallpaper.get("transition") != ["pixel"] or wallpaper.get("transition_on_startup") is not True:
        errors.append("Noctalia config wallpaper transitions must use pixel on startup")
    if noctalia.get("plugins", {}).get("enabled") != ["noctalia/mpvpaper"]:
        errors.append("Noctalia config must enable noctalia/mpvpaper")
    plugin = noctalia.get("plugin_settings", {}).get("noctalia/mpvpaper", {})
    if plugin.get("video_directory") != "~/Pictures/Wallpapers":
        errors.append("Noctalia mpvpaper plugin video_directory mismatch")
    if plugin.get("auto_pause") != "off":
        errors.append("Noctalia mpvpaper auto_pause must be off for focus control")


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
