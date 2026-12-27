"""Syntax checks for shipped shell and terminal configs."""

from __future__ import annotations

import shutil
import subprocess

from theme_token_checks import ROOT


def _check_command(
    label: str, command: list[str], errors: list[str], env: dict | None = None
) -> None:
    if shutil.which(command[0]) is None:
        return
    result = subprocess.run(
        command, capture_output=True, text=True, env=env, timeout=30
    )
    if result.returncode != 0:
        detail = (result.stderr or result.stdout).strip().splitlines()[:1]
        errors.append(
            f"{label}: {' '.join(command[1:])} failed: {' '.join(detail)}"
        )


def validate_syntax(errors: list[str]) -> None:
    _check_command(
        "stow/fish/.config/nocturne/fish/config.fish",
        ["fish", "-n", str(ROOT / "stow/fish/.config/nocturne/fish/config.fish")],
        errors,
    )
