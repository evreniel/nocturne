# Setup

Machine setup and management for Nocturne, from a minimal Arch Linux install
or an existing desktop.

## What the installer does

`./install.sh` runs three layers:

1. **Packages**: checks the core package set and any optional catalog packages
   you select. Missing official packages are installed from the Arch
   repositories with one `sudo pacman -Syu --needed --noconfirm` transaction.
   AUR packages use the chosen AUR helper, `paru` by default or `yay`. If every
   requirement is already present, pacman and sudo are not touched.
2. **Dotfiles**: scans `~/.config` for conflicts, backs up anything in the
   way, links the selected config components with `stow --no-folding`, and
   validates the configs. A stow or validation failure restores the previous
   state. Setup also installs the `nocturne` wrapper, shell completions, and a
   managed `~/.local/bin` PATH block.
3. **Theme**: writes the generated Niri and Alacritty color files under
   `~/.local/state/nocturne/theme/` for the saved profile and mode, or
   `nocturne-crimson` dark on a fresh install, and applies the palette to a
   running Noctalia shell.

Run it as your normal user. The script refuses to run as root and only uses
sudo or doas for the package step.

On a terminal with no selection flags, setup opens the interactive wizard.
Non-interactive runs, scripted runs, and explicit flags use the headless path.
Core packages are always checked; optional packages start unselected in both
paths.

## Dependencies

From a minimal Arch install, install git first so the repository can be
cloned:

```bash
sudo pacman -S --needed git
```

Core packages handled by the installer:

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

On a TTY, `./install.sh` starts the interactive wizard. To skip it and accept
the core defaults:

```bash
./install.sh --no-wizard
```

What happens after the selection is confirmed:

1. Missing core and selected official packages are listed and installed. On
   Arch this is a full system upgrade, as required before installing packages.
   Configs are not touched if pacman fails.
2. Missing selected AUR packages are installed with the chosen AUR helper. A
   missing helper is bootstrapped from the AUR only when allowed. AUR builds
   run as your user with `makepkg`, never as root.
3. Existing files or symlinks at the managed config paths are copied to
   `~/.local/state/nocturne/backups/<timestamp>/` with a `manifest.tsv`.
4. `stow --no-folding -t "$HOME" -R ...` creates the symlinks for the selected
   component trees. `niri validate` and `noctalia config validate` check the
   installed files. If either fails, links are removed and the backup is
   restored.
5. The `nocturne` wrapper and completions are linked, and the managed PATH
   block is written to the selected shell rc files.
6. Theme files are generated under `~/.local/state/nocturne/theme/` and
   validated with `niri validate` when Niri is installed. A running Noctalia
   shell receives the saved palette and mode; an existing saved theme is kept.

## Interactive wizard

The wizard opens by default on a TTY when no selection flags are passed.

- Core packages are always checked. Optional packages start unselected, with
  no preset that selects them for you.
- First you can load a saved install profile, or start a new selection.
- Package groups are listed by number and ID. Enter group numbers or IDs
  separated by commas, `all` for every group, or leave blank for none.
- Inside the package loop, enter package numbers to remove a selected package,
  `+name` to add one, `-name` to remove one, `browse [group]` to list a group,
  `search <text>` to filter by name or description, `groups` to show the group
  menu, or `done` to continue.
- The component picker lists core and optional dotfile components with a
  status. Components whose config files are not shipped yet are shown as
  disabled and cannot be selected. Enter numbers, IDs, `all`, `core`, or
  `none`; a blank answer selects all available components.
- If any AUR package is selected, choose `paru` (default) or `yay`. If the
  helper is missing, the wizard asks whether to bootstrap it from the AUR.
- The wizard offers to save the selection as an install profile, prints the
  full install summary, and asks for confirmation before changing anything.
- An invalid answer is rejected with a prompt; EOF aborts without changes.

Use `--wizard` to force the wizard on a TTY or through scripted input, and
`--no-wizard` to disable it. Non-TTY runs never open the wizard and use the
core defaults unless flags or a profile provide a selection.

## Catalog and selection

The catalog contains 21 package groups and 135 packages, including 11 AUR
entries. AUR entries are labeled `[AUR]` in the catalog and package lists.

```bash
./install.sh catalog                  # list all groups and packages
./install.sh catalog browser          # search names and descriptions
./install.sh catalog brave-bin        # show an AUR entry with its tag
```

Headless selection flags:

```bash
./install.sh --packages kitty,starship --dry-run
./install.sh --groups cli-quality --components core
./install.sh --packages brave-bin --aur-helper yay
./install.sh --components niri,noctalia,alacritty
./install.sh --components all
```

- `--packages <list>` adds catalog packages by name.
- `--groups <list>` adds every package in the listed groups.
- `--components <list>` accepts component IDs, `core`, `all`, or `none`.
- `--aur-helper <paru|yay>` chooses the AUR helper for selected AUR packages;
  the default is `paru`.
- `--backup-retention <n>` sets how many backup snapshots to keep.
- `--save-profile <name>` saves the final selection as a profile.
- `--skip-packages` only sets up dotfiles, CLI, and theme; it cannot be
  combined with package, group, or AUR helper selection.

AUR packages remain optional and are never selected by default. Headless AUR
installation checks for `git`, `make`, `gcc`, and `fakeroot` before building
a missing helper from `https://aur.archlinux.org/<helper>.git` and would skip
AUR packages with a warning when the helper is unavailable and bootstrap is
not allowed. On non-Arch systems, selected AUR packages are skipped with a
warning.

## Install profiles

Profiles live in `~/.config/nocturne/install.conf`. Each profile stores the
selected packages, components, AUR helper, and backup retention.

```bash
./install.sh profile list
./install.sh profile show workstation
./install.sh profile delete workstation
./install.sh --profile workstation --dry-run
./install.sh --packages kitty --components core --save-profile workstation
```

`./install.sh update` reloads the profile named `default` when it exists, and
otherwise reapplies the core defaults.

## Managed files

Stow manages these config files for the core components:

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

Setup also links:

- `~/.local/bin/nocturne` to the repository CLI wrapper
- `~/.local/share/bash-completion/completions/nocturne`
- `~/.local/share/zsh/site-functions/_nocturne`
- `~/.local/share/fish/completions/nocturne.fish`

Managed PATH blocks use `# >>> nocturne path >>>` and `# <<< nocturne path <<<`
markers in `~/.bashrc` and `~/.zshrc`, or
`~/.config/fish/conf.d/nocturne-path.fish`. The target follows the selected
shell components, or `$SHELL` when no shell component is selected. Existing
rc files are copied to `~/.local/state/nocturne/shell-backups/` before the
block is added, and a state file at `~/.local/state/nocturne/path-blocks.tsv`
tracks created files. Symlinked rc files are left untouched.

## Installer commands

```bash
./install.sh                  # interactive setup on a TTY, headless otherwise
./install.sh doctor           # read-only package, config, theme, service, and backup report
./install.sh --dry-run        # show planned actions without changing anything
./install.sh --skip-packages  # skip package checks and pacman, install configs and theme
./install.sh restore          # restore the latest backup snapshot
./install.sh restore <name>   # restore a named or path snapshot
./install.sh uninstall        # remove Nocturne symlinks and managed PATH blocks
./install.sh update           # pull fast-forward updates and reapply configs
./install.sh prune            # rotate backups using the configured retention
./install.sh prune 5          # keep the latest 5 backup snapshots
./install.sh catalog          # list the package catalog
./install.sh profile list     # list saved install profiles
./install.sh theme            # show the saved theme and runtime state
./install.sh theme list       # list profiles and modes
./install.sh theme preview nocturne-crimson dark
./install.sh theme set nocturne-crimson light
./install.sh theme set nocturne-monochrome auto
./install.sh theme mode dark
./install.sh --help
```

Once the wrapper and PATH block are in place, the same commands work through
`nocturne` from any directory:

```bash
nocturne doctor
nocturne theme set nocturne-crimson dark
nocturne update
nocturne restore
```

Theme switching is covered in [Theming](theming.md). `--dry-run` also applies
to setup, restore, uninstall, update, prune, and theme commands and prints the
planned actions without writing them.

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

Backup rotation keeps the latest N snapshots. The default is 10, configurable
with `--backup-retention`, `NOCTURNE_BACKUP_RETENTION`, or a saved profile.
Setup never deletes the snapshot it just created, and restore never deletes
its source snapshot or its pre-restore snapshot. Snapshot rotation skips
directories that do not contain a `manifest.tsv`. `./install.sh prune [keep]`
rotates manually and accepts the same retention rules; zero or negative values
are rejected.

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
overwritten. The original snapshot is kept and can be restored again. After a
successful restore, old snapshots are rotated while protecting both the
restored source snapshot and the new pre-restore snapshot.

### Uninstall

`./install.sh uninstall` removes only symlinks that point into the current
clone, including the CLI wrapper and completions, plus folded directory
symlinks from older Stow invocations. It also removes managed PATH blocks and
deletes a shell rc file that Nocturne created itself when the block was its
only content. Shell backups, user-created files, extra configs, and backup
snapshots are left untouched. A user file at `~/.local/bin/nocturne` is never
deleted.

### Doctor

`./install.sh doctor` is read-only and reports:

- core package status, missing packages, font availability, and selected or
  installed optional packages
- installed AUR helpers and catalog package count
- managed symlink status, conflicts, backup count, latest snapshot, and
  retention
- PipeWire socket and user service process state
- saved theme state, resolved variant, generated files, and Noctalia runtime
- managed PATH block status and whether `nocturne` is on `PATH`

## Existing install without package changes

```bash
./install.sh --skip-packages
```

This skips pacman and AUR entirely and only requires `stow`. Missing runtime
commands such as `niri` or `noctalia` produce warnings, not failures. The
theme layer still generates the local color files and updates Noctalia when
it is running.

## Other distributions

The installer checks for `pacman`. Without pacman it skips package
installation automatically. Install `niri`, `noctalia`, `stow`, and the other
tools from your distribution, then run:

```bash
./install.sh
```

If `niri`, `noctalia`, or `stow` is missing, setup stops with the list of
missing commands. `--skip-packages` only requires `stow` and warns about
missing runtime commands. AUR packages are skipped with a warning when pacman
is unavailable.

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
nocturne doctor             # package, config, service, theme, and PATH status
nocturne theme              # saved theme and Noctalia runtime status
nocturne theme set nocturne-crimson dark
```

Noctalia log when something is off: `~/.cache/noctalia/noctalia.log`.

## Portals and X11

- `xdg-desktop-portal-gnome` provides screencasting, `xdg-desktop-portal-gtk`
  the file picker fallback.
- `xwayland-satellite` starts automatically when an X11 client connects.
- Do not set `GDK_BACKEND` globally, it breaks the screencast portal.

## Updating

```bash
nocturne update
```

This runs `git pull --ff-only` in the repository checkout, then reapplies the
dotfiles, CLI links, PATH block, and theme with packages skipped. It reloads
the `default` install profile when one is saved, otherwise it uses the core
defaults. If the pull fails, nothing is reapplied. The equivalent manual
sequence is:

```bash
cd ~/nocturne
git pull --ff-only
./install.sh --skip-packages --no-wizard
```

Noctalia hot reloads its TOML files, and setup regenerates the saved theme
files. Niri normally reloads config changes live; save `config.kdl` once or
restart the session if colors do not refresh.

## Tests

```bash
bash -n install.sh lib/*.sh bin/nocturne completions/nocturne.bash tests/installer_test.sh
shellcheck -x install.sh lib/*.sh bin/nocturne completions/nocturne.bash tests/installer_test.sh
fish -n completions/nocturne.fish
python3 tests/theme_assets_test.py
bash tests/installer_test.sh
```

The installer suite uses a temporary HOME and a sandboxed PATH with command
stubs. It exercises fresh minimal setup, preinstalled packages, partial and
stale symlinks, backups, rollback, uninstall, restore ownership, dry-run,
non-Arch fallback, doctor reports, catalog parsing and search, scripted wizard
flow, component picker, AUR helper selection and bootstrap, install profiles,
backup rotation, PATH blocks, theme switching, preview, auto fallback,
Noctalia IPC failures, and theme state validation. GNU Stow is used when
available; local runs can point `PATH` at a Stow installation, and CI runs
against the real Stow package. `tests/theme_assets_test.py` validates token
files, Noctalia palette JSON, shipped TOML configs, palette contrast, and
repository formatting rules.

## Troubleshooting

- **Pacman fails or is locked**: finish the other package transaction, fix
  the error, then rerun `./install.sh`. No configs were changed yet.
- **Keyring or mirror errors**: refresh with `sudo pacman -Syu` and rerun.
- **AUR helper bootstrap fails**: install `base-devel` and `git`, or choose
  the other helper with `--aur-helper`, then rerun.
- **AUR package install fails**: fix the helper error and rerun; configs were
  not touched. Use `nocturne catalog <query>` to confirm the package name.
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
- **`nocturne: command not found`**: open a new shell or source your shell
  config so `~/.local/bin` is on `PATH`, then run `nocturne doctor`.
- **Too many backups**: run `nocturne prune 10` or lower the retention with
  `--backup-retention`; active and pre-restore snapshots are never removed by
  rotation.
