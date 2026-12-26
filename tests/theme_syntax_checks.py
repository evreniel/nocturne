"""Syntax checks for shipped shell, Lua, Elisp, and Vim configs."""

from __future__ import annotations

import os
import shutil
import subprocess
import tempfile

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


def _check_elisp(relative: str, errors: list[str]) -> None:
    text = (ROOT / relative).read_text(encoding="utf-8")
    depth = 0
    index = 0
    in_string = False
    escaped = False
    while index < len(text):
        char = text[index]
        if in_string:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                in_string = False
        elif char == ";":
            end = text.find("\n", index)
            index = len(text) if end < 0 else end
            continue
        elif char == '"':
            in_string = True
        elif char == "(":
            depth += 1
        elif char == ")":
            depth -= 1
            if depth < 0:
                errors.append(f"{relative}: unbalanced closing parenthesis")
                return
        index += 1
    if depth != 0 or in_string:
        errors.append(f"{relative}: unbalanced parentheses or string")


def validate_syntax(errors: list[str]) -> None:
    for tool, relative in (
        ("bash", "stow/bash/.config/nocturne/bash/bashrc"),
        ("zsh", "stow/zsh/.config/nocturne/zsh/zshrc"),
        ("fish", "stow/fish/.config/nocturne/fish/config.fish"),
    ):
        _check_command(relative, [tool, "-n", str(ROOT / relative)], errors)
    for relative in (
        "stow/wezterm/.config/nocturne/wezterm/wezterm.lua",
        "stow/neovim/.config/nocturne/neovim/init.lua",
    ):
        _check_command(relative, ["luac", "-p", str(ROOT / relative)], errors)
    for relative in (
        "stow/emacs/.config/nocturne/emacs/init.el",
        "stow/emacs/.config/nocturne/emacs/themes/nocturne-crimson-theme.el",
    ):
        _check_elisp(relative, errors)
    if shutil.which("nvim"):
        with tempfile.TemporaryDirectory() as home:
            env = {
                **os.environ,
                "HOME": home,
                "XDG_CONFIG_HOME": f"{home}/.config",
                "XDG_STATE_HOME": f"{home}/.local/state",
            }
            _check_command(
                "stow/vim/.config/nocturne/vim/vimrc",
                [
                    "nvim", "--headless", "--clean", "-u",
                    str(ROOT / "stow/vim/.config/nocturne/vim/vimrc"),
                    "-c", 'lua if vim.v.errmsg ~= "" then vim.cmd("cquit 1") end',
                    "-c", "qa!",
                ],
                errors,
                env=env,
            )
