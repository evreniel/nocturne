<div align="center">

# Nocturne - Crimson Niri and Noctalia Dotfiles

![License](https://img.shields.io/badge/license-MIT-lightgrey)
![Niri](https://img.shields.io/badge/niri-26.04-lightgrey)
![Noctalia](https://img.shields.io/badge/noctalia-5.x-lightgrey)

A clean, keyboard driven Wayland desktop built on the Niri scrollable-tiling
compositor and the Noctalia shell, styled in ink, ivory, cool grey, crimson,
and subtle shark teal. An optional monochrome profile is included, along with
optional config trees for 18 terminals, shells, CLI tools, and editors.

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
- [Credits](#credits)
- [License](#license)
- [Contact](#contact)

## Documentation

- [Setup](docs/setup.md) - packages, install, backup, restore, and first session
- [Keybinds](docs/keybinds.md) - full shortcut reference
- [Theming](docs/theming.md) - Nocturne Crimson, monochrome profile, and theme switching
- [History](docs/history.md) - where this repository came from

## Architecture Overview

Nocturne has four layers:

- **Niri** manages windows in scrollable columns and owns the keybinds.
- **Noctalia** renders the shell layer: bar, launcher, control center,
  notifications, lock screen, wallpaper, and OSD.
- **The theme system** keeps Noctalia, the Niri focus ring, terminals, and
  editors in sync from one set of color tokens, with dark, light, and auto
  modes. Terminals, Neovim, and Vim read generated colors from local state;
  Zed, Helix, Emacs, Sublime Text, VS Code, and VSCodium use static Nocturne
  Crimson dark theme files or color customizations.
- **The installer** checks packages, installs what is missing, backs up
  conflicting files, links the selected managed config trees with GNU Stow,
  and installs command wrappers, shell integrations, the Niri systemd drop-in,
  the `nocturne` CLI wrapper, and shell completions.

`./install.sh` handles a minimal Arch install or an existing desktop. It checks
package state with commands and `pacman -T`, so a package installed under a
different name, such as `noctalia-git` providing `noctalia`, is left alone.
When packages are already present, no pacman install transaction is started and
sudo is not invoked. On a TTY it opens an interactive wizard for package and
component selection; core packages are always checked and optional packages
start unselected. A catalog of 21 groups and 132 packages includes 8 AUR
entries. The installer uses an installed `paru` or `yay` helper automatically,
and bootstraps `paru` when neither is present.

`data/catalog/components.tsv` defines 21 dotfile components: the core desktop
(`niri`, `noctalia`, `alacritty`) and 18 optional components. A component is
available when its package is installed or selected in the same run, or its
command exists; the core components are always available. Core defaults select
only `niri`, `noctalia`, and `alacritty`. Select optional components explicitly
with `--components`, or pick them in the wizard after selecting their packages.
The optional set covers terminals (`kitty`, `ghostty`, `foot`, `wezterm`),
shells (`bash`, `zsh`, `fish`), CLI tools (`starship`, `btop`, `fastfetch`),
and editors (`zed`, `code`, `vscodium`, `neovim`, `helix`, `vim`, `emacs`,
`sublime-text`).

The dotfile layer uses a hybrid isolation layout. Managed configs live under
`~/.config/nocturne/<component>/` and are linked individually with
`stow --no-folding`, so native locations such as `~/.config/niri`,
`~/.config/noctalia`, `~/.config/alacritty`, and `~/.bashrc` stay untouched.
Selected applications get small wrappers in `~/.local/bin` that point them at
the isolated config path. Niri reads its config through
`~/.config/systemd/user/niri.service.d/nocturne.conf`. Bash and zsh get
managed source blocks in their native rc files, and fish uses
`~/.config/fish/conf.d/nocturne.fish`. Conflicting target files and symlinks
are backed up before linking, and any stow or validation failure rolls the
previous configs back. Theme switching writes eight generated color files
under `~/.local/state/nocturne/theme/`, so the repository stays untouched.
Setup also adds a managed `~/.local/bin` PATH block, links the `nocturne`
wrapper plus bash, zsh, and fish completions, and removes historical
Nocturne-layout symlinks before linking.

## Tech Stack

- Niri 26.04 - scrollable-tiling Wayland compositor, KDL config
- Noctalia 5.x - native Wayland shell, TOML config
- GNU Stow - dotfile symlink manager
- Bash - installer, manager, and CLI wrapper, strict mode, shellcheck clean
- Alacritty - default terminal (`Mod+T`), colors imported from the generated theme
- Nocturne Crimson - default theme with dark, light, and auto modes
- Optional configs - starters for 4 more terminals, Bash/Zsh/Fish, Starship,
  btop, fastfetch, and 8 editors, linked only when selected
- Swaylock - default screen lock (`Super+Alt+L`)
- PipeWire and WirePlumber - audio for volume keys and Noctalia OSD
- paru or yay - AUR helper for optional catalog entries, auto-detected;
  `paru` is bootstrapped automatically when neither helper is installed

## Quick Start

Arch Linux, from a minimal install:

```bash
sudo pacman -S --needed git
git clone https://github.com/evreniel/nocturne.git ~/nocturne
cd ~/nocturne
./install.sh
```

On a TTY, `./install.sh` opens the interactive wizard for package groups,
individual packages, and dotfile components. The full-screen
picker uses the Nocturne Crimson palette with an Ellen Joe inspired shark-fin
banner: arrows or `j`/`k` move, `Space` toggles, `A` toggles all in
multi-select lists, `Enter` confirms, typing filters packages, and `Esc` or
`Q` aborts without changes. Core packages are always checked and optional
packages start unselected. Use `--no-wizard` for
the core defaults, or pass selection flags or a saved profile. `./install.sh`
installs the missing official packages from the core list below, links the
configs, validates them, installs the CLI wrapper and PATH blocks, and
generates the default theme files. If any package is missing it runs one
`sudo pacman -Syu --needed --noconfirm` transaction, which upgrades the full
system as Arch requires. On an already provisioned machine the package step is
skipped.

Core packages managed by the installer:

- `niri`, `noctalia`, `stow`, `uwsm`
- `alacritty`, `swaylock`, `xwayland-satellite`
- `xdg-desktop-portal`, `xdg-desktop-portal-gnome`, `xdg-desktop-portal-gtk`
- `pipewire`, `pipewire-pulse`, `wireplumber`, `playerctl`
- `noto-fonts`, only when no fonts are installed

Optional packages are listed in `./install.sh catalog`: 21 groups, 132
packages, and 8 AUR entries marked `[AUR]`. Select them in the wizard or with
`--packages` and `--groups`. Component configs for terminals,
shells, CLI tools, and editors are optional and ship in their own component
trees; select them with `--components` or the wizard. Profiles saved with
`--save-profile` or the wizard live in `~/.config/nocturne/install.conf`.

Start the session after setup:

```bash
# From a TTY, or pick Niri in your display manager
uwsm start niri-session
```

Installer commands:

```bash
./install.sh                  # interactive setup on a TTY, headless otherwise
./install.sh doctor           # read-only package, config, service, and backup report
./install.sh --dry-run        # show the plan without changing anything
./install.sh --skip-packages  # dotfiles, CLI, and theme only
./install.sh catalog          # list package groups and packages
./install.sh catalog browser  # search the catalog by name or description
./install.sh --wizard         # force the interactive wizard
./install.sh --packages kitty,starship --components core,kitty,starship
./install.sh --components all     # core, bash, and any installed or selected optional component
./install.sh --profile workstation
./install.sh --save-profile workstation
./install.sh profile list     # list saved profiles
./install.sh profile show workstation
./install.sh profile delete workstation
./install.sh update           # git pull --ff-only and reapply configs
./install.sh prune 10         # rotate backups, keeping the latest 10
./install.sh restore          # restore the latest backup snapshot
./install.sh restore <name>   # restore a specific snapshot
./install.sh uninstall        # remove Nocturne symlinks and shell blocks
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

Without the installer, install the packages with pacman, link the config trees
by hand, install the integration files you want, and generate the theme files.
For the full integration set, use `./install.sh`; the manual path below only
links the core config trees.

```bash
mkdir -p ~/.config ~/.config/systemd/user/niri.service.d ~/.local/bin
stow --no-folding -d stow -t "$HOME" -R niri noctalia alacritty
ln -s "$PWD/data/integration/niri.service.conf" \
  ~/.config/systemd/user/niri.service.d/nocturne.conf
ln -s "$PWD/data/integration/wrapper.sh" ~/.local/bin/alacritty
ln -s "$PWD/data/integration/wrapper.sh" ~/.local/bin/noctalia
./install.sh theme set nocturne-crimson dark
```

Optional component directories use their component IDs as Stow package names.
`data/integration/links.tsv` maps each selected component to its wrapper,
drop-in, or fish entry point. For example, to add Kitty, Bash, and Neovim
after installing their packages:

```bash
stow --no-folding -d stow -t "$HOME" -R kitty bash neovim
ln -s "$PWD/data/integration/wrapper.sh" ~/.local/bin/kitty
ln -s "$PWD/data/integration/wrapper.sh" ~/.local/bin/nvim
printf '\n# >>> nocturne source >>>\nif [ -r "$HOME/.config/nocturne/bash/bashrc" ]; then . "$HOME/.config/nocturne/bash/bashrc"; fi\n# <<< nocturne source <<<\n' >> ~/.bashrc
```

Back up existing files before linking. Stow refuses to replace real files;
the installer instead moves conflicts into a backup snapshot and restores
managed links or removes managed blocks on uninstall. Remove config links with
`stow -d stow -t "$HOME" -D` followed by the same package names, and remove the
matching wrapper, drop-in, or shell block separately when installing by hand.
Native config paths are never modified by Stow. Shell source blocks append to
existing rc files without deleting user content, and symlinked rc files are
skipped rather than replaced.

On a non-Arch distribution the installer skips package installation
automatically. Install the tools with your package manager, then run
`./install.sh`, or `./install.sh --skip-packages` to manage configs only.

## Project Structure

```text
.
├── README.md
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
│   ├── catalog/
│   │   ├── groups.tsv
│   │   ├── packages.tsv
│   │   └── components.tsv
│   ├── integration/
│   │   ├── links.tsv
│   │   ├── legacy.tsv
│   │   ├── wrapper.sh
│   │   ├── fish-nocturne.fish
│   │   └── niri.service.conf
│   └── themes/
│       ├── nocturne-crimson/
│       │   ├── dark.theme
│       │   └── light.theme
│       └── nocturne-monochrome/
│           ├── dark.theme
│           └── light.theme
├── docs/
│   ├── setup.md
│   ├── keybinds.md
│   ├── theming.md
│   └── history.md
├── lib/
│   ├── common.sh, catalog*.sh, selection*.sh, profiles*.sh
│   ├── packages*.sh, aur.sh, backup.sh, prune.sh
│   ├── dotfiles*.sh, conflicts.sh, managed.sh, legacy.sh
│   ├── source-block*.sh, path-block*.sh
│   ├── restore*.sh, theme-core.sh, theme-state.sh, theme-render*.sh
│   ├── theme-runtime.sh, theme-preview.sh, theme-command.sh
│   ├── tui*.sh, wizard*.sh
│   ├── doctor*.sh, update.sh, summary.sh, usage.sh, cli*.sh
│   └── components.sh, aur.sh, profiles*.sh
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
│   ├── kitty/, ghostty/, foot/, wezterm/       optional terminal configs
│   ├── bash/, zsh/, fish/                      optional shell starters
│   ├── starship/, btop/, fastfetch/            optional CLI tool configs
│   ├── zed/, code/, vscodium/, neovim/, helix/ optional editor configs
│   └── vim/, emacs/, sublime-text/             optional editor configs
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
# Validate configs from the repository
niri validate -c stow/niri/.config/nocturne/niri/config.kdl
noctalia config validate ./stow/noctalia/.config/nocturne/noctalia/config.toml
python3 tests/theme_assets_test.py

# Check optional configs when their tools are installed
bash -n stow/bash/.config/nocturne/bash/bashrc
zsh -n stow/zsh/.config/nocturne/zsh/zshrc
fish -n stow/fish/.config/nocturne/fish/config.fish data/integration/fish-nocturne.fish
luac -p stow/neovim/.config/nocturne/neovim/init.lua stow/wezterm/.config/nocturne/wezterm/wezterm.lua
STARSHIP_CONFIG="$PWD/stow/starship/.config/nocturne/starship/starship.toml" starship print-config >/dev/null
fastfetch -c stow/fastfetch/.config/nocturne/fastfetch/config.jsonc --format json >/dev/null
foot --check-config -c stow/foot/.config/nocturne/foot/foot.ini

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
  `stow/kitty/.config/nocturne/kitty/kitty.conf` or
  `stow/bash/.config/nocturne/bash/bashrc`. All selected configs install
  under `~/.config/nocturne/<component>/`; integration assets live in `data/integration/`.
- Generated theme files are written under `~/.local/state/nocturne/theme/`,
  never back into the repository. Shipped configs include or import them where
  the application supports it.
- Bash uses `set -euo pipefail`, passes shellcheck, and is tested in
  `tests/installer_test.sh` with a sandboxed HOME.
- English only. No em dash, no emoji.
- One concern per function or section, comments explain why, not what.
- Machine-specific values use placeholders. Never commit personal data,
  wallpapers, tokens, or credentials.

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
| Noctalia did not switch palette | Check `./install.sh theme` for Noctalia runtime status and rerun `./install.sh theme set` while Noctalia is running |
| Optional component is disabled or skipped | Install its package or select it with `--packages` in the same run, then select the component with `--components` or the wizard |
| A terminal or Neovim/Vim keeps old colors | Check `./install.sh theme` lists all eight generated files, rerun `theme set`, and confirm the shipped include or import line is unchanged |
| An editor uses its default theme | Zed, Helix, Emacs, Sublime Text, VS Code, and VSCodium use static Nocturne Crimson dark files; confirm the component is selected and the config path is linked |
| Existing shell rc settings disappeared | Nocturne appends managed source and PATH blocks without deleting rc content; check that `./install.sh` selected the shell component and that a symlinked rc file was not skipped, then move personal settings into `.bashrc.local`, `.zshrc.local`, or `config.local.fish` |

## Credits

Nocturne Crimson and the installer TUI banner are inspired by Ellen Joe from
Zenless Zone Zero, a favorite character of the repository owner, Evren
(`evreniel`).

## License

[MIT](LICENSE), copyright Evren.

## Contact

- [Instagram](https://instagram.com/evreniel)
- [Email](mailto:contact@evreniel.com)
