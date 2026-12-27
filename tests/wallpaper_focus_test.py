#!/usr/bin/env python3
"""Integration test for the Nocturne focus-aware wallpaper daemon."""

from __future__ import annotations

import os
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DAEMON = ROOT / "data/integration/wallpaper-focus.py"
PAUSE = "msg plugin noctalia/mpvpaper:service all pause"
RESUME = "msg plugin noctalia/mpvpaper:service all resume"


def write_executable(path: Path, content: str) -> None:
    path.write_text(content, encoding="utf-8")
    path.chmod(0o755)


def wait_for_lines(path: Path, count: int, timeout: float = 5) -> list[str]:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if path.exists():
            lines = path.read_text(encoding="utf-8").splitlines()
            if len(lines) >= count:
                return lines
        time.sleep(0.05)
    lines = path.read_text(encoding="utf-8").splitlines() if path.exists() else []
    raise AssertionError(f"expected {count} Noctalia calls, got {lines!r}")


def open_fifo_writer(path: Path, timeout: float = 5) -> int:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        try:
            return os.open(path, os.O_WRONLY | os.O_NONBLOCK)
        except OSError:
            time.sleep(0.05)
    raise AssertionError("fake Niri event stream did not open")


def main() -> int:
    with tempfile.TemporaryDirectory(prefix="nocturne-wallpaper-focus.") as raw_tmp:
        tmp = Path(raw_tmp)
        bin_dir = tmp / "bin"
        bin_dir.mkdir()
        runtime = tmp / "runtime"
        log = tmp / "noctalia.log"
        focus = tmp / "focus.json"
        initial = tmp / "initial.jsonl"
        events = tmp / "events.fifo"

        write_executable(
            bin_dir / "niri",
            """#!/usr/bin/env bash
if [[ "$*" == *"focused-window"* ]]; then
    cat "$FAKE_FOCUS"
    exit 0
fi
if [[ "$*" == *"event-stream"* ]]; then
    cat "$FAKE_INITIAL"
    exec cat "$FAKE_EVENTS"
fi
exit 1
""",
        )
        write_executable(
            bin_dir / "noctalia",
            """#!/usr/bin/env bash
printf '%s\\n' "$*" >> "$FAKE_LOG"
exit 0
""",
        )
        focus.write_text('{"id":1}\n', encoding="utf-8")
        initial.write_text(
            '{"WindowsChanged":{"windows":[{"id":1,"is_focused":true}]}}\n',
            encoding="utf-8",
        )
        os.mkfifo(events)

        env = os.environ.copy()
        env.update(
            {
                "PATH": f"{bin_dir}:{env.get('PATH', '')}",
                "XDG_RUNTIME_DIR": str(runtime),
                "FAKE_FOCUS": str(focus),
                "FAKE_INITIAL": str(initial),
                "FAKE_EVENTS": str(events),
                "FAKE_LOG": str(log),
            }
        )
        daemon = subprocess.Popen(
            [sys.executable, str(DAEMON)],
            env=env,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
            text=True,
        )
        writer = None
        try:
            lines = wait_for_lines(log, 1)
            if lines != [PAUSE]:
                raise AssertionError(f"initial focus should pause: {lines!r}")
            writer = open_fifo_writer(events)
            os.write(writer, b'{"WindowFocusChanged":{"id":null}}\n')
            lines = wait_for_lines(log, 2)
            if lines != [PAUSE, RESUME]:
                raise AssertionError(f"empty focus should resume: {lines!r}")
            os.write(writer, b'{"WindowFocusChanged":{"id":1}}\n')
            lines = wait_for_lines(log, 3)
            if lines != [PAUSE, RESUME, PAUSE]:
                raise AssertionError(f"new focus should pause: {lines!r}")
            os.write(writer, b'{"WindowFocusChanged":{"id":1}}\n')
            time.sleep(0.2)
            lines = log.read_text(encoding="utf-8").splitlines()
            if lines != [PAUSE, RESUME, PAUSE]:
                raise AssertionError(f"duplicate focus should be ignored: {lines!r}")
            daemon.send_signal(signal.SIGTERM)
            lines = wait_for_lines(log, 4)
            if lines != [PAUSE, RESUME, PAUSE, RESUME]:
                raise AssertionError(f"exit should restore playback: {lines!r}")
            if daemon.wait(timeout=5) != 0:
                raise AssertionError("daemon did not exit cleanly")
        finally:
            if writer is not None:
                os.close(writer)
            if daemon.poll() is None:
                daemon.kill()
                daemon.wait(timeout=5)
            if daemon.stderr is not None:
                daemon.stderr.close()
    print("wallpaper focus daemon: valid")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
