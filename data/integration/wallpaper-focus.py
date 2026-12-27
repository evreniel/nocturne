#!/usr/bin/env python3
"""Pause the Noctalia mpvpaper wallpaper while any Niri window is focused."""

from __future__ import annotations

import fcntl
import json
import os
import signal
import subprocess
import sys
import time

NOCTALIA_BASE = ["noctalia", "msg", "plugin", "noctalia/mpvpaper:service", "all"]
UNAVAILABLE = object()


class StopRequested(Exception):
    pass


def request_stop(_signum: int, _frame: object) -> None:
    raise StopRequested()


def log(message: str) -> None:
    print(f"nocturne-wallpaper-focus: {message}", file=sys.stderr, flush=True)


def query_focus() -> bool | object:
    try:
        result = subprocess.run(
            ["niri", "msg", "--json", "focused-window"],
            capture_output=True,
            text=True,
            timeout=2,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return UNAVAILABLE
    if result.returncode != 0:
        return UNAVAILABLE
    try:
        focused = json.loads(result.stdout or "null")
    except json.JSONDecodeError:
        return UNAVAILABLE
    return focused is not None


def event_focus_state(event: dict) -> bool | None:
    if "WindowsChanged" in event:
        windows = event["WindowsChanged"].get("windows", [])
        return any(bool(window.get("is_focused")) for window in windows)
    if "WindowFocusChanged" in event:
        payload = event["WindowFocusChanged"]
        if isinstance(payload, dict):
            return payload.get("id") is not None
        return payload is not None
    return None


def send_noctalia(action: str) -> bool:
    try:
        result = subprocess.run(
            [*NOCTALIA_BASE, action],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=2,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return False
    return result.returncode == 0


class PauseController:
    def __init__(self) -> None:
        self.applied: bool | None = None

    def apply(self, paused: bool) -> None:
        if paused == self.applied:
            return
        action = "pause" if paused else "resume"
        for attempt in range(10):
            if send_noctalia(action):
                self.applied = paused
                return
            if attempt < 9:
                time.sleep(0.5)
        log(f"could not send {action} to Noctalia")

    def restore(self) -> None:
        if self.applied is True:
            send_noctalia("resume")
            self.applied = False


def acquire_lock() -> object | None:
    runtime = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    try:
        os.makedirs(runtime, mode=0o700, exist_ok=True)
        path = os.path.join(runtime, "nocturne-wallpaper-focus.lock")
        fd = os.open(path, os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW, 0o600)
        stream = os.fdopen(fd, "r+")
        fcntl.flock(stream.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
    except (OSError, BlockingIOError):
        return None
    stream.seek(0)
    stream.truncate()
    stream.write(str(os.getpid()))
    stream.flush()
    return stream


def watch_stream(controller: PauseController) -> bool:
    try:
        process = subprocess.Popen(
            ["niri", "msg", "--json", "event-stream"],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            bufsize=1,
        )
    except OSError:
        return False
    assert process.stdout is not None
    try:
        for line in process.stdout:
            line = line.strip()
            if not line:
                continue
            try:
                event = json.loads(line)
            except json.JSONDecodeError:
                continue
            if not isinstance(event, dict):
                continue
            paused = event_focus_state(event)
            if paused is not None:
                controller.apply(paused)
    finally:
        if process.poll() is None:
            process.terminate()
            try:
                process.wait(timeout=1)
            except subprocess.TimeoutExpired:
                process.kill()
    return True


def main() -> int:
    signal.signal(signal.SIGTERM, request_stop)
    signal.signal(signal.SIGINT, request_stop)
    lock = acquire_lock()
    if lock is None:
        return 0
    controller = PauseController()
    try:
        initial = query_focus()
        if initial is not UNAVAILABLE:
            controller.apply(bool(initial))
        while True:
            if not watch_stream(controller):
                time.sleep(1)
                continue
            time.sleep(1)
            if query_focus() is UNAVAILABLE:
                return 0
    except StopRequested:
        return 0
    finally:
        controller.restore()


if __name__ == "__main__":
    raise SystemExit(main())
