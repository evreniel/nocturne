"""Noctalia palette validation for Nocturne."""

from __future__ import annotations

import json

from theme_token_checks import (
    ANSI_COLORS, ANSI_CONTRAST_KEYS, CONTRAST_PAIRS, HEX_RE, PROFILES, ROOT,
    TERMINAL_KEYS, UI_KEYS, VARIANTS, contrast,
)


def _check_color(
    label: str, name: str, value: object, expected: str | None, errors: list[str]
) -> None:
    if not isinstance(value, str) or not HEX_RE.fullmatch(value):
        errors.append(f"{label}: {name} is not a six digit hex color")
    elif expected is not None and value.upper() != expected:
        errors.append(f"{label}: {name} is {value}, token file has {expected}")


def _validate_terminal(
    label: str, terminal: object, tokens: dict[str, str], errors: list[str]
) -> None:
    expected_keys = set(TERMINAL_KEYS) | {"normal", "bright"}
    if not isinstance(terminal, dict) or set(terminal) != expected_keys:
        errors.append(f"{label}: terminal keys do not match the schema")
        return
    for key, token in TERMINAL_KEYS.items():
        _check_color(label, f"terminal.{key}", terminal[key], tokens.get(token), errors)
    for group, prefix in (("normal", "ansi_"), ("bright", "bright_")):
        colors = terminal[group]
        if not isinstance(colors, dict) or set(colors) != set(ANSI_COLORS):
            errors.append(f"{label}: terminal.{group} is missing ANSI colors")
            continue
        for color in ANSI_COLORS:
            _check_color(
                label,
                f"terminal.{group}.{color}",
                colors[color],
                tokens.get(f"{prefix}{color}"),
                errors,
            )


def _validate_contrast(
    label: str, variant: str, tokens: dict[str, str], errors: list[str]
) -> None:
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


def validate_palette(
    profile: str, tokens_by_variant: dict[str, dict[str, str]], errors: list[str]
) -> None:
    path = ROOT / "stow/noctalia/.config/nocturne/noctalia/palettes" / f"{PROFILES[profile]}.json"
    if not path.is_file():
        errors.append(f"missing Noctalia palette: {path.relative_to(ROOT)}")
        return
    label = str(path.relative_to(ROOT))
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
            _check_color(label, key, palette_variant[key], tokens.get(key), errors)
        _validate_terminal(label, palette_variant["terminal"], tokens, errors)
        _validate_contrast(label, variant, tokens, errors)
