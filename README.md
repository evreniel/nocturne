<div align="center">

# Nocturne - Monochrome Niri and Noctalia Dotfiles

![License](https://img.shields.io/badge/license-MIT-lightgrey)
![Niri](https://img.shields.io/badge/niri-26.04-lightgrey)
![Noctalia](https://img.shields.io/badge/noctalia-5.x-lightgrey)

A clean, keyboard driven Wayland desktop built on the Niri scrollable-tiling
compositor and the Noctalia shell, tuned down to black, white, and grey.

</div>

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
- [License](#license)
- [Contact](#contact)

## Documentation

- [Setup](docs/setup.md) - dependencies, install, and first session
- [Keybinds](docs/keybinds.md) - full shortcut reference
- [Theming](docs/theming.md) - monochrome palette and blur notes
- [History](docs/history.md) - where this repository came from

## Architecture Overview

Nocturne is a two-layer desktop setup:

- **Niri** manages windows in scrollable columns and owns the keybinds.
- **Noctalia** renders the shell layer: bar, launcher, control center,
  notifications, lock screen, wallpaper, and OSD.
- **GNU Stow** symlinks both config trees into `~/.config` without touching the
  repository layout.

Everything talks over standard Wayland protocols plus Noctalia IPC messages
bound from the Niri config, so the compositor and the shell stay separate and
replaceable.

## Tech Stack

- Niri 26.04 - scrollable-tiling Wayland compositor, KDL config
- Noctalia 5.x - native Wayland shell, TOML config
- GNU Stow - dotfile symlink manager
- Alacritty - default terminal (`Mod+T`)
- Swaylock - default screen lock (`Super+Alt+L`)

## Quick Start

Prerequisites on Arch Linux:

```bash
sudo pacman -Syu
sudo pacman -S --needed niri noctalia xwayland-satellite alacritty swaylock stow \
  xdg-desktop-portal-gnome xdg-desktop-portal-gtk
```

Install the dotfiles:

```bash
git clone https://github.com/evreniel/nocturne.git ~/nocturne
cd ~/nocturne
./install.sh
```

Start the session:

```bash
# From a TTY, or pick Niri in your display manager
uwsm start niri-session
```

## Manual Setup

Without Stow, symlink the two trees by hand:

```bash
mkdir -p ~/.config
ln -sfn ~/nocturne/niri/.config/niri ~/.config/niri
ln -sfn ~/nocturne/noctalia/.config/noctalia ~/.config/noctalia
```

Back up any existing config first. Stow will refuse to overwrite a real file
with a symlink, the manual commands above will not.

## Project Structure

```text
.
├── README.md
├── LICENSE
├── install.sh
├── docs/
│   ├── setup.md
│   ├── keybinds.md
│   ├── theming.md
│   └── history.md
├── niri/
│   └── .config/niri/config.kdl
├── noctalia/
│   └── .config/noctalia/config.toml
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
```

## Common Commands

```bash
# Validate the configs
niri validate -c niri/.config/niri/config.kdl
noctalia config validate ./noctalia/.config/noctalia/config.toml
bash -n install.sh

# Apply after editing
stow -t "$HOME" -R niri noctalia

# Restore your own files, remove the symlinks
stow -t "$HOME" -D niri noctalia
```

## Code Conventions

- Niri config in KDL, Noctalia config in TOML, installer in Bash.
- English only. No em dash, no emoji.
- One concern per section, comments explain why, not what.
- Machine-specific values use placeholders. Never commit personal data.

## Git Workflow

- Branch plus pull request, never commit to `main` directly.
- Conventional Commits: `feat:`, `fix:`, `docs:`, `chore:`, `refactor:`,
  `perf:`, `security:`.
- Every commit GPG signed as `Evren <contact@evreniel.com>`. No co-authors.
- Merge commits only, no squash, no rebase merges.

## Security

Report vulnerabilities privately, never through public issues. See
[.github/SECURITY.md](.github/SECURITY.md). The CI pipeline runs a secret scan
over the full history on every push.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `niri validate` fails | Read the error line and column, check the KDL syntax |
| Noctalia bar missing | Confirm `spawn-at-startup "noctalia"` is active in `config.kdl` |
| Launcher does not open | Check the `Mod+Space` bind and `noctalia msg --help` |
| Screen sharing broken | Install `xdg-desktop-portal-gnome` and restart the session |
| X11 apps do not start | Install `xwayland-satellite`, Niri launches it automatically |
| Stow refuses to install | Back up the existing file, then rerun `./install.sh` |

## License

[MIT](LICENSE), copyright Evren.

## Contact

- [Instagram](https://instagram.com/evreniel)
- [Email](mailto:contact@evreniel.com)
