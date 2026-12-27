<div align="center">

# Nocturne - Crimson Niri and Noctalia Dotfiles

![License](https://img.shields.io/badge/license-MIT-lightgrey)
![Version](https://img.shields.io/badge/version-0.1.0_beta-EA5367)
![Niri](https://img.shields.io/badge/niri-26.04-lightgrey)
![Noctalia](https://img.shields.io/badge/noctalia-5.x-lightgrey)

A clean, keyboard driven Wayland desktop built on the Niri scrollable-tiling
compositor and the Noctalia shell, styled in ink, ivory, cool grey, crimson,
and subtle shark teal. An optional monochrome profile is included.

</div>

Current release: `Nocturne v0.1.0 beta` (2026-12-27). See
[CHANGELOG.md](CHANGELOG.md) and the [v0.1.0 beta release notes](docs/releases/v0.1.0.md).

## Table of Contents

- [Documentation](#documentation)
- [Architecture Overview](#architecture-overview)
- [Tech Stack](#tech-stack)
- [Quick Start](#quick-start)
- [Manual Setup](#manual-setup)
- [Project Structure](#project-structure)
- [Common Commands](#common-commands)
- [Code Conventions](#code-conventions)
- [Git Workflow](#git-workflow)
- [Security](#security)
- [Troubleshooting](#troubleshooting)
- [Credits](#credits)
- [License](#license)
- [Contact](#contact)

## Documentation

- [Setup](docs/setup.md) - packages, install, backup, restore, and first session
- [Keybinds](docs/keybinds.md) - full shortcut reference
- [Theming](docs/theming.md) - Nocturne Crimson, monochrome profile, and theme switching
- [History](docs/history.md) - where this repository came from
- [Changelog](CHANGELOG.md) - release history
- [v0.1.0 beta release notes](docs/releases/v0.1.0.md) - first beta scope, verification, and known issues

## Architecture Overview

Nocturne has four layers:

- **Niri** manages windows in scrollable columns and owns the keybinds.
- **Noctalia** renders the shell layer: bar, launcher, control center,
  notifications, lock screen, wallpaper, and OSD.
- **The theme system** keeps Noctalia, the Niri focus ring, and generated
  terminal, editor, and GTK/Thunar theme files in sync from one set of color
  tokens, with dark, light, and auto modes. The generated set covers Niri,
  Alacritty, Kitty, Ghostty, Foot, WezTerm, Neovim, Vim, and GTK/Thunar CSS.
- **The installer** checks a fixed package set, installs what is missing,
  backs up conflicting files, links the core managed config trees with GNU
  Stow, installs command wrappers, the Niri systemd drop-in and UWSM
  environment file, the `nocturne` CLI wrapper, shell completions, and a
  managed PATH block, installs the default wallpaper to
  `~/Pictures/Wallpapers/Ellen.png`, applies the GTK and Thunar CSS, and
  installs and enables the Nocturne SDDM login theme.

`./install.sh` handles a minimal Arch install or an existing desktop. It checks
package state with commands and `pacman -T`, so a package installed under a
different name, such as `noctalia-git` providing `noctalia`, is left alone.
When packages are already present, no pacman install transaction is started.
Setup still uses sudo for the SDDM theme and service installation. Setup is
non-interactive and always installs the same fixed package set: 16 core
packages, 101 official packages, and 4 AUR packages
(`brave-origin-bin`, `feroxbuster`, `ffuf`, `suricata`). The full list is in
[Setup](docs/setup.md#dependencies). The installer uses an installed `paru` or
`yay` helper automatically, and bootstraps `paru` when neither is present.

The installer links three dotfile components: `niri`, `noctalia`, and
`alacritty`. Other starter config trees remain in `stow/` for reference, but
Nocturne does not link them, does not install packages for them, and provides
no component or package selection flags.

The dotfile layer uses a hybrid isolation layout. Managed configs live under
`~/.config/nocturne/<component>/` and are linked individually with
`stow --no-folding`, so native locations such as `~/.config/niri`,
`~/.config/noctalia`, and `~/.config/alacritty` stay untouched. Noctalia and
Alacritty get small wrappers in `~/.local/bin` that point them at the isolated
config path. Niri reads its config through
`~/.config/systemd/user/niri.service.d/nocturne.conf` and
`~/.config/uwsm/env-niri.d/nocturne` for UWSM sessions. Conflicting target files
and symlinks are backed up before linking, and any stow or validation failure
rolls the previous configs back. Theme switching writes ten generated theme
files under `~/.local/state/nocturne/theme/`, including GTK and Thunar CSS,
and copies the CSS into `~/.config/gtk-3.0` and `~/.config/gtk-4.0` with
backup and restore. The SDDM theme lives in `/usr/share/sddm/themes/nocturne`
and is selected in `/etc/sddm.conf.d/99-nocturne.conf`. Setup also adds a
managed `~/.local/bin` PATH block, links the `nocturne` wrapper plus bash, zsh,
and fish completions, and removes historical Nocturne-layout symlinks before
linking.

## Tech Stack

- Niri 26.04 - scrollable-tiling Wayland compositor, KDL config
- Noctalia 5.x - native Wayland shell, TOML config
- GNU Stow - dotfile symlink manager
- Bash - installer, manager, and CLI wrapper, strict mode, shellcheck clean
- Alacritty - default terminal (`Mod+T`), colors imported from the generated theme
- Thunar - installed file manager, themed with generated GTK 3 and GTK 4 CSS
- SDDM - display manager running the static Nocturne Crimson login theme
- Nocturne Crimson - default theme with dark, light, and auto modes
- Swaylock - default screen lock (`Super+Alt+L`)
- PipeWire and WirePlumber - audio for volume keys and Noctalia OSD
- paru or yay - AUR helper for the fixed AUR packages, auto-detected;
  `paru` is bootstrapped automatically when neither helper is installed

## Quick Start

Arch Linux, from a minimal install:

```bash
sudo pacman -S --needed git
git clone https://github.com/evreniel/nocturne.git ~/nocturne
cd ~/nocturne
./install.sh
```

`./install.sh` installs the missing core, official, and AUR packages, links the
`niri`, `noctalia`, and `alacritty` configs, validates the core configs,
installs the CLI wrapper and PATH block, resets the theme to default
`nocturne-crimson` dark, installs the GTK and Thunar CSS, installs the default
wallpaper as `~/Pictures/Wallpapers/Ellen.png` from
`data/wallpapers/Ellen.png`, installs the Nocturne SDDM theme under
`/usr/share/sddm/themes/nocturne`, selects it in
`/etc/sddm.conf.d/99-nocturne.conf`, and enables `sddm.service`. Every setup
run overwrites any saved theme profile or mode, replaces the wallpaper file
and saved Noctalia wallpaper overrides, and refreshes the GTK/Thunar and SDDM
themes. Switch themes with `./install.sh theme set` afterward. If any package
is missing it runs one `sudo pacman -Syu --needed --noconfirm` transaction,
which upgrades the full system as Arch requires. On an already provisioned
machine the package step is skipped; the SDDM theme step still uses sudo.

Core packages managed by the installer:

- `niri`, `noctalia`, `stow`, `uwsm`, `sddm`, `thunar`
- `alacritty`, `swaylock`, `xwayland-satellite`
- `xdg-desktop-portal`, `xdg-desktop-portal-gnome`, `xdg-desktop-portal-gtk`
- `pipewire`, `pipewire-pulse`, `wireplumber`, `playerctl`
- `noto-fonts`, only when no fonts are installed

Start the session after setup:

```bash
# From a TTY, or pick the Niri session in SDDM
uwsm start niri-session
```

Installer commands:

```bash
./install.sh                  # install packages, link configs, reset theme and wallpaper, install SDDM theme
./install.sh doctor           # read-only package, config, service, and backup report
./install.sh --dry-run        # show the plan without changing anything
./install.sh --skip-packages  # dotfiles, CLI, theme, wallpaper, and SDDM when sddm is installed
./install.sh --profile workstation
./install.sh --save-profile workstation
./install.sh profile list     # list saved profiles
./install.sh profile show workstation
./install.sh profile delete workstation
./install.sh update           # git pull --ff-only and reapply configs
./install.sh prune 10         # rotate backups, keeping the latest 10
./install.sh restore          # restore the latest backup snapshot
./install.sh restore <name>   # restore a specific snapshot
./install.sh uninstall        # remove symlinks and shell blocks, restore GTK and SDDM backups
./install.sh theme list       # list theme profiles and modes
./install.sh theme preview nocturne-crimson dark
./install.sh theme set nocturne-crimson light
./install.sh theme set nocturne-monochrome auto
./install.sh theme mode dark
nocturne doctor               # wrapper available at ~/.local/bin/nocturne
```

Existing conflicting configs are backed up under
`~/.local/state/nocturne/backups/<timestamp>/` with a `manifest.tsv`. Backup
rotation keeps the latest 10 snapshots by default and protects the active
snapshot and pre-restore snapshots. The installer stops before changing
anything if a target is not writable, if `XDG_CONFIG_HOME` is not the default
`~/.config`, or if it runs as root.

## Manual Setup

Without the installer, install the packages with pacman, link the core config
trees by hand, install the integration files, copy the default wallpaper, and
generate the theme files.

```bash
mkdir -p ~/.config ~/.config/systemd/user/niri.service.d ~/.local/bin
mkdir -p ~/.config/uwsm/env-niri.d ~/Pictures/Wallpapers
cp data/wallpapers/Ellen.png ~/Pictures/Wallpapers/Ellen.png
stow --no-folding -d stow -t "$HOME" -R niri noctalia alacritty
ln -s "$PWD/data/integration/niri.service.conf" \
  ~/.config/systemd/user/niri.service.d/nocturne.conf
ln -s "$PWD/data/integration/uwsm-niri-env.sh" \
  ~/.config/uwsm/env-niri.d/nocturne
ln -s "$PWD/data/integration/wrapper.sh" ~/.local/bin/alacritty
ln -s "$PWD/data/integration/wrapper.sh" ~/.local/bin/noctalia
./install.sh theme set nocturne-crimson dark
```

`theme set` also writes the GTK and Thunar CSS into `~/.config/gtk-3.0` and
`~/.config/gtk-4.0`. Install the SDDM theme files from `data/sddm/nocturne`
and `data/wallpapers/Ellen.png` into `/usr/share/sddm/themes/nocturne`, select
`Current=nocturne` in `/etc/sddm.conf.d/99-nocturne.conf`, and run
`sudo systemctl enable sddm.service` if setting up SDDM by hand.

Back up existing files before linking. Stow refuses to replace real files;
the installer instead moves conflicts into a backup snapshot and restores
managed links or removes managed blocks on uninstall. Remove config links with
`stow -d stow -t "$HOME" -D niri noctalia alacritty` and remove the matching
wrapper and drop-in separately when installing by hand. Native config paths
are never modified by Stow. Symlinked rc files are skipped rather than
replaced.

On a non-Arch distribution the installer skips package installation
automatically. Install the tools with your package manager, then run
`./install.sh`, or `./install.sh --skip-packages` to manage configs only.

## Project Structure

```text
.
├── README.md
├── CHANGELOG.md
├── LICENSE
├── install.sh
├── cli/
│   ├── bin/
│   │   └── nocturne
│   └── completions/
│       ├── nocturne.bash
│       ├── _nocturne
│       └── nocturne.fish
├── data/
│   ├── wallpapers/
│   │   └── Ellen.png
│   ├── sddm/
│   │   └── nocturne/
│   │       ├── Main.qml
│   │       ├── metadata.desktop
│   │       └── theme.conf
│   ├── integration/
│   │   ├── links.tsv
│   │   ├── legacy.tsv
│   │   ├── wrapper.sh
│   │   ├── fish-nocturne.fish
│   │   ├── niri.service.conf
│   │   └── uwsm-niri-env.sh
│   └── themes/
│       ├── nocturne-crimson/
│       │   ├── dark.theme
│       │   └── light.theme
│       └── nocturne-monochrome/
│           ├── dark.theme
│           └── light.theme
├── docs/
│   ├── releases/
│   │   └── v0.1.0.md
│   ├── setup.md
│   ├── keybinds.md
│   ├── theming.md
│   └── history.md
├── lib/
│   ├── common.sh, packages*.sh, aur.sh, backup.sh, prune.sh
│   ├── dotfiles*.sh, conflicts.sh, managed.sh, legacy.sh
│   ├── source-block*.sh, path-block*.sh
│   ├── restore*.sh, theme-core.sh, theme-state.sh, theme-render*.sh
│   ├── theme-runtime.sh, theme-preview.sh, theme-command.sh
│   ├── gtk-theme*.sh, sddm*.sh, wallpaper.sh
│   ├── doctor*.sh, update.sh, summary.sh, usage.sh, cli*.sh
│   └── profiles*.sh
├── stow/
│   ├── niri/
│   │   └── .config/nocturne/niri/config.kdl
│   ├── noctalia/
│   │   └── .config/nocturne/noctalia/
│   │       ├── config.toml
│   │       └── palettes/
│   │           ├── NocturneCrimson.json
│   │           └── NocturneMonochrome.json
│   ├── alacritty/
│   │   └── .config/nocturne/alacritty/alacritty.toml
│   └── optional starter trees not linked by the installer:
│       kitty/, ghostty/, foot/, wezterm/      terminal configs
│       bash/, zsh/, fish/                    shell starters
│       starship/, btop/, fastfetch/          CLI tool configs
│       zed/, code/, vscodium/, neovim/, helix/ editor configs
│       vim/, emacs/, sublime-text/           editor configs
├── tests/
│   ├── installer_test.sh
│   ├── theme_assets_test.py
│   └── theme_*_checks.py, theme_json_common.py
└── .github/
    ├── CODEOWNERS
    ├── CODE_OF_CONDUCT.md
    ├── CONTRIBUTING.md
    ├── FUNDING.yml
    ├── ISSUE_TEMPLATE/
    ├── PULL_REQUEST_TEMPLATE.md
    ├── SECURITY.md
    ├── dependabot.yml
    └── workflows/
        ├── ci.yml
        ├── pr-metadata.yml
        └── security.yml
```

## Common Commands

```bash
# Validate core configs from the repository
niri validate -c stow/niri/.config/nocturne/niri/config.kdl
noctalia config validate ./stow/noctalia/.config/nocturne/noctalia/config.toml
python3 tests/theme_assets_test.py

# Check and test the installer
for file in install.sh lib/*.sh cli/bin/nocturne cli/completions/nocturne.bash tests/installer_test.sh data/integration/wrapper.sh; do
  bash -n "$file"
done
shellcheck -x install.sh lib/*.sh cli/bin/nocturne cli/completions/nocturne.bash tests/installer_test.sh data/integration/wrapper.sh
fish -n cli/completions/nocturne.fish
if command -v zsh >/dev/null; then zsh -n cli/completions/_nocturne; fi
bash tests/installer_test.sh

# Preview, switch, or inspect the theme
./install.sh theme preview nocturne-crimson dark
./install.sh theme set nocturne-crimson light
./install.sh doctor
./install.sh --dry-run
./install.sh
```

## Code Conventions

- Niri config in KDL, Noctalia config in TOML, installer and libraries in Bash.
- Each component directory mirrors the home layout it links, for example
  `stow/alacritty/.config/nocturne/alacritty/alacritty.toml`. Managed configs
  install under `~/.config/nocturne/<component>/`; integration assets live in
  `data/integration/`.
- Generated theme files are written under `~/.local/state/nocturne/theme/`,
  never back into the repository. Shipped configs include or import them where
  the application supports it. GTK and Thunar CSS is also installed into
  `~/.config/gtk-3.0` and `~/.config/gtk-4.0`; the SDDM theme is installed
  system-wide under `/usr/share/sddm/themes/nocturne`.
- Bash uses `set -euo pipefail`, passes shellcheck, and is tested in
  `tests/installer_test.sh` with a sandboxed HOME.
- English only. No em dash, no emoji.
- One concern per function or section, comments explain why, not what.
- Machine-specific values use placeholders. Never commit personal data,
  personal wallpapers, tokens, or credentials. `data/wallpapers/Ellen.png` is
  the shipped default asset.

## Git Workflow

- Branch plus pull request, never commit to `main` directly.
- Conventional Commits: `feat:`, `fix:`, `docs:`, `chore:`, `refactor:`,
  `perf:`, `security:`.
- Every commit GPG signed as `Evren <contact@evreniel.com>`. No co-authors.
- Merge commits only, no squash, no rebase merges.

## Security

Report vulnerabilities privately, never through public issues. See
[.github/SECURITY.md](.github/SECURITY.md). The CI pipeline runs a Gitleaks
secret scan over the full history and a Trivy filesystem scan for HIGH and
CRITICAL findings on every push, pull request, and weekly schedule.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `niri validate` fails | Read the error line and column, check the KDL syntax |
| Installer exits during pacman | Fix the pacman error, rerun `./install.sh`; configs were not touched |
| Package still missing after install | Check the pacman output and repository mirror, then rerun |
| Stow or permission error | Run `./install.sh doctor`; fix root-owned files, then rerun as your user |
| Want old configs back | Run `./install.sh restore` or pick a snapshot from the backup list |
| Too many backup snapshots | Run `./install.sh prune 10` or set `--backup-retention` |
| `nocturne` command not found | Open a new shell or source your rc file so `~/.local/bin` is on `PATH` |
| AUR helper install fails | Install `base-devel` and `git`, or install `paru` or `yay` manually, then rerun |
| Saved profile should be reused | Run `./install.sh --profile <name>` or name it `default` so `update` loads it |
| Noctalia bar missing | Confirm `spawn-at-startup "noctalia"` is active in `config.kdl` |
| Launcher does not open | Check the `Mod+Space` bind and `noctalia msg --help` |
| Screen sharing broken | Install `xdg-desktop-portal-gnome` and restart the session |
| X11 apps do not start | Install `xwayland-satellite`, Niri launches it automatically |
| No audio or OSD volume | Enable `pipewire.socket`, `pipewire-pulse.socket`, and `wireplumber.service` as user units |
| Theme colors do not change | Run `./install.sh theme set <profile> <mode>` inside the session, then save `config.kdl` or restart Niri |
| Wallpaper stays on an old image | Rerun `./install.sh --skip-packages` to replace `~/Pictures/Wallpapers/Ellen.png` and clear saved Noctalia wallpaper overrides |
| Noctalia did not switch palette | Check `./install.sh theme` for Noctalia runtime status and rerun `./install.sh theme set` while Noctalia is running |
| A terminal or Neovim/Vim keeps old colors | Check `./install.sh theme` lists all ten generated files, rerun `theme set`, and confirm the shipped include or import line is unchanged |
| Thunar ignores the Nocturne theme | Run `./install.sh theme set nocturne-crimson dark`, then restart Thunar; check `~/.config/gtk-3.0/thunar.css` and `~/.config/gtk-4.0/thunar.css` |
| SDDM shows the old theme or fails to start | Run `./install.sh --skip-packages` with `sddm` installed, check `/etc/sddm.conf.d/99-nocturne.conf`, and confirm `systemctl status sddm.service` |
| Existing shell rc settings disappeared | Nocturne appends the managed PATH block without deleting rc content; check that a symlinked rc file was not skipped |

## Credits

Nocturne Crimson is inspired by Ellen Joe from Zenless Zone Zero, a favorite
character of the repository owner, Evren (`evreniel`).

## License

[MIT](LICENSE), copyright Evren.

## Contact

- [Instagram](https://instagram.com/evreniel)
- [Email](mailto:contact@evreniel.com)
