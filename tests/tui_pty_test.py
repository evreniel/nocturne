#!/usr/bin/env python3
"""Drive the interactive Nocturne wizard through a pseudo terminal."""

import fcntl
import os
import pty
import select
import struct
import sys
import termios
import time

repo, mode = sys.argv[1], sys.argv[2]

if mode == "profile":
    os.makedirs(os.path.join(os.environ["HOME"], ".config/nocturne"), exist_ok=True)
    profile_path = os.path.join(os.environ["HOME"], ".config/nocturne/install.conf")
    with open(profile_path, "w", encoding="utf-8") as handle:
        handle.write(
            "[profile smoke]\n"
            "packages=kitty\n"
            "components=niri,noctalia,alacritty,kitty\n"
            "aur_helper=paru\n"
            "backup_retention=10\n"
        )

pid, fd = pty.fork()
if pid == 0:
    os.execve(
        "/bin/bash",
        ["bash", os.path.join(repo, "install.sh"), "--wizard", "--skip-packages", "--dry-run"],
        dict(os.environ),
    )

fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 30, 100, 0, 0))
buf = bytearray()
pos = 0


def pump(timeout):
    ready, _, _ = select.select([fd], [], [], timeout)
    if not ready:
        return False
    try:
        data = os.read(fd, 65536)
    except OSError:
        return False
    if not data:
        return False
    buf.extend(data)
    return True


def expect(text, timeout=10.0):
    global pos
    needle = text.encode()
    deadline = time.time() + timeout
    while time.time() < deadline:
        found = buf.find(needle, pos)
        if found != -1:
            pos = found + len(needle)
            return
        pump(0.1)
    os.write(1, bytes(buf))
    raise SystemExit("timed out waiting for %r" % text)


def send(data):
    os.write(fd, data)


def finish():
    deadline = time.time() + 10.0
    status = None
    while time.time() < deadline:
        done, st = os.waitpid(pid, os.WNOHANG)
        if done:
            status = st
            while pump(0.05):
                pass
            break
        if not pump(0.1):
            time.sleep(0.02)
    if status is None:
        os.kill(pid, 9)
        _, status = os.waitpid(pid, 0)
    os.write(1, bytes(buf))
    raise SystemExit(os.waitstatus_to_exitcode(status))


expect("Package Groups" if mode != "profile" else "Install Profile")
if mode == "profile":
    expect("New selection")
    send(b"\x1b[B")
    expect("Load the saved install profile smoke")
    send(b"\r")
    expect("Loaded install profile: smoke")
    expect("Profile name (blank to skip)")
    send(b"\r")
    expect("Install Summary")
    expect("Optional official packages: kitty")
    expect("Dotfile components: niri,noctalia,alacritty,kitty")
    expect("Confirm")
    expect("Proceed with this plan?")
    send(b"\r")
elif mode == "abort":
    send(b"\x1b")
    finish()
else:
    send(b"\r")
    expect("Package Selection")
    send(b"brave-bin")
    expect("Filter: brave-bin")
    expect("1-1 of 1")
    send(b" ")
    expect("(1 selected)")
    send(b"\r")
    expect("Dotfile Components")
    send(b"\r")
    expect("AUR Helper")
    expect("Selected AUR packages: brave-bin")
    send(b"\x1b[B")
    expect("AUR helper written in Go.")
    send(b"\r")
    expect("Dry run: yay would be bootstrapped from the AUR if approved.")
    expect("Profile name (blank to skip)")
    send(b"smoke")
    expect("smoke")
    send(b"\r")
    expect("Install Summary")
    expect("Optional AUR packages: brave-bin")
    expect("Profile to save: smoke")
    expect("Dry run: no packages, files, or profiles will be changed.")
    expect("Confirm")
    expect("Proceed with this plan?")
    send(b"\r")
finish()
