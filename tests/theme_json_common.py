"""JSON and JSONC loading helpers for Nocturne config validation."""

from __future__ import annotations

import json
import re

from theme_token_checks import ROOT

HEX_VALUE_RE = re.compile(r"^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$")
JSON_FILES = {
    "zed_settings": ("stow/zed/.config/nocturne/zed/settings.json", False),
    "zed_keymap": ("stow/zed/.config/nocturne/zed/keymap.json", False),
    "zed_theme": ("stow/zed/.config/nocturne/zed/themes/nocturne-crimson.json", False),
    "fastfetch": ("stow/fastfetch/.config/nocturne/fastfetch/config.jsonc", True),
}


def strip_jsonc(text: str) -> str:
    out: list[str] = []
    index = 0
    in_string = False
    escaped = False
    while index < len(text):
        char = text[index]
        if in_string:
            out.append(char)
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                in_string = False
            index += 1
            continue
        if char == '"':
            in_string = True
            out.append(char)
            index += 1
            continue
        if text.startswith("//", index):
            end = text.find("\n", index)
            index = len(text) if end < 0 else end
            continue
        if text.startswith("/*", index):
            end = text.find("*/", index + 2)
            index = len(text) if end < 0 else end + 2
            continue
        out.append(char)
        index += 1
    return re.sub(r",\s*([}\]])", r"\1", "".join(out))


def load_docs(errors: list[str]) -> dict[str, object]:
    docs: dict[str, object] = {}
    for name, (relative, is_jsonc) in JSON_FILES.items():
        path = ROOT / relative
        try:
            text = path.read_text(encoding="utf-8")
            docs[name] = json.loads(strip_jsonc(text) if is_jsonc else text)
        except (OSError, json.JSONDecodeError) as exc:
            errors.append(f"{relative}: invalid JSON: {exc}")
    return docs


def check_hex_values(label: str, value: object, errors: list[str]) -> None:
    if isinstance(value, str):
        if value.startswith("#") and not HEX_VALUE_RE.fullmatch(value):
            errors.append(f"{label}: invalid hex color {value!r}")
    elif isinstance(value, dict):
        for item in value.values():
            check_hex_values(label, item, errors)
    elif isinstance(value, list):
        for item in value:
            check_hex_values(label, item, errors)
