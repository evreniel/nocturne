"""Shared helpers for Nocturne generated file checks."""

from __future__ import annotations

import os
import shutil
import subprocess
from pathlib import Path


def fail(errors: list[str], label: str, message: str) -> None:
    errors.append(f"{label}: {message}")


def expect(errors: list[str], label: str, text: str, needle: str) -> None:
    if needle not in text:
        fail(errors, label, f"missing {needle!r}")


def run_tool(
    label: str, command: list[str], errors: list[str], env: dict | None = None,
    timeout: int = 60,
) -> None:
    if shutil.which(command[0]) is None:
        return
    result = subprocess.run(
        command, capture_output=True, text=True, env=env, timeout=timeout
    )
    if result.returncode != 0:
        detail = (result.stderr or result.stdout).strip().splitlines()[:1]
        fail(errors, label, f"{command[0]} failed: {' '.join(detail)}")


def temp_env(home: Path) -> dict[str, str]:
    return {
        **os.environ,
        "HOME": str(home),
        "XDG_CONFIG_HOME": str(home / ".config"),
        "XDG_STATE_HOME": str(home / ".local/state"),
    }
