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
  terminal, TUI, and GTK/Thunar theme files in sync from one set of color
  tokens, with dark, light, and auto modes. The generated set covers six
  files: Niri, Kitty, GTK/Thunar CSS, btop theme, and htop config.
- **The installer** checks a fixed package set, installs what is missing,
  backs up conflicting files, copies the managed configs and integration files
  into the home directory as regular files, installs the Niri systemd drop-in,
  UWSM environment file, `nocturne` CLI wrapper, and Fish completion, sets the
  login shell to Fish, installs the animated default wallpaper to
  `~/Pictures/Wallpapers/Ellen.mp4` with the static `Ellen.png` fallback and
  a focus-aware pause daemon, applies the GTK and Thunar CSS, installs and
  enables the Nocturne SDDM
  login theme, and provisions the mandatory OpenCode harness: Caveman, RTK,
  Ponytail, and the curated 27-skill set.

`./install.sh` handles a minimal Arch install or an existing desktop. It checks
package state with commands and `pacman -T`, so a package installed under a
different name, such as `noctalia-git` providing `noctalia`, is left alone.
When packages are already present, no pacman install transaction is started.
Setup still uses sudo for the SDDM theme, service installation, and login shell
change. Setup is non-interactive and always installs the same fixed package
set: 17 core packages, 103 official packages, and 7 AUR packages
(`brave-origin-bin`, `dxvk-bin`, `feroxbuster`, `ffuf`, `mpvpaper`,
`proton-ge-custom-bin`, `suricata`), for 127 mandatory packages plus the
conditional `noto-fonts` fallback. The full list is in
[Setup](docs/setup.md#dependencies). The installer uses an installed `paru` or
`yay` helper automatically, and bootstraps `paru` when neither is present.

The installer copies eight dotfile components: `niri`, `noctalia`, `kitty`,
`fish`, `starship`, `fastfetch`, `btop`, and `opencode`, plus an `htop` wrapper
whose config is generated in the theme state directory. The `opencode`
component installs `cli.json`, the Ponytail `config.json`, and the `caveman`
wrapper; the harness setup also merges `~/.config/opencode/opencode.json`,
installs Caveman and RTK with their OpenCode plugins, and replaces global
OpenCode skills with the 27 mandatory skills. The `zed` config tree remains an
optional reference that Nocturne does not copy. The `stow/` directory name is
historical: it is the source tree copied by the installer, and Nocturne does
not depend on GNU Stow. The system Bash package and kernel TTY remain untouched
as the Linux baseline; setup only changes the user's login shell to Fish and
records the previous shell for uninstall.

The dotfile layer uses an isolated copy layout for the desktop components.
Managed configs are copied as regular files under
`~/.config/nocturne/<component>/`, so native locations such as
`~/.config/niri`, `~/.config/noctalia`, `~/.config/kitty`, and
`~/.config/fish/config.fish` stay untouched. The copies are independent of the
repository checkout: deleting or moving the local clone does not break the
installed configuration. Noctalia, Kitty, Starship, Fastfetch, btop, and htop
get small wrapper files in `~/.local/bin` that point them at the isolated
config paths, and Fish loads its isolated config through
`~/.config/fish/conf.d/nocturne.fish`. Niri reads its config through
`~/.config/systemd/user/niri.service.d/nocturne.conf` and
`~/.config/uwsm/env-niri.d/nocturne` for UWSM sessions. OpenCode uses native
paths instead: `~/.config/opencode/opencode.json` is backed up and merged in
place, `~/.config/opencode/cli.json` and `~/.config/ponytail/config.json` are
managed copies, and `~/.config/opencode/skills` holds the mandatory skills.
OpenCode session data under `~/.local/share/opencode` is never touched.
Conflicting files or old symlinks at target paths are backed up before copies
are installed, and any copy or validation failure rolls the previous configs
back. Managed file
hashes are recorded in `~/.local/state/nocturne/managed-files.tsv` so uninstall
removes unchanged installed files and preserves files edited by the user.
Theme switching writes six generated theme files under
`~/.local/state/nocturne/theme/`: Niri colors, Kitty colors, GTK and Thunar
CSS, the btop theme (`nocturne.theme`), and the htop config (`htoprc`). The
CSS is copied into `~/.config/gtk-3.0` and `~/.config/gtk-4.0` with backup and
restore. The SDDM theme lives in `/usr/share/sddm/themes/nocturne` and is
selected in
`/etc/sddm.conf.d/99-nocturne.conf`. Setup removes historical Nocturne-layout
symlinks and legacy v0.1.0 shell blocks before installing. Fish adds
`~/.local/bin` to `PATH` and runs the Fastfetch greeting on interactive
startup; setup does not append PATH blocks to Bash or Zsh rc files.

## Tech Stack

- Niri 26.04 - scrollable-tiling Wayland compositor, KDL config
- Noctalia 5.x - native Wayland shell, TOML config
- Bash - untouched system baseline and installer, manager, and CLI wrapper
  language, strict mode, shellcheck clean
- Kitty - default terminal (`Mod+T`), colors imported from the generated theme
- Fish - default login and interactive shell, with Starship, fzf, zoxide, and
  optional direnv integration
- Fastfetch - required startup summary with the Ellen Joe portrait and
  Nocturne Crimson info card
- btop and htop - TUI system monitors using generated Nocturne themes
- Starship - prompt using an ANSI-named palette that follows the terminal theme
- Thunar - installed file manager, themed with generated GTK 3 and GTK 4 CSS
- SDDM - display manager running the static Nocturne Crimson login theme
- Nocturne Crimson - default theme with dark, light, and auto modes
- Swaylock - default screen lock (`Super+Alt+L`)
- PipeWire and WirePlumber - audio for volume keys and Noctalia OSD
- paru or yay - AUR helper for the fixed AUR packages, auto-detected;
  `paru` is bootstrapped automatically when neither helper is installed
- OpenCode with Caveman, RTK, and Ponytail - mandatory coding harness,
  installed from upstream latest with local proxy compression, command-output
  filtering, and the 27-skill Lean Core set

## Quick Start

Arch Linux, from a minimal install:

```bash
sudo pacman -S --needed git
git clone https://github.com/evreniel/nocturne.git ~/nocturne
cd ~/nocturne
./install.sh
```

`./install.sh` installs the missing core, official, and AUR packages, copies
the `niri`, `noctalia`, `kitty`, `fish`, `starship`, `fastfetch`, `btop`, and
`opencode` configs plus the `htop` wrapper, validates the core configs,
installs the CLI wrapper, application wrappers, and Fish completion, installs
Caveman, RTK, and Ponytail plus the 27 mandatory OpenCode skills, sets the
login shell to Fish, resets the theme to default
`nocturne-crimson` dark, installs the GTK and
Thunar CSS, installs the default animated wallpaper as
`~/Pictures/Wallpapers/Ellen.mp4` from `data/wallpapers/Ellen.mp4` with
`Ellen.png` as the static fallback, writes the Noctalia mpvpaper default
assignment, installs the focus-aware wallpaper pause daemon, installs the
Nocturne SDDM theme under
`/usr/share/sddm/themes/nocturne`, selects it in
`/etc/sddm.conf.d/99-nocturne.conf`, and enables `sddm.service`. Every setup
run overwrites any saved theme profile or mode, replaces the wallpaper files
and saved Noctalia wallpaper overrides, and refreshes the GTK/Thunar and SDDM
themes. Switch themes with `./install.sh theme set` afterward. If any package
is missing it runs one `sudo pacman -Syu --needed --noconfirm` transaction,
which upgrades the full system as Arch requires. On an already provisioned
machine the package step is skipped; the SDDM theme and login shell steps still
use privilege escalation when needed.

Core packages managed by the installer:

- `niri`, `noctalia`, `uwsm`, `sddm`, `thunar`
- `kitty`, `fish`, `fastfetch`, `swaylock`, `xwayland-satellite`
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
./install.sh                  # install packages, copy configs, reset theme and wallpaper, install SDDM theme, set login shell to Fish
./install.sh doctor           # read-only package, config, service, and backup report
./install.sh --dry-run        # show the plan without changing anything
./install.sh --skip-packages  # dotfiles, OpenCode harness and skills, theme, wallpaper, SDDM, and login shell
./install.sh --profile workstation
./install.sh --save-profile workstation
./install.sh profile list     # list saved profiles
./install.sh profile show workstation
./install.sh profile delete workstation
./install.sh update           # git pull --ff-only and reapply configs
./install.sh prune 10         # rotate backups, keeping the latest 10
./install.sh restore          # restore the latest backup snapshot
./install.sh restore <name>   # restore a specific snapshot
./install.sh uninstall        # remove managed files, restore GTK/SDDM backups and login shell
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

Without the installer, install the packages with pacman, copy the core config
trees by hand, install the integration files, copy the default wallpaper, and
generate the theme files.

```bash
mkdir -p ~/.config/nocturne ~/.config/systemd/user/niri.service.d \
  ~/.config/uwsm/env-niri.d ~/.config/fish/conf.d ~/.local/bin \
  ~/.local/state/nocturne ~/Pictures/Wallpapers
cp -a stow/niri/.config/nocturne/niri ~/.config/nocturne/
cp -a stow/noctalia/.config/nocturne/noctalia ~/.config/nocturne/
cp -a stow/kitty/.config/nocturne/kitty ~/.config/nocturne/
cp -a stow/fish/.config/nocturne/fish ~/.config/nocturne/
cp -a stow/starship/.config/nocturne/starship ~/.config/nocturne/
cp -a stow/fastfetch/.config/nocturne/fastfetch ~/.config/nocturne/
cp data/wallpapers/Ellen.png ~/Pictures/Wallpapers/Ellen.png
cp data/wallpapers/Ellen.mp4 ~/Pictures/Wallpapers/Ellen.mp4
cp data/integration/niri.service.conf \
  ~/.config/systemd/user/niri.service.d/nocturne.conf
cp data/integration/uwsm-niri-env.sh \
  ~/.config/uwsm/env-niri.d/nocturne
cp data/integration/wrapper.sh ~/.local/bin/kitty
cp data/integration/wrapper.sh ~/.local/bin/noctalia
cp data/integration/wrapper.sh ~/.local/bin/starship
cp data/integration/wrapper.sh ~/.local/bin/fastfetch
chmod 755 ~/.local/bin/kitty ~/.local/bin/noctalia \
  ~/.local/bin/starship ~/.local/bin/fastfetch
cp data/integration/fish-nocturne.fish \
  ~/.config/fish/conf.d/nocturne.fish
cp cli/bin/nocturne ~/.local/bin/nocturne
chmod 755 ~/.local/bin/nocturne
printf '%s\n' "$PWD" > ~/.local/state/nocturne/root
chsh -s "$(command -v fish)" "$USER"
./install.sh theme set nocturne-crimson dark
```

`theme set` also writes the GTK and Thunar CSS into `~/.config/gtk-3.0` and
`~/.config/gtk-4.0`. The shipped Noctalia config enables the `mpvpaper` plugin
and points its video directory at `~/Pictures/Wallpapers`; assign
`~/Pictures/Wallpapers/Ellen.mp4` in the plugin picker or let
`./install.sh --skip-packages` write the default mpvpaper assignment. Install
the SDDM theme files from `data/sddm/nocturne`
and `data/wallpapers/Ellen.png` into `/usr/share/sddm/themes/nocturne`, select
`Current=nocturne` in `/etc/sddm.conf.d/99-nocturne.conf`, and run
`sudo systemctl enable sddm.service` if setting up SDDM by hand.

Back up existing files before copying. The installer moves conflicts into a
backup snapshot before installing and removes unchanged managed copies on
uninstall. Remove copied configs and integration files separately when
installing by hand. Native config paths such as `~/.config/niri`,
`~/.config/noctalia`, `~/.config/kitty`, and `~/.config/fish/config.fish` are
never modified. Symlinked rc files and shell configs are skipped rather than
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
│       └── nocturne.fish
├── data/
│   ├── wallpapers/
│   │   ├── Ellen.png
│   │   └── Ellen.mp4
│   ├── sddm/
│   │   └── nocturne/
│   │       ├── Main.qml
│   │       ├── metadata.desktop
│   │       └── theme.conf
│   ├── integration/
│   │   ├── links.tsv
│   │   ├── legacy.tsv
│   │   ├── wrapper.sh
│   │   ├── wallpaper-focus.py
│   │   ├── fish-nocturne.fish
│   │   ├── niri.service.conf
│   │   ├── htoprc.layout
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
│   ├── dotfiles*.sh, conflicts.sh, managed*.sh, legacy.sh
│   ├── rc-block.sh, shell-block-cleanup.sh, default-shell.sh
│   ├── restore*.sh, theme-core.sh, theme-state.sh, theme-render*.sh
│   ├── theme-runtime.sh, theme-preview.sh, theme-command.sh
│   ├── gtk-theme*.sh, sddm*.sh, wallpaper*.sh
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
│   ├── kitty/
│   │   └── .config/nocturne/kitty/kitty.conf
│   ├── fish/
│   │   └── .config/nocturne/fish/config.fish
│   ├── starship/
│   │   └── .config/nocturne/starship/starship.toml
│   ├── fastfetch/
│   │   └── .config/nocturne/fastfetch/
│   │       ├── config.jsonc
│   │       └── ellen-joe.ans
│   ├── btop/
│   │   └── .config/nocturne/btop/btop.conf
│   └── zed/                                  optional reference config only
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
for file in install.sh lib/*.sh cli/bin/nocturne tests/installer_test.sh data/integration/wrapper.sh data/integration/uwsm-niri-env.sh; do
  bash -n "$file"
done
shellcheck -x install.sh lib/*.sh cli/bin/nocturne tests/installer_test.sh data/integration/wrapper.sh data/integration/uwsm-niri-env.sh
for file in cli/completions/nocturne.fish stow/fish/.config/nocturne/fish/config.fish data/integration/fish-nocturne.fish; do
  fish -n "$file"
done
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
- Each component directory mirrors the home layout it installs, for example
  `stow/kitty/.config/nocturne/kitty/kitty.conf`. Managed configs are copied to
  `~/.config/nocturne/<component>/`; integration assets live in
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
  personal wallpapers, tokens, or credentials. `data/wallpapers/Ellen.png` and
  `data/wallpapers/Ellen.mp4` are the shipped default assets.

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
| Config copy or permission error | Run `./install.sh doctor`; fix root-owned files, then rerun as your user |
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
| Wallpaper stays on an old image | Rerun `./install.sh --skip-packages` to replace `~/Pictures/Wallpapers/Ellen.png` and `Ellen.mp4`, clear saved Noctalia wallpaper overrides, and rewrite the mpvpaper default assignment |
| Animated wallpaper does not start | Confirm `mpvpaper` is installed, `~/.local/state/noctalia/mpvpaper/assignments.json` points to `~/Pictures/Wallpapers/Ellen.mp4`, and restart Noctalia or the session |
| Animated wallpaper keeps running with a focused app | Check `~/.local/bin/nocturne-wallpaper-focus` is running, Niri started it with `spawn-sh-at-startup`, and `~/.config/nocturne/noctalia/config.toml` keeps `auto_pause = "off"`; restart the Niri session after applying the config |
| Noctalia did not switch palette | Check `./install.sh theme` for Noctalia runtime status and rerun `./install.sh theme set` while Noctalia is running |
| A terminal, btop, or htop keeps old colors | Check `./install.sh theme` lists all six generated files, rerun `theme set`, and confirm the shipped wrapper and include lines are unchanged |
| Thunar ignores the Nocturne theme | Run `./install.sh theme set nocturne-crimson dark`, then restart Thunar; check `~/.config/gtk-3.0/thunar.css` and `~/.config/gtk-4.0/thunar.css` |
| SDDM shows the old theme or fails to start | Run `./install.sh --skip-packages` with `sddm` installed, check `/etc/sddm.conf.d/99-nocturne.conf`, and confirm `systemctl status sddm.service` |
| Login shell is still Bash | Check `getent passwd "$USER"`; setup warns when `chsh` is unavailable or non-interactive privilege fails. Run `chsh -s "$(command -v fish)" "$USER"` (with sudo or doas when needed), then log out and back in |
| Fish cannot find `~/.local/bin` | Check that `~/.config/fish/conf.d/nocturne.fish` exists and that `~/.config/nocturne/fish/config.fish` contains `fish_add_path --global $HOME/.local/bin`, then open a new Fish session |
| Fastfetch greeting does not appear | Confirm the `fastfetch` package is installed, `~/.local/bin/fastfetch` exists, and `~/.config/nocturne/fish/config.fish` defines `fish_greeting` |
| Legacy Nocturne shell blocks remain | Rerun `./install.sh --skip-packages`; setup removes v0.1.0 path and source blocks from `~/.bashrc`, `~/.zshrc`, and `~/.config/fish/conf.d/nocturne-path.fish`, and cleans legacy shell state and backups. Symlinked rc files are skipped |

## Credits

Nocturne Crimson is inspired by Ellen Joe from Zenless Zone Zero, a favorite
character of the repository owner, Evren (`evreniel`).

## License

[MIT](LICENSE), copyright Evren.

## Contact

- [Instagram](https://instagram.com/evreniel)
- [Email](mailto:contact@evreniel.com)
