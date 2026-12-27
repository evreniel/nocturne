"""Semantic checks for shipped JSON and JSONC Nocturne component configs."""

from __future__ import annotations

from theme_json_common import JSON_FILES, check_hex_values, load_docs


def _check_zed(docs: dict[str, object], errors: list[str]) -> None:
    settings = docs.get("zed_settings")
    expected = {
        "mode": "system",
        "light": "Nocturne Crimson",
        "dark": "Nocturne Crimson",
    }
    if isinstance(settings, dict) and settings.get("theme") != expected:
        errors.append("zed settings: theme must select Nocturne Crimson")
    theme = docs.get("zed_theme")
    if isinstance(theme, dict):
        label = JSON_FILES["zed_theme"][0]
        themes = theme.get("themes")
        if theme.get("name") != "Nocturne Crimson":
            errors.append(f"{label}: expected Nocturne Crimson theme object")
        elif not isinstance(themes, list) or len(themes) != 1:
            errors.append(f"{label}: expected one theme entry")
        elif not isinstance(themes[0], dict) or themes[0].get("appearance") != "dark":
            errors.append(f"{label}: theme entry must be a dark appearance")
        elif not isinstance(themes[0].get("style"), dict):
            errors.append(f"{label}: theme entry is missing style colors")
    keymap = docs.get("zed_keymap")
    commands = {
        value
        for entry in keymap
        if isinstance(entry, dict)
        for value in entry.get("bindings", {}).values()
    } if isinstance(keymap, list) else set()
    if "theme_selector::Toggle" not in commands:
        errors.append("zed keymap: missing theme_selector::Toggle binding")


def _check_fastfetch(docs: dict[str, object], dark: dict[str, str], errors: list[str]) -> None:
    config = docs.get("fastfetch")
    if not isinstance(config, dict):
        return
    modules = config.get("modules", [])
    types = {item.get("type") for item in modules if isinstance(item, dict)}
    if not {"title", "colors"} <= types:
        errors.append("fastfetch config: expected title and colors modules")
    colors = config.get("display", {}).get("color", {})
    if colors.get("keys") != dark["primary"]:
        errors.append("fastfetch config: key color must match primary")


def validate_json_configs(dark: dict[str, str], errors: list[str]) -> None:
    docs = load_docs(errors)
    for name, (relative, _) in JSON_FILES.items():
        if name in docs:
            check_hex_values(relative, docs[name], errors)
    _check_zed(docs, errors)
    _check_fastfetch(docs, dark, errors)
