<div align="center">

# Nocturne

**Crimson Niri and Noctalia dotfiles for Arch Linux**

A clean, keyboard-driven Wayland desktop built on the Niri scrollable-tiling
compositor and the Noctalia shell, styled in ink, ivory, cool grey, crimson,
and subtle shark teal. Includes an optional monochrome profile, animated
wallpaper with focus-aware pause, a mandatory OpenCode coding harness, and
Spotify with Spicetify, the Nocturne theme, and a frameless window.

[![ci](https://github.com/evreniel/nocturne/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/evreniel/nocturne/actions/workflows/ci.yml)
[![security](https://github.com/evreniel/nocturne/actions/workflows/security.yml/badge.svg?branch=main)](https://github.com/evreniel/nocturne/actions/workflows/security.yml)
![License](https://img.shields.io/badge/license-MIT-lightgrey)
![Version](https://img.shields.io/badge/version-1.0.0-EA5367)
![Arch Linux](https://img.shields.io/badge/Arch_Linux-1793D1?logo=archlinux&logoColor=white)
![Wayland](https://img.shields.io/badge/Wayland-FFBC00?logo=wayland&logoColor=black)
![Niri](https://img.shields.io/badge/niri-26.04-lightgrey)
![Noctalia](https://img.shields.io/badge/noctalia-5.x-EA5367)
![OpenCode](https://img.shields.io/badge/OpenCode-harness-lightgrey)

[Install](#quick-start) . [Screenshots](#screenshots) . [Features](#features) . [Keybinds](#keybinds) . [Documentation](#documentation)

<img src="docs/assets/readme/preview.gif" alt="Nocturne desktop preview: animated wallpaper, Noctalia launcher, and Kitty terminal" width="900">

</div>

Current release: `Nocturne v1.0.0` (2027-01-02). See [CHANGELOG.md](CHANGELOG.md)
and the [v1.0.0 release notes](docs/releases/v1.0.0.md).

## Why Nocturne

- A complete Niri + Noctalia desktop that installs from one command, from a
  minimal Arch install or on top of an existing system.
- A real theme system: two palettes, dark/light/auto modes, and generated Niri,
  Kitty, GTK/Thunar, btop, and htop files from one set of color tokens.
- Animated Ellen Joe wallpaper that runs on an empty desktop and freezes
  mpvpaper completely whenever any application window is focused.
- A tuned OpenCode harness: Caveman, RTK, Ponytail, and 27 curated Lean Core
  skills, installed and configured without touching OpenCode session data.
- Spotify with Spicetify, the Nocturne crimson theme, the Spicy Lyrics and
  adblockify extensions, and a frameless window that removes Spotify's white
  CEF title bar, installed and configured automatically.
- A safe installer: fixed package set, conflict backups, rollback, dry-run,
  doctor, restore, update, and uninstall.

## Screenshots

| Crimson dark | Monochrome light |
| :---: | :---: |
| [<img src="docs/assets/readme/desktop-crimson.webp" alt="Nocturne Crimson dark desktop">](docs/assets/readme/desktop-crimson.webp) | [<img src="docs/assets/readme/desktop-monochrome.webp" alt="Nocturne Monochrome light desktop">](docs/assets/readme/desktop-monochrome.webp) |
| *Crimson dark* | *Monochrome light* |

| Noctalia launcher | Kitty terminal |
| :---: | :---: |
| [<img src="docs/assets/readme/launcher.webp" alt="Noctalia launcher over the Nocturne wallpaper">](docs/assets/readme/launcher.webp) | [<img src="docs/assets/readme/terminal.webp" alt="Kitty terminal with Fastfetch in the Nocturne theme">](docs/assets/readme/terminal.webp) |
| *Launcher* | *Terminal and Fastfetch* |

| OpenCode harness | Dock and pinned apps |
| :---: | :---: |
| [<img src="docs/assets/readme/harness.webp" alt="Nocturne OpenCode harness terminal summary">](docs/assets/readme/harness.webp) | [<a href="docs/assets/readme/dock.webp"><img src="docs/assets/readme/dock.webp" alt="Nocturne dock with pinned applications" width="390"></a>](docs/assets/readme/dock.webp) |
| *OpenCode harness* | *Dock with Smart auto-hide* |

## Features

| Area | What you get |
| --- | --- |
| Compositor | Niri 26.04 with scrollable tiling, dynamic workspaces, floating windows, and vim-style navigation |
| Shell | Noctalia 5.x bar, launcher, control center, notifications, lock screen, OSD, and themed dock |
| Dock | Smart auto-hide, 0.5 background opacity, radius 20, no reserved space, and pinned applications |
| Theme | Nocturne Crimson and Nocturne Monochrome, dark/light/auto modes, and six generated theme outputs |
| Wallpaper | Static `Ellen.png` fallback and 4K60 `Ellen.mp4` animated wallpaper with focus-aware pause |
| Desktop apps | Kitty, Thunar, Brave Origin, Zed, Obsidian, LibreOffice, Fastfetch, btop, and htop |
| Spotify | Spotify, Spicetify CLI, Nocturne crimson theme, Spicy Lyrics, adblockify, and frameless window |
| Harness | OpenCode 2.6.x, Caveman 5.1 max savings profile, RTK hook-only + sqlite recall, Ponytail ultra, 27 skills |
| Login | SDDM Nocturne theme, GTK 3/GTK 4 and Thunar CSS, Fish login shell |
| Installer | 16 core + 129 official + 13 AUR packages, multilib gate, GPU and firmware detection, isolated managed copies, backups, rollback, dry-run, doctor |

## Quick Start

Requirements: Arch Linux x86_64, network access, and `sudo` or `doas`. On a
fresh minimal Arch install, install `curl` and `sudo` first as root:

```bash
pacman -Syu --needed curl sudo
```

If `git` is missing on Arch, the bootstrap installs it with
`pacman -Syu --needed --noconfirm git` before cloning.

1. Preview the changes with the curl bootstrap:

```bash
curl -fsSL https://raw.githubusercontent.com/evreniel/nocturne/main/install.sh | bash -s -- --dry-run
```

2. Run the installer:

```bash
curl -fsSL https://raw.githubusercontent.com/evreniel/nocturne/main/install.sh | bash
```

The bootstrap script clones the repository into `~/nocturne` or updates an
existing clean checkout with `git pull --ff-only`, then runs `install.sh` with
the remaining arguments. It refuses dirty worktrees and non-Nocturne
directories instead of overwriting them. The command is pipe-based, so it works
in Bash, Zsh, and Fish.

`install.sh` ensures a working Rust toolchain with `rustc`, `cargo`, and a C
linker. On Arch it installs missing `rustup` and `gcc` in one
`pacman -Syu --needed --noconfirm` transaction and runs
`rustup default stable --profile minimal` when needed; other systems use an
existing `rustup` or the official installer through `curl`. It then builds the
std-only Rust CLI offline into `$XDG_CACHE_HOME/nocturne/build` with the
committed `Cargo.lock` and executes it. `--dry-run` before Rust or a linker
exists prints the bootstrap plan and exits without changing anything.

Setup starts with the multilib gate: on Arch it enables `[multilib]` in
`/etc/pacman.conf` with a backup before any package or config change, even
with `--skip-packages`; a write failure stops setup before dotfiles. The
installer checks the fixed package set (158 mandatory packages plus the
conditional `noto-fonts` fallback) and automatic GPU and firmware packages,
installs missing official packages and kernel drivers in one pacman
transaction and missing AUR packages with `paru` or `yay`, then installs
legacy NVIDIA AUR stacks when needed, copies the managed configs, sets up
Fish, generates the theme, installs SDDM, writes the wallpaper assets, builds
the Rust focus daemon, provisions the OpenCode harness, and configures
Spicetify with the Nocturne theme, the Spicy Lyrics and adblockify extensions,
and the Spotify no-titlebar shim without requiring a first Spotify launch.
Setup ends by enabling `NetworkManager.service` without `--now` unless another
network manager is enabled. It is non-interactive and requests privilege
escalation only where needed.

3. Reboot or log out, then choose Niri in SDDM. From a TTY, start the session
with:

```bash
uwsm start niri-session
```

4. Verify the installation from inside the session:

```bash
~/nocturne/install.sh doctor
niri validate -c ~/.config/nocturne/niri/config.kdl
noctalia config validate ~/.config/nocturne/noctalia/config.toml
```

Already installed and only want to refresh configs and harness?

```bash
curl -fsSL https://raw.githubusercontent.com/evreniel/nocturne/main/install.sh | bash -s -- --skip-packages
```

`--skip-packages` skips package and AUR installation, but still runs the
multilib gate (which can ask for `sudo` to edit `/etc/pacman.conf`), updates
the OpenCode harness and mandatory skills from upstream latest, and refreshes
the Spicetify extensions, Nocturne theme, and Spotify no-titlebar shim when
`spicetify` is installed. Both need network access.
Arguments are forwarded to `install.sh` after `bash -s --`. To use another
checkout path, branch, or pinned tag, set `NOCTURNE_DIR`, `NOCTURNE_REF`, or
`NOCTURNE_REPO_URL`. Review the script first or pin a commit URL if you prefer
to inspect before running.

<details>
<summary>Manual clone without the bootstrap</summary>

```bash
sudo pacman -Syu --needed git
git clone https://github.com/evreniel/nocturne.git ~/nocturne
cd ~/nocturne
./install.sh --dry-run
./install.sh
```

</details>

See [Setup](docs/setup.md) for package lists, profiles, backups, restore, uninstall,
and non-Arch notes.

## Resource footprint

Estimates for a fresh Nocturne install without user applications or optional
data:

| Resource | Estimate |
| --- | --- |
| Storage | ~25-26 GiB |
| Free disk recommended | 30-40 GiB |
| Idle RAM | ~1.2-1.8 GiB |
| RAM recommended | 4 GiB minimum, 8 GiB comfortable |

Storage includes packages, GPU and firmware packages, the repository with
build cache, wallpapers, state, and backups; it excludes user application
data. Idle RAM includes the base OS and desktop stack with no application
windows open.

## Keybinds

`Mod` is the Super key. The full reference is in [docs/keybinds.md](docs/keybinds.md).

| Key | Action |
| --- | --- |
| `Mod+Space` | Toggle Noctalia launcher |
| `Mod+S` | Toggle control center |
| `Mod+T` | Launch Kitty terminal |
| `Mod+B` | Launch Brave Origin |
| `Mod+E` | Launch Thunar |
| `Mod+Z` | Launch Zed |
| `Mod+Q` | Close focused window |
| `Mod+O` | Toggle Niri overview |
| `Mod+H/J/K/L` | Focus left/down/up/right |
| `Mod+1` to `Mod+9` | Switch workspace |
| `Mod+Shift+F` | Fullscreen window |
| `Super+Shift+L` | Lock screen (Noctalia) |

## Harness

OpenCode is configured at native paths, not in the isolated desktop config
tree. Session data under `~/.local/share/opencode` is never touched.

| Component | Default configuration |
| --- | --- |
| OpenCode | Official Arch package, `~/.config/opencode/opencode.json` merged with backup |
| Caveman | Local compress max savings profile, proxy on `127.0.0.1:8787`, telemetry off |
| RTK | Hook-only command rewrite, recall sqlite, slim `RTK.md`, no `rtk-proxy` |
| Ponytail | Plugin enabled, `defaultMode: "ultra"` |
| Skills | 27 Lean Core skills under `~/.config/opencode/skills`, old skills backed up |

<details>
<summary>Lean Core skill set (27)</summary>

```text
audit-context-building  differential-review  c-review  rust-review
fp-check  variant-analysis  vulnerability-triage-brocards  cvss-scoring
sharp-edges  supply-chain-risk-auditor  semgrep  semgrep-rule-creator
semgrep-rule-variant-creator  sarif-parsing  codeql  gh-cli
obsidian-markdown  obsidian-bases  obsidian-cli  json-canvas  defuddle  knap
doc-coauthoring  pdf  docx  xlsx  skill-creator
```

</details>

More detail: [Harness setup](docs/setup.md#harness).

## Spotify and Spicetify

Spotify and Spicetify are installed from the mandatory AUR packages `spotify`
and `spicetify-cli`. Setup downloads the Spicy Lyrics loader from
[Spikerko/spicy-lyrics](https://github.com/Spikerko/spicy-lyrics) and
adblockify from
[rxri/spicetify-extensions](https://github.com/rxri/spicetify-extensions)
into `~/.config/spicetify/Extensions/`, installs the Nocturne crimson theme
from `data/spicetify/nocturne/`, selects it through the Spicetify CLI, and
applies Spicetify without restarting Spotify. Existing extension files and a
pre-existing `Nocturne` theme are backed up once under
`~/.local/state/nocturne/spicetify-backups/`.

Spotify's white top title bar is a CEF Views window frame outside the xpui DOM,
so no Spicetify CSS can remove it. Setup compiles the vendored MIT-licensed
`LD_PRELOAD` shim from `data/integration/cef-noframe.c` to
`~/.local/lib/nocturne/cef-noframe.so`, installs a `spotify` wrapper at
`~/.local/bin/spotify` that preloads it, and adds the per-user launcher
override `~/.local/share/applications/spotify.desktop` so dock, launcher, and
URI opens go through the wrapper. A pre-existing launcher file is backed up
once under `~/.local/state/nocturne/spotify-backups/`. Setup reads the full
Spotify version from `/opt/spotify/spotify --version` or the package version,
makes `/opt/spotify` writable with `chown -R <uid>:<gid>` only when needed,
and seeds `${XDG_CONFIG_HOME:-$HOME/.config}/spotify/prefs` with
`app.last-launched-version=<version>` mode 600 or updates only that key when
the installed version changes. It compares `Backup.version` and `Backup.with`
with the installed Spotify and Spicetify versions, restores a stale backup
before reapplying, and always runs Spicetify with `-n`. Spotify does not need
to be launched once beforehand; ownership failures, a prefs file without the
version key, or mixed Spotify Apps are reported as pending in the summary and
`doctor`. See [Spotify and Spicetify](docs/setup.md#spotify-and-spicetify).

## Theming and Wallpaper

```bash
./install.sh theme list
./install.sh theme preview nocturne-crimson dark
./install.sh theme set nocturne-monochrome light
./install.sh theme set nocturne-crimson auto
./install.sh theme mode dark
```

Theme switching updates Niri colors, Kitty colors, GTK and Thunar CSS, the
btop theme, the htop config, Noctalia runtime colors, and the SDDM theme
assets. The animated wallpaper is installed to
`~/Pictures/Wallpapers/Ellen.mp4` with `Ellen.png` as the static fallback.
`nocturne-wallpaper-focus` is a Rust daemon compiled during setup from
`src/bin/nocturne-wallpaper-focus.rs`; it listens to Niri events and pauses
mpvpaper through Noctalia IPC while any window is focused, and playback
resumes on an empty desktop.
See [Theming](docs/theming.md).

## Architecture

| Layer | Responsibility |
| --- | --- |
| Niri | Scrollable window management, workspaces, input, and keybinds |
| Noctalia | Bar, panels, dock, lock screen, notifications, OSD, wallpaper, and themes |
| Theme engine | Generates Niri, Kitty, GTK/Thunar, btop, htop, and SDDM theme files from tokens |
| Installer | Std-only Rust CLI for multilib, packages, GPU and firmware detection, NetworkManager, conflict backups, isolated copies, validation, rollback, and recovery commands, launched by a thin Bash bootstrap |
| Spotify | Spicetify CLI with the Nocturne crimson theme, Spicy Lyrics, adblockify, and the no-titlebar shim |
| Harness | OpenCode, Caveman proxy, RTK output filter, Ponytail, and curated skills |

Desktop configs are copied as regular files under
`~/.config/nocturne/<component>/` and wrapped from `~/.local/bin`, so native
locations such as `~/.config/niri`, `~/.config/noctalia`, `~/.config/kitty`,
and `~/.config/fish/config.fish` stay untouched. OpenCode and Spicetify are
the intentional exceptions: OpenCode's native config is backed up and merged
in place, and Spicetify's config is updated through its CLI with existing
settings preserved. Generated theme
files live in `~/.local/state/nocturne/theme/` and are never written back to
the repository. Managed file hashes are stored in
`~/.local/state/nocturne/managed-files.tsv` so uninstall preserves files edited
by the user. Conflicting files are backed up under
`~/.local/state/nocturne/backups/<timestamp>/` with a `manifest.tsv`.

## Tech Stack

| Component | Project |
| --- | --- |
| Compositor | [Niri](https://github.com/YaLTeR/niri) 26.04 |
| Desktop shell | [Noctalia](https://github.com/noctalia-dev/noctalia-shell) 5.x |
| Terminal | [Kitty](https://github.com/kovidgoyal/kitty) |
| Shell and prompt | [Fish](https://github.com/fish-shell/fish-shell) and [Starship](https://github.com/starship/starship) |
| Fetch and monitors | [Fastfetch](https://github.com/fastfetch-cli/fastfetch), [btop](https://github.com/aristocratos/btop), [htop](https://github.com/htop-dev/htop) |
| Display manager | [SDDM](https://github.com/sddm/sddm) with the Nocturne theme |
| Spotify | [Spotify](https://www.spotify.com/), [Spicetify](https://github.com/spicetify/cli), [Spicy Lyrics](https://github.com/Spikerko/spicy-lyrics), [adblockify](https://github.com/rxri/spicetify-extensions) |
| Harness | [OpenCode](https://github.com/anomalyco/opencode), [Caveman](https://github.com/JuliusBrussee/caveman), [RTK](https://github.com/rtk-ai/rtk), [Ponytail](https://github.com/DietrichGebert/ponytail) |
| Installer and tests | Rust, Bash bootstrap, shellcheck, GitHub Actions |

## Documentation

- [Setup](docs/setup.md) - packages, install, backups, restore, update, uninstall, and troubleshooting
- [Keybinds](docs/keybinds.md) - complete shortcut reference
- [Theming](docs/theming.md) - palettes, generated files, auto mode, and desktop theming
- [History](docs/history.md) - repository background
- [Changelog](CHANGELOG.md) - release history
- [v1.0.0 release notes](docs/releases/v1.0.0.md) - stable release scope, changes, and known issues
- [v1.0.0-beta.3 release notes](docs/releases/v1.0.0-beta.3.md) - previous beta archive
- [v1.0.0-beta.2 release notes](docs/releases/v1.0.0-beta.2.md) - earlier beta archive
- [v1.0.0-beta.1 release notes](docs/releases/v1.0.0-beta.1.md) - initial beta archive
- [Security](.github/SECURITY.md) - private vulnerability reporting and CI scanning

## Common Commands

```bash
./install.sh                  # full install or refresh
./install.sh --dry-run        # print the plan, change nothing
./install.sh --skip-packages  # skip pacman and AUR
./install.sh doctor           # read-only package, config, service, and backup report
./install.sh update           # git pull --ff-only and reapply with packages skipped
./install.sh profile list     # list saved install profiles
./install.sh prune 10         # rotate backups, keeping the latest 10
./install.sh restore          # restore the latest backup snapshot
./install.sh uninstall        # remove managed files and restore saved backups
nocturne doctor               # wrapper at ~/.local/bin/nocturne
```

## Development

```bash
# Validate configs
niri validate -c stow/niri/.config/nocturne/niri/config.kdl
noctalia config validate stow/noctalia/.config/nocturne/noctalia/config.toml
cargo test --locked --offline --test theme_assets

# Run formatting, clippy, Rust tests, release build, shell/config checks,
# and theme asset validation
./scripts/check.sh

# Focused checks
cargo fmt --check
cargo clippy --all-targets --locked --offline -- -D warnings
cargo test --locked --offline
cargo test --locked --offline --test theme_assets
```

- Niri config in KDL, Noctalia config in TOML, installer and manager in Rust
  (std-only single crate), with Bash only for the bootstrap, wrappers, and
  integration helpers.
- English only, no em dash, no emoji.
- Branches and pull requests only; conventional commits; GPG-signed commits as
  `Evren <contact@evreniel.com>`; merge commits only.
- CI runs `scripts/check.sh`, a generated-theme install smoke test, Gitleaks,
  and Trivy. See [Security](.github/SECURITY.md).

<details>
<summary>Repository layout</summary>

```text
.
├── bootstrap.sh
├── install.sh
├── Cargo.toml
├── Cargo.lock
├── cli/
│   └── completions/nocturne.fish
├── data/
│   ├── integration/
│   ├── sddm/nocturne/
│   ├── spicetify/nocturne/
│   ├── themes/
│   ├── wallpapers/
│   └── packages.tsv
├── docs/
│   ├── assets/readme/
│   ├── releases/
│   ├── setup.md
│   ├── keybinds.md
│   └── theming.md
├── scripts/
│   └── check.sh
├── src/
├── stow/
├── tests/
├── CHANGELOG.md
├── README.md
└── LICENSE
```

</details>

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `niri validate` fails | Read the line and column, then check the KDL syntax |
| Installer exits during pacman | Fix the pacman error and rerun `./install.sh`; configs were not touched |
| Curl bootstrap refuses the directory | Check the message for a dirty worktree or non-Nocturne path, or set `NOCTURNE_DIR` to the correct checkout |
| Config copy or permission error | Run `./install.sh doctor`, fix root-owned files, then rerun as your user |
| Want old configs back | Run `./install.sh restore` or pick a snapshot from the backup list |
| Launcher does not open | Check the `Mod+Space` bind and `noctalia msg --help` |
| Animated wallpaper keeps running with a focused app | Check `pgrep -af nocturne-wallpaper-focus`, Niri `spawn-sh-at-startup`, and `auto_pause = "off"` in Noctalia config |
| Wallpaper focus daemon build fails | Confirm `rustup` and `rustc` are installed, then rerun `./install.sh --skip-packages` |
| Animated wallpaper does not start | Check `mpvpaper`, `~/.local/state/noctalia/mpvpaper/assignments.json`, and restart Noctalia or the session |
| Login shell is still Bash | Check `getent passwd "$USER"` and run `chsh -s "$(command -v fish)" "$USER"` with sudo or doas, then log in again |
| Spicetify extensions or theme are not active | Run `./install.sh doctor`, fix the pending reason such as unwritable `/opt/spotify`, a prefs file without `app.last-launched-version`, a stale backup, or mixed Spotify Apps, then rerun `./install.sh --skip-packages` |
| NetworkManager is not enabled | Setup leaves it disabled when another network manager is enabled; run the `systemctl disable --now` and `enable --now` commands printed by setup or `doctor`, then configure Wi-Fi with `nmtui` if needed |
| Multilib setup fails | Confirm `sudo` or `doas` works and `/etc/pacman.conf` is writable; setup stops before dotfiles and backups are under `~/.local/state/nocturne/system-backups/` |
| NVIDIA driver is skipped or legacy packages are missing | Run `./install.sh doctor` and check the Hardware section; custom kernels need matching headers for DKMS, and failed legacy AUR installs can be retried by rerunning `./install.sh` |
| Spotify still shows the white title bar | Confirm `~/.local/lib/nocturne/cef-noframe.so` and `~/.local/share/applications/spotify.desktop` exist, launch Spotify from the launcher or `~/.local/bin/spotify`, and run with `CEF_NOFRAME_DEBUG=1` to inspect the shim |
| Spotify no-titlebar build fails | Confirm `gcc`, or `cc` or `clang`, is installed and rerun `./install.sh --skip-packages` |

More fixes are in [Setup troubleshooting](docs/setup.md#troubleshooting).

## Credits

Nocturne Crimson is inspired by Ellen Joe from Zenless Zone Zero, a favorite
character of the repository owner, Evren (`evreniel`). The Spotify no-titlebar
shim is adapted from
[AlpSha/spotify-no-titlebar](https://github.com/AlpSha/spotify-no-titlebar)
under the MIT license.

## License

[MIT](LICENSE), copyright 2027 Evren Delacroix.

## Contact

- [Instagram](https://instagram.com/evreniel)
- [Email](mailto:contact@evreniel.com)
