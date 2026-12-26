# Setup

Machine setup and first session for Nocturne.

## Dependencies

Arch Linux:

```bash
sudo pacman -Syu
sudo pacman -S --needed niri noctalia xwayland-satellite alacritty swaylock stow \
  xdg-desktop-portal-gnome xdg-desktop-portal-gtk
```

Other distributions: install the same programs from your package manager. Check
the [Niri](https://github.com/niri-wm/niri) and
[Noctalia](https://docs.noctalia.dev) documentation for your distro.

## Install

```bash
git clone https://github.com/evreniel/nocturne.git ~/nocturne
cd ~/nocturne
./install.sh
```

The script symlinks `niri/.config/niri` and `noctalia/.config/noctalia` into
`~/.config` with GNU Stow. Back up any existing config before running it,
because Stow refuses to replace real files with symlinks.

## First session

From a TTY:

```bash
uwsm start niri-session
```

Or without UWSM:

```bash
niri-session
```

Pick the Niri session in your display manager if you use one.

## Verify

Inside the session:

```bash
echo $XDG_CURRENT_DESKTOP   # niri
niri msg outputs            # monitor names for output config
niri validate               # config check
```

Noctalia log when something is off: `~/.cache/noctalia/noctalia.log`.

## Portals and X11

- `xdg-desktop-portal-gnome` provides screencasting, `xdg-desktop-portal-gtk`
  the file picker fallback.
- `xwayland-satellite` starts automatically when an X11 client connects.
- Do not set `GDK_BACKEND` globally, it breaks the screencast portal.

## Updating

```bash
cd ~/nocturne
git pull --ff-only
./install.sh
```

Noctalia hot reloads its TOML files, Niri needs a session restart for KDL
changes.
