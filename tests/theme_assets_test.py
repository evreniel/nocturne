#!/usr/bin/env python3
"""Validate Nocturne theme tokens, palettes, generated files, and configs."""

from __future__ import annotations

import re
import sys
from pathlib import Path

from theme_config_checks import validate_static_configs
from theme_generated_checks import validate_generated_files
from theme_palette_checks import validate_palette
from theme_token_checks import PROFILES, ROOT, VARIANTS, load_tokens, required_tokens

CORE_COMPONENTS = ("niri", "noctalia", "kitty", "fish", "starship", "fastfetch", "btop")
EMAIL_RE = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}")
WINDOWS_HOME_RE = re.compile(r"C:\\+Users\\+")
FORBIDDEN = (
    ("private key", re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----")),
    ("GitHub token", re.compile(r"(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}")),
    ("GitHub PAT", re.compile(r"github_pat_[A-Za-z0-9_]{20,}")),
    ("AWS key", re.compile(r"AKIA[0-9A-Z]{16}")),
    ("Slack token", re.compile(r"xox[abprs]-[A-Za-z0-9-]{10,}")),
    ("API secret key", re.compile(r"\bsk-[A-Za-z0-9]{20,}")),
)


def iter_texts():
    for path in sorted(ROOT.rglob("*")):
        if not path.is_file() or ".git" in path.parts or "target" in path.parts:
            continue
        try:
            yield path, path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            continue


def validate_components(errors: list[str]) -> list[str]:
    for component in CORE_COMPONENTS:
        tree = ROOT / "stow" / component
        if not tree.is_dir():
            errors.append(f"component {component}: missing directory stow/{component}")
        elif not any(item.is_file() for item in tree.rglob("*")):
            errors.append(f"component {component}: empty directory stow/{component}")
    return []


def scan_repo(errors: list[str]) -> None:
    for path, text in iter_texts():
        label = str(path.relative_to(ROOT))
        if "\u2014" in text:
            errors.append(f"{label}: contains an em dash")
        if any(ord(char) > 0x1F000 for char in text):
            errors.append(f"{label}: contains an emoji")
        if re.search(r"/home/(?!tester\b)[A-Za-z0-9._-]+/", text):
            errors.append(f"{label}: contains a real home path")
        if WINDOWS_HOME_RE.search(text):
            errors.append(f"{label}: contains a user home path")
        for email in EMAIL_RE.findall(text):
            lowered = email.lower()
            allowed = (
                lowered in {"contact@evreniel.com", "git@github.com"}
                or lowered.endswith(("@example.com", "@example.org"))
            )
            if not allowed:
                errors.append(f"{label}: unexpected email {email}")
        for description, pattern in FORBIDDEN:
            if pattern.search(text):
                errors.append(f"{label}: contains {description}")


def main() -> int:
    errors: list[str] = []
    required = required_tokens()
    for profile in PROFILES:
        tokens_by_variant: dict[str, dict[str, str]] = {}
        for variant in VARIANTS:
            tokens = load_tokens(profile, variant, errors)
            tokens_by_variant[variant] = tokens
            missing = sorted(required - set(tokens))
            extra = sorted(set(tokens) - required)
            if missing:
                errors.append(
                    f"data/themes/{profile}/{variant}.theme: missing {', '.join(missing)}"
                )
            if extra:
                errors.append(
                    f"data/themes/{profile}/{variant}.theme: unexpected {', '.join(extra)}"
                )
        validate_palette(profile, tokens_by_variant, errors)
        validate_generated_files(profile, tokens_by_variant, errors)

    dark = load_tokens("nocturne-crimson", "dark", errors)
    validate_static_configs(dark, errors)
    validate_components(errors)
    scan_repo(errors)

    if errors:
        for error in errors:
            print(f"FAIL: {error}", file=sys.stderr)
        return 1
    print(
        f"theme assets valid: {len(PROFILES)} profiles, "
        f"{len(PROFILES) * len(VARIANTS)} variants, "
        f"{len(CORE_COMPONENTS)} core components"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
