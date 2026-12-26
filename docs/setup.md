# Setup

Machine setup and management for Nocturne, from a minimal Arch Linux install
or an existing desktop.

## What the installer does

`./install.sh` runs three layers:

1. **Packages**: checks each required command and package. Missing packages
   are installed from the Arch repositories with one
   `sudo pacman -Syu --needed --noconfirm` transaction. If every requirement
   is already present, pacman and sudo are not touched.
2. **Dotfiles**: scans `~/.config` for conflicts, backs up anything in the
   way, links `niri`, `noctalia`, and `alacritty` with `stow --no-folding`,
   and validates the configs. A stow or validation failure restores the
   previous state.
3. **Theme**: writes the generated Niri and Alacritty color files under
   `~/.local/state/nocturne/theme/` for the saved profile and mode, or
   `nocturne-crimson` dark on a fresh install, and applies the palette to a
   running Noctalia shell.

Run it as your normal user. The script refuses to run as root and only uses
sudo or doas for the package step.

## Dependencies

From a minimal Arch install, install git first so the repository can be
cloned:

```bash
sudo pacman -S --needed git
```

Everything else is handled by the installer:

- `niri`: scrollable-tiling Wayland compositor
- `noctalia`: shell, bar, launcher, notifications, OSD, and lock helpers
- `stow`: symlink manager
- `uwsm`: session launcher
- `alacritty`: terminal on `Mod+T`
- `swaylock`: screen lock on `Super+Alt+L`
- `xwayland-satellite`: X11 application support
- `xdg-desktop-portal`, `xdg-desktop-portal-gnome`, `xdg-desktop-portal-gtk`:
  screencasting and file picker portals
- `pipewire`, `pipewire-pulse`, `wireplumber`: audio and volume control
- `playerctl`: media keys
- `noto-fonts`: installed only when `fc-list` reports no fonts

`noctalia` is available in the `extra` repository. If `noctalia-git` is
already installed, `pacman -T noctalia` reports the dependency as satisfied
and the installer leaves it alone.

The installer enables `pipewire.socket`, `pipewire-pulse.socket`, and
`wireplumber.service` for the current user on a best-effort basis. If that
fails, enable them after logging in:

```bash
systemctl --user enable --now pipewire.socket pipewire-pulse.socket wireplumber.service
```

## Install

```bash
git clone https://github.com/evreniel/nocturne.git ~/nocturne
cd ~/nocturne
./install.sh
```

What happens:

1. Missing packages are listed and installed. On Arch this is a full system
   upgrade, as required before installing packages. Configs are not touched
   if pacman fails.
2. Existing files or symlinks at the managed config paths are copied to
   `~/.local/state/nocturne/backups/<timestamp>/` with a `manifest.tsv`.
3. `stow --no-folding -t "$HOME" -R niri noctalia alacritty` creates the
   symlinks.
4. `niri validate` and `noctalia config validate` check the installed files.
   If either fails, links are removed and the backup is restored.
5. Theme files are generated under `~/.local/state/nocturne/theme/` and
   validated with `niri validate` when Niri is installed. A running Noctalia
   shell receives the saved palette and mode; an existing saved theme is kept.

Only these files are managed by Stow:

- `~/.config/niri/config.kdl`
- `~/.config/noctalia/config.toml`
- `~/.config/noctalia/palettes/NocturneCrimson.json`
- `~/.config/noctalia/palettes/NocturneMonochrome.json`
- `~/.config/alacritty/alacritty.toml`

With `--no-folding`, `~/.config/niri`, `~/.config/noctalia`, and
`~/.config/alacritty` are real directories, so extra files or app-generated
configs in those directories stay outside the repository. Generated theme
files live outside `~/.config` under `~/.local/state/nocturne/theme/` and are
not symlinks into the repository.

## Installer commands

```bash
./install.sh                  # default setup
./install.sh doctor           # read-only package, config, theme, and backup report
./install.sh --dry-run        # show planned actions without changing anything
./install.sh --skip-packages  # skip package checks and pacman, install configs and theme
./install.sh restore          # restore the latest backup snapshot
./install.sh restore <name>   # restore a named or path snapshot
./install.sh uninstall        # remove only Nocturne symlinks
./install.sh theme            # show the saved theme and runtime state
./install.sh theme list       # list profiles and modes
./install.sh theme preview nocturne-crimson dark
./install.sh theme set nocturne-crimson light
./install.sh theme set nocturne-monochrome auto
./install.sh theme mode dark
./install.sh --help
```

Theme switching is covered in [Theming](theming.md). `--dry-run` also applies
to theme commands and prints the planned files without writing them.

### Existing configs and backups

When `~/.config/niri/config.kdl`, `~/.config/noctalia/config.toml`,
`~/.config/alacritty/alacritty.toml`, or a parent path inside `~/.config` is a
real file, a directory, or a symlink not pointing into this clone, setup moves
it into a timestamped snapshot before linking. A real `~/.config/niri`
directory with other files is kept; only the conflicting file is moved.

Backups live at:

```text
~/.local/state/nocturne/backups/<timestamp>/
  manifest.tsv
  .config/niri/config.kdl
  .config/noctalia/config.toml
  .config/alacritty/alacritty.toml
```

`manifest.tsv` stores the entry type, relative path, and original symlink
target for each moved path. Running setup again after a successful install is
idempotent and creates no new backup.

Setup stops before changing anything when:

- it is run as root,
- `XDG_CONFIG_HOME` is set to something other than `~/.config`,
- `~/.config` is a symlink or not a directory,
- a target parent directory is not writable, for example because of root-owned
  files,
- a needed package is missing and neither sudo nor doas is available.

### Restore

`./install.sh restore` picks the newest snapshot that is not itself a
pre-restore snapshot. `./install.sh restore <name>` accepts a directory name
under `~/.local/state/nocturne/backups/` or a direct path to a snapshot
directory containing `manifest.tsv`.

Restore removes current Nocturne symlinks, then copies snapshot entries back.
If a real file or foreign symlink currently sits at a restore target, it is
moved to a `<timestamp>-pre-restore` snapshot first, so current data is never
overwritten. The original snapshot is kept and can be restored again.

### Uninstall

`./install.sh uninstall` removes only symlinks that point into the current
clone, plus folded directory symlinks from older Stow invocations. Real files,
extra configs, and backups are left untouched.

## Existing install without package changes

```bash
./install.sh --skip-packages
```

This skips pacman entirely and only requires `stow`. Missing runtime commands
such as `niri` or `noctalia` produce warnings, not failures. The theme layer
still generates the local color files and updates Noctalia when it is running.

## Other distributions

The installer checks for `pacman`. Without pacman it skips package
installation automatically. Install `niri`, `noctalia`, `stow`, and the other
tools from your distribution, then run:

```bash
./install.sh
```

If `niri`, `noctalia`, or `stow` is missing, setup stops with the list of
missing commands. `--skip-packages` only requires `stow` and warns about
missing runtime commands.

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
./install.sh theme          # saved theme and Noctalia runtime status
./install.sh theme set nocturne-crimson dark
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

Noctalia hot reloads its TOML files, and `./install.sh` regenerates the saved
theme files. Niri normally reloads config changes live; save `config.kdl` once
or restart the session if colors do not refresh.

## Tests

```bash
bash -n install.sh lib/*.sh tests/installer_test.sh
shellcheck -x install.sh lib/*.sh tests/installer_test.sh
python3 tests/theme_assets_test.py
bash tests/installer_test.sh
```

The installer suite uses a temporary HOME and a sandboxed PATH. It exercises
fresh minimal setup, preinstalled packages, partial and stale symlinks,
backups, rollback, uninstall, restore, dry-run, non-Arch fallback, doctor,
theme switching, preview, auto fallback, Noctalia IPC failures, and theme
state validation. GNU Stow is used when available; the suite includes a minimal
fallback stub for local runs without Stow, while CI runs against the real Stow
package. `tests/theme_assets_test.py` validates token files, Noctalia palette
JSON, shipped TOML configs, palette contrast, and repository formatting rules.

## Troubleshooting

- **Pacman fails or is locked**: finish the other package transaction, fix
  the error, then rerun `./install.sh`. No configs were changed yet.
- **Keyring or mirror errors**: refresh with `sudo pacman -Syu` and rerun.
- **Permission error on a config**: inspect with `./install.sh doctor`; fix
  ownership of root-owned files, then rerun as your user.
- **GPU does not start Niri**: setup warns when `/dev/dri` is absent. Install
  the driver for your GPU (`mesa` covers Intel and AMD).
- **`XDG_CONFIG_HOME` warning**: unset it so Niri and Noctalia use
  `~/.config`, or apply the configs manually.
- **Theme command fails**: confirm the checkout is intact with
  `python3 tests/theme_assets_test.py`. Theme state lives under
  `~/.local/state/nocturne/theme/`; an invalid state file is reported by
  `./install.sh theme` and replaced on the next `theme set` or `theme mode`.
- **Noctalia palette stays on the old colors**: Noctalia was not reachable
  when the theme command ran. Start the session and rerun
  `./install.sh theme set <profile> <mode>` or
  `./install.sh theme mode <mode>`.
