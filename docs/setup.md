# Setup

Machine setup and management for Nocturne, from a minimal Arch Linux install
or an existing desktop.

## What the installer does

`./install.sh` is a thin Bash bootstrap. It verifies a working Rust toolchain
using existing `rustc` and `cargo`, or installs the stable toolchain through
`rustup`, builds the std-only Rust package offline with the committed
`Cargo.lock` into `$XDG_CACHE_HOME/nocturne/build`, and executes the
`nocturne` binary with the original arguments. Before Rust exists, `--dry-run`
prints the bootstrap plan and exits without writing. The Rust CLI runs five
layers:

1. **Packages**: checks the fixed core and mandatory package set. Missing
   official packages are installed from the Arch repositories with one
   `sudo pacman -Syu --needed --noconfirm` transaction. Missing AUR packages
   are installed with an existing helper (`paru`, or `yay` when `paru` is
   absent); if neither exists, `paru` is bootstrapped automatically. If every
   requirement is already present, pacman is not touched; sudo is still used
   for the SDDM theme and login shell setup.
2. **Dotfiles**: removes historical Nocturne layout symlinks and legacy v0.1.0
   shell blocks, scans the isolated config targets and integration paths for
   conflicts, backs up anything in the way, copies the `niri`, `noctalia`,
   `kitty`, `fish`, `starship`, `fastfetch`, `btop`, and `opencode` config
   components as regular files, and validates the Niri and Noctalia configs
   when those tools are present. A copy or validation failure restores the
   previous state. Setup also installs application wrappers for Noctalia,
   Kitty, Starship, Fastfetch, btop, htop, and Caveman, the Niri systemd
   drop-in, the UWSM Niri environment file, the `nocturne` CLI wrapper, the
   Fish completion, and the Fish conf.d loader.
3. **Harness**: provisions the mandatory OpenCode coding stack in native
   config paths. It backs up and merges `~/.config/opencode/opencode.json`,
   installs Caveman and its companion runtime under `~/.caveman`, installs RTK
   into `~/.local/bin`, adds the Ponytail plugin, and replaces global OpenCode
   skills with the 27 mandatory Lean Core skills. The detail is under
   [Harness](#harness).
4. **Spotify and Spicetify**: installs the Spicy Lyrics and adblockify
   extensions from upstream, installs the Nocturne crimson Spicetify theme,
   selects the theme and extensions in `config-xpui.ini` through the Spicetify
   CLI without overwriting unrelated settings, backs up existing extension and
   theme files once, compiles the Spotify no-titlebar shim, installs the
   `~/.local/bin/spotify` wrapper and per-user launcher override, and applies
   Spicetify without restarting Spotify. The detail is under
   [Spotify and Spicetify](#spotify-and-spicetify).
5. **Theme, wallpaper, login manager, and login shell**: writes six generated
   theme files under `~/.local/state/nocturne/theme/` for the saved profile and
   mode, or `nocturne-crimson` dark on a fresh install, applies the palette to
   a running Noctalia shell, and installs the GTK 3, GTK 4, and Thunar CSS into
   `~/.config/gtk-3.0` and `~/.config/gtk-4.0` after backing up conflicting
   files. Setup copies `data/wallpapers/Ellen.png` and
   `data/wallpapers/Ellen.mp4` to `~/Pictures/Wallpapers/`, overwriting any
   existing files, clears saved Noctalia wallpaper overrides, applies the
   static fallback to a running Noctalia shell, writes the default mpvpaper
   assignment for the animated wallpaper, and installs the compiled Rust
   wallpaper focus daemon atomically to
   `~/.local/bin/nocturne-wallpaper-focus`. It also installs the
   Nocturne SDDM theme under
   `/usr/share/sddm/themes/nocturne`, selects it in
   `/etc/sddm.conf.d/99-nocturne.conf`, enables `sddm.service`, and sets the
   login shell to Fish with `chsh`, recording the previous shell for uninstall.

Run it as your normal user. The script refuses to run as root and uses sudo or
doas for package installation and for the SDDM theme and service installation.
Setup has no wizard and no package, group, or component selection flags.

## Dependencies

From a minimal Arch install, `curl` is needed for the one-line bootstrap. If
`git` is missing, the bootstrap installs it with pacman before cloning the
repository:

```bash
sudo pacman -S --needed git
```

Core packages handled by the installer:

- `niri`: scrollable-tiling Wayland compositor
- `noctalia`: shell, bar, launcher, notifications, lock screen, and OSD
- `uwsm`: session launcher; reads `NIRI_CONFIG` and
  `NOCTALIA_CONFIG_HOME` from `~/.config/uwsm/env-niri.d/nocturne`
- `sddm`: display manager; Nocturne installs and enables its login theme
- `thunar`: file manager themed by the generated GTK 3 and GTK 4 CSS
- `kitty`: default terminal on `Mod+T`
- `fish`: default login and interactive shell, with Starship, fzf, and zoxide
  integration
- `fastfetch`: required startup summary with the Ellen Joe portrait and
  Nocturne Crimson info card, launched automatically by the Fish greeting
- `xwayland-satellite`: X11 application support
- `xdg-desktop-portal`, `xdg-desktop-portal-gnome`, `xdg-desktop-portal-gtk`:
  screencasting and file picker portals
- `pipewire`, `pipewire-pulse`, `wireplumber`: audio and volume control
- `playerctl`: media keys
- `noto-fonts`: installed only when `fc-list` reports no fonts

Mandatory official packages (128):

```text
actionlint age aircrack-ng base-devel bat bind binwalk btop buildah checksec
chromium clamav composer cppcheck curl direnv discord dnsmasq dsniff
edk2-ovmf ettercap exploitdb eza fail2ban fd ffmpeg firefox firejail fzf
gamemode gcc gdb ghidra git git-filter-repo github-cli gitleaks gnupg
gobuster hashcat hcxdumptool hcxtools htop hydra iproute2 jdk-openjdk john
jq kdenlive kismet lazygit libreoffice-fresh libvirt ltrace lynis mangohud
masscan metasploit mingw-w64-gcc mitmproxy mpv mtr nano nikto nmap
noto-fonts-emoji npm obs-studio obsidian openbsd-netcat opencode openssh
openssl pacman-contrib pass patchelf php php-gd php-sqlite platformio-core
platformio-core-udev podman podman-compose python python-pipx qemu-full
radare2 reaver reflector ripgrep rizin rkhunter rsync rustup shellcheck
skopeo socat sops sqlmap starship steam strace swtpm syft tcpdump tealdeer
telegram-desktop traceroute trivy ttf-jetbrains-mono-nerd
ttf-nerd-fonts-symbols ufw unzip virt-manager vkd3d wget whois wifite wine
winetricks wireshark-cli wireshark-qt yara zaproxy zathura zed zip zoxide
```

Mandatory AUR packages (13):

```text
android-studio appimagetool-bin brave-origin-bin dxvk-bin feroxbuster ffuf
hadolint-bin linuxdeploy-appimage mpvpaper proton-ge-custom-bin
spicetify-cli spotify suricata
```

`spicetify-cli` and `spotify` provide the Spotify client and the Spicetify CLI
used to install the Nocturne theme, Spicy Lyrics, and adblockify. The official
`gcc` package builds the Spotify no-titlebar shim; setup also accepts `cc` or
`clang` if one is already installed. `rustup` provides the Rust toolchain used
to build the Nocturne CLI and the wallpaper focus daemon; `install.sh` accepts
any working system `rustc` and `cargo` and only falls back to `rustup default
stable --profile minimal` when no usable toolchain exists. The official and
AUR sets also include the coding, packaging, and analysis tools used to work
on Nocturne: `actionlint`, `base-devel`, `composer`, `cppcheck`, `direnv`,
`git-filter-repo`, `github-cli`, `gitleaks`, `jdk-openjdk`, `lazygit`,
`mingw-w64-gcc`, `npm`, `php`, `php-gd`, `php-sqlite`, `platformio-core`,
`platformio-core-udev`, `python`, `python-pipx`, `shellcheck`, `syft`,
`trivy`, `zip`, `android-studio`, `appimagetool-bin`, `hadolint-bin`, and
`linuxdeploy-appimage`.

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

The recommended path is the pipe-based bootstrap, which works in Bash, Zsh,
and Fish:

```bash
curl -fsSL https://raw.githubusercontent.com/evreniel/nocturne/main/install.sh | bash
```

Preview or skip packages by forwarding arguments after `bash -s --`:

```bash
curl -fsSL https://raw.githubusercontent.com/evreniel/nocturne/main/install.sh | bash -s -- --dry-run
curl -fsSL https://raw.githubusercontent.com/evreniel/nocturne/main/install.sh | bash -s -- --skip-packages
```

When `install.sh` is piped from curl, it downloads `bootstrap.sh`, which checks
that it is not running as root, ensures `git` is available, and resolves the
checkout directory in this order:

1. `NOCTURNE_DIR` when set
2. the saved install root in `~/.local/state/nocturne/root` when valid
3. `~/nocturne`

A missing directory is cloned with `git clone --depth 1 --branch main`. An
existing Nocturne checkout must have a clean worktree and is updated with
`git pull --ff-only`. A dirty worktree or a directory that is not a Nocturne
checkout is rejected without changes. The bootstrap then runs
`install.sh` with the forwarded arguments and stdin redirected from
`/dev/null`.

Optional overrides:

- `NOCTURNE_DIR`: checkout directory
- `NOCTURNE_REPO_URL`: clone URL
- `NOCTURNE_REF`: branch or tag to clone, default `main`

The local `install.sh` checks `rustc --version` and `cargo --version`, builds
the release binary with
`cargo build --release --locked --offline --target-dir "$XDG_CACHE_HOME/nocturne/build"`,
and then executes `$XDG_CACHE_HOME/nocturne/build/release/nocturne` with the
forwarded arguments. The build is cached between runs; `Cargo.lock` pins the
single crate with no external dependencies.
- `NOCTURNE_BOOTSTRAP_URL`: script URL fetched by the piped `install.sh`

Manual clone remains supported:

```bash
git clone https://github.com/evreniel/nocturne.git ~/nocturne
cd ~/nocturne
./install.sh
```

Setup runs non-interactively:

1. Missing core, official, and AUR packages are listed and installed. On
   Arch the package step is a full system upgrade, as required before
   installing packages. Configs are not touched if pacman fails.
2. Missing AUR packages are installed with the detected AUR helper
   (`paru`, or `yay` when `paru` is absent). If neither is installed, `paru`
   is bootstrapped from the AUR automatically without a prompt. AUR builds run
   as your user with `makepkg`, never as root.
3. Historical Nocturne symlinks and legacy v0.1.0 shell blocks are removed
   before conflict scanning. Existing files or symlinks at the isolated
   targets (`~/.config/nocturne/<component>/...`), integration paths
   (`~/.local/bin/noctalia`, `~/.local/bin/kitty`, `~/.local/bin/starship`,
   `~/.local/bin/fastfetch`, `~/.local/bin/btop`, `~/.local/bin/htop`,
   `~/.local/bin/caveman`, `~/.config/opencode/cli.json`,
   `~/.config/ponytail/config.json`, `~/.config/fish/conf.d/nocturne.fish`,
   the Niri drop-in, and the UWSM environment file), and parent paths along
   those routes are copied to
   `~/.local/state/nocturne/backups/<timestamp>/` with a `manifest.tsv`. Old
   symlinks pointing into the repository are backed up and replaced with
   regular file copies. Native config locations such as `~/.config/niri` are
   never touched.
4. The eight config components are copied as regular files under
   `~/.config/nocturne/<component>/`, except OpenCode which uses native paths:
   `~/.config/opencode/cli.json`, `~/.config/ponytail/config.json`, and
   `~/.local/bin/caveman`. Application wrappers for Noctalia, Kitty, Starship,
   Fastfetch, btop, and htop are copied from `data/integration/wrapper.sh`;
   Niri gets copies of
   `~/.config/systemd/user/niri.service.d/nocturne.conf` and
   `~/.config/uwsm/env-niri.d/nocturne`; Fish gets a copy at
   `~/.config/fish/conf.d/nocturne.fish` that loads its config and runs the
   Fastfetch greeting; and the `nocturne` CLI wrapper and Fish completion are
   copied as regular files. Installed file hashes are recorded in
   `~/.local/state/nocturne/managed-files.tsv`, and the repository path is
   saved in `~/.local/state/nocturne/root` for the CLI wrapper. `niri validate`
   and `noctalia config validate` check the installed files when those tools
   are available. If copying or validation fails, installed copies are
   removed and the backup snapshot is restored.
5. The mandatory OpenCode harness is installed. `~/.config/opencode/opencode.json`
   is backed up once to
   `~/.local/state/nocturne/harness-backups/opencode.json`, then merged to set
   the local Caveman proxy routes, the `caveman` MCP command, and the
   `@dietrichgebert/ponytail` plugin while preserving unrelated user keys and
   removing the unused `rtk_instruction`, `rtk_compress`, `ponytail`, and
   `caveman` keys. Caveman CLI is installed under `~/.caveman/cli` with
   `npm install --global --prefix`, its signed runtime is installed with
   `caveman setup --install`, telemetry is disabled, feature defaults are set
   to local `compress` mode, and `~/.caveman/caveman.yaml` pins the max savings
   profile. RTK is installed from the upstream installer into `~/.local/bin`,
   telemetry is disabled, recall is set to `sqlite`, and
   `rtk init -g --opencode --no-patch` generates its OpenCode plugin and
   `~/.claude/RTK.md`; `~/.config/rtk/pipeline.toml` is removed so RTK stays
   on the built-in hook-only pipeline without an `rtk-proxy` daemon. Ponytail
   is installed with `opencode plugin add @dietrichgebert/ponytail` and uses
   `~/.config/ponytail/config.json` with `defaultMode: "ultra"`. Global skills
   are backed up under
   `~/.local/state/nocturne/harness-backups/skills-<timestamp>/`, cleared from
   `~/.config/opencode/skills`, `~/.agents/skills`, and `~/.claude/skills`,
   and replaced from upstream latest through
   `npx --yes skills@latest add ... --copy` with the 27 mandatory skills under
   `~/.config/opencode/skills`. The old skills lock is removed. Harness setup
   requires network access and stops setup if an installation step fails.
6. Spotify and Spicetify are configured. The Spicy Lyrics loader and
   adblockify are downloaded from upstream into
   `${SPICETIFY_CONFIG:-$HOME/.config/spicetify}/Extensions/` with mode 644,
   existing extension files are backed up once under
   `~/.local/state/nocturne/spicetify-backups/Extensions/`, and
   `spicetify -n config extensions ...` adds both filenames to
   `config-xpui.ini` without overwriting existing settings. Setup runs
   `spicetify -n backup apply` on a fresh Spicetify state or
   `spicetify -n apply` when a backup exists, so Spotify is not restarted. If
   the Spotify prefs file is missing, setup configures the extensions, warns,
   and skips apply until Spotify has been launched once.
7. Six theme files are generated under `~/.local/state/nocturne/theme/` and
   written atomically with mode 644. They cover Niri colors, Kitty colors, the
   GTK/Thunar CSS pair, the btop theme (`nocturne.theme`), and the htop config
   (`htoprc`). Generated Niri colors are validated with
   `niri validate` when Niri is installed. Setup always resets the theme state
   to default `nocturne-crimson` dark, overwriting any saved profile or mode,
   and applies it to a running Noctalia shell. The generated `gtk.css` and
   `thunar.css` are installed to both `~/.config/gtk-3.0/` and
   `~/.config/gtk-4.0/`; existing non-Nocturne files are backed up under
   `~/.local/state/nocturne/gtk-backups/` and restored by `uninstall`.
8. `data/wallpapers/Ellen.png` and `data/wallpapers/Ellen.mp4` are copied to
   `~/Pictures/Wallpapers/` with mode 644, replacing any existing files.
   Setup removes from `~/.local/state/noctalia/settings.toml` every key that
   the shipped Noctalia config also declares, plus saved `path` values for
   `[wallpaper.default]`, `[wallpaper.last]`,
   `[wallpaper.monitors.<connector>]`, and `[[wallpaper.favorite]]`; state
   outside those declarations is preserved. A running Noctalia shell
   receives `noctalia msg wallpaper-set ~/Pictures/Wallpapers/Ellen.png` as
   the static fallback and `noctalia msg config-reload` after the state
   cleanup so shipped bar, dock, and theme defaults take effect. Setup writes
   `~/.local/state/noctalia/mpvpaper/assignments.json` with the wildcard
   assignment `*` to `~/Pictures/Wallpapers/Ellen.mp4`, so the Noctalia
   mpvpaper plugin starts the animated wallpaper on every output. The shipped
   Noctalia config enables `noctalia/mpvpaper`, points its video directory at
   `~/Pictures/Wallpapers`, turns its own `auto_pause` off, and declares the
   static fallback under `[wallpaper.default]`. The Niri config starts
   `~/.local/bin/nocturne-wallpaper-focus` with `spawn-sh-at-startup`; the
   daemon subscribes to the Niri event stream and sends Noctalia mpvpaper IPC
   `pause` while any window is focused and `resume` when the desktop is empty.
   A running Noctalia shell and Niri session must be restarted to load the new
   assignment and start the daemon.
9. The static Nocturne SDDM theme is installed to
   `/usr/share/sddm/themes/nocturne` together with `Ellen.png`. Existing SDDM
   theme or config files are backed up under
   `~/.local/state/nocturne/sddm-backups/`. Setup writes
   `/etc/sddm.conf.d/99-nocturne.conf` with `Current=nocturne` and runs
   `sudo systemctl enable sddm.service`. A failed install restores the
   previous files and removes the backup snapshot it just created. When
   `--skip-packages` is used and the `sddm` command is absent, this step is
   skipped with a message.
10. Fish loads its isolated configuration from
   `~/.config/fish/conf.d/nocturne.fish`, adds `~/.local/bin` to `PATH` with
   `fish_add_path --global`, and defines `fish_greeting` to run
   `fastfetch --key-padding-left 5` on every interactive startup. Setup does
   not append PATH or source blocks
   to `~/.bashrc`, `~/.zshrc`, or Fish conf files. It removes legacy v0.1.0
   Nocturne-marked PATH and source blocks, old `path-blocks.tsv` and
   `source-blocks.tsv` state files, and old `shell-backups/`; other rc content
   is preserved and symlinked rc files are skipped. The system Bash package
   and the TTY remain untouched.
11. Setup sets the login shell to the installed `fish` path with `chsh`.
   Inside a terminal it uses `sudo` or `doas` when available; without a
   terminal it tries `sudo -n` or `doas -n`, and if no privilege path works it
   leaves the shell unchanged. The previous and applied shells are written to
   `~/.local/state/nocturne/default-shell.tsv`. If `chsh` is missing or fails,
   setup warns and prints the manual command. `uninstall` restores the
   previous shell only while the current login shell still matches the
   recorded applied shell.

## Fixed packages and components

Packages and dotfile components are fixed. Unselected packages and the former
package catalog were removed, along with the `catalog` command and the
`--packages`, `--groups`, `--components`, `--wizard`, and `--no-wizard` flags.
Unknown options and commands fail with an error.

Installed dotfile components:

| Component | Managed config paths and integration |
| --- | --- |
| `niri` | `~/.config/nocturne/niri/config.kdl`; drop-in `~/.config/systemd/user/niri.service.d/nocturne.conf`; UWSM `~/.config/uwsm/env-niri.d/nocturne`; wrapper `~/.local/bin/nocturne-wallpaper-focus` |
| `noctalia` | `~/.config/nocturne/noctalia/config.toml`, `assets/shark.svg`, and palettes; wrapper `~/.local/bin/noctalia` |
| `kitty` | `~/.config/nocturne/kitty/kitty.conf`; wrapper `~/.local/bin/kitty`; `KITTY_CONFIG_DIRECTORY` in the Niri drop-in, UWSM environment, and `Mod+T` bind |
| `fish` | `~/.config/nocturne/fish/config.fish`; loader `~/.config/fish/conf.d/nocturne.fish`; adds `~/.local/bin` with `fish_add_path`; runs the Fastfetch greeting; setup sets the login shell to Fish |
| `starship` | `~/.config/nocturne/starship/starship.toml`; wrapper `~/.local/bin/starship` exporting `STARSHIP_CONFIG` |
| `fastfetch` | `~/.config/nocturne/fastfetch/config.jsonc` and `ellen-joe.ans`; wrapper `~/.local/bin/fastfetch` passing `--config ~/.config/nocturne/fastfetch/config.jsonc` |
| `btop` | `~/.config/nocturne/btop/btop.conf`; wrapper `~/.local/bin/btop` passing `--config` and the generated theme directory; generated theme `~/.local/state/nocturne/theme/nocturne.theme` |
| `opencode` | Native config paths: `~/.config/opencode/cli.json`, `~/.config/ponytail/config.json`; wrapper `~/.local/bin/caveman`; `~/.config/opencode/opencode.json`, plugins, and skills are provisioned by the harness setup |

The `htop` package is required too; its wrapper `~/.local/bin/htop` sets
`HTOPRC` to the generated `~/.local/state/nocturne/theme/htoprc` so htop
uses the current Nocturne colors while retaining its layout fields. The `zed`
config tree remains in `stow/` as an optional reference and is not copied by
the installer.

`data/wallpapers/Ellen.png` is the static wallpaper asset and
`data/wallpapers/Ellen.mp4` is the animated default wallpaper asset. Setup
copies both to `~/Pictures/Wallpapers/` on every run, replacing any existing
files at those destinations. The files are plain copies independent of the
repository, and `uninstall` leaves them in place. The Noctalia mpvpaper plugin
uses the MP4 on every output; the PNG remains the static fallback and is
installed as `Ellen.png` inside the Nocturne SDDM theme.

SDDM uses an original static Qt 6 theme in `data/sddm/nocturne/`. It places
the clock, date, user and password fields, Login button, four power controls,
session label, and keyboard label on the left, with the framed Ellen portrait
over a nested perspective grid on the right, using the Nocturne Crimson dark
palette. Metadata credits `Author=Evren` and no external theme assets or code
are copied. System SDDM paths can be redirected for tests or staging with
`NOCTURNE_SDDM_THEME_DIR`, `NOCTURNE_SDDM_CONFIG_DIR`, and
`NOCTURNE_SDDM_CONFIG_FILE`.

AUR installation auto-detects `paru` or `yay` and checks for `git`, `make`,
`gcc`, and `fakeroot` before building a missing helper. When neither helper
is installed, `paru` is bootstrapped from
`https://aur.archlinux.org/paru.git` automatically. On non-Arch systems, AUR
packages are skipped with a warning.

## Harness

The installer provisions the mandatory OpenCode harness from upstream latest
on every setup run. It writes through native user config paths instead of the
isolated `~/.config/nocturne` tree. OpenCode session data under
`~/.local/share/opencode` is never modified.

- **Caveman**: CLI installed under `~/.caveman/cli` with npm, companion
  binaries under `~/.caveman/bin` with `caveman setup --install`, local proxy
  routes on `127.0.0.1:8787`, OpenCode plugin
  `~/.config/opencode/plugins/caveman-native.js`, MCP command
  `~/.caveman/bin/caveman-mcp`, feature settings for `compress` mode with
  core, TOON, shrink, memory offload, MCP, and proxy enabled, pixel/browse/
  delegate/recall disabled, telemetry disabled, and `~/.caveman/caveman.yaml`
  pinned to the max savings profile. Cloud credentials are never written by
  Nocturne.
- **RTK**: installed into `~/.local/bin/rtk` from the upstream installer, with
  telemetry disabled, recall mode `sqlite`, OpenCode plugin
  `~/.config/opencode/plugins/rtk.ts`, and `~/.claude/RTK.md`. The hook-only
  setup uses the built-in `rtk:default` pipeline; `pipeline.toml` and the
  `rtk-proxy` daemon are not used.
- **Ponytail**: plugin `@dietrichgebert/ponytail` is installed with
  `opencode plugin add`, and `~/.config/ponytail/config.json` sets
  `defaultMode` to `ultra`.
- **OpenCode config**: `~/.config/opencode/opencode.json` is backed up once to
  `~/.local/state/nocturne/harness-backups/opencode.json` and merged with `jq`
  to set the three Caveman proxy base URLs, the Caveman MCP entry, and the
  Ponytail plugin while preserving unrelated user keys. The unused
  `rtk_instruction`, `rtk_compress`, `ponytail`, and `caveman` keys are
  removed.
- **Mandatory skills**: the 27 Lean Core skills replace all global skills in
  `~/.config/opencode/skills`, `~/.agents/skills`, and `~/.claude/skills`.
  Existing skills are backed up under
  `~/.local/state/nocturne/harness-backups/skills-<timestamp>/` before
  removal, and the old skills lock is removed. Skills are installed from
  upstream latest with `npx --yes skills@latest add ... -g -a opencode -y
  --copy` and telemetry disabled:

```text
audit-context-building differential-review c-review rust-review fp-check
variant-analysis vulnerability-triage-brocards cvss-scoring sharp-edges
supply-chain-risk-auditor semgrep semgrep-rule-creator
semgrep-rule-variant-creator sarif-parsing codeql gh-cli
obsidian-markdown obsidian-bases obsidian-cli json-canvas defuddle knap
doc-coauthoring pdf docx xlsx skill-creator
```

Harness installation requires network access. If npm, RTK, Ponytail, or the
skills download fails, setup stops with an error; managed dotfiles remain
installed and the failing harness step can be retried by rerunning setup.

## Spotify and Spicetify

`spotify`, `spicetify-cli`, and `gcc` are mandatory packages. On every setup
run with the Spicetify command available, Nocturne installs the mandatory
extension files from upstream latest:

- **Spicy Lyrics** by Spikerko: loader from
  `https://raw.githubusercontent.com/Spikerko/spicy-lyrics/main/builds/spicy-lyrics.mjs`
  installed as `spicy-lyrics.mjs`.
- **adblockify** by ririxi: `adblock.js` from
  `https://raw.githubusercontent.com/rxri/spicetify-extensions/main/adblock/adblock.js`.

Both files are downloaded into a private staging directory and moved into
`${SPICETIFY_CONFIG:-$HOME/.config/spicetify}/Extensions/` with mode 644. A
failed download or install leaves existing extension files untouched and
cleans staging. Before an existing extension file is replaced, Nocturne keeps
its original content under
`~/.local/state/nocturne/spicetify-backups/Extensions/`; the backup is created
once and never overwritten by later setup runs.

Nocturne also installs its own Spicetify theme from
`data/spicetify/nocturne/` into
`${SPICETIFY_CONFIG:-$HOME/.config/spicetify}/Themes/Nocturne` as `color.ini`,
`user.css`, and a `.nocturne` ownership marker. The theme uses the Nocturne
Crimson palette (`#0B0E13`, `#141922`, `#EA5367`) and cleans up the xpui top
bar, upgrade prompts, sidebar, player, and selection states. The playback
progress bar is a wavy crimson fill chased by an animated Ellen Joe-inspired
shark with a bobbing body, chomping jaw, SHARK graffiti, stickers, band-aid,
and notched fins; it stays CSS-only and follows Spotify's progress timing
variable. The small playing equalizer icon in track lists and shortcut cards is
recolored from Spotify green to the same crimson with a CSS filter while keeping
its animation. A pre-existing
`Nocturne` theme directory without the ownership marker is copied to
`~/.local/state/nocturne/spicetify-backups/Themes/Nocturne` once before it is
replaced. A directory with the `.nocturne` marker is refreshed in place and
does not change its backup.

Spicetify is configured with `spicetify -n config extensions adblock.js
extensions spicy-lyrics.mjs current_theme Nocturne color_scheme Nocturne
inject_css 1 inject_theme_js 0 replace_colors 1`. The Nocturne theme is CSS and
color only, so theme JavaScript injection is disabled. The Spicetify CLI updates
`config-xpui.ini` in place and preserves unrelated settings such as custom
keys. Setup verifies that both extension filenames appear in
`spicetify config extensions` and that `current_theme` and `color_scheme` are
`Nocturne`.

Spotify's white top title bar is a CEF Views window frame outside the xpui DOM,
so no Spicetify CSS can remove it. Nocturne vendors an MIT-licensed
`LD_PRELOAD` shim based on `AlpSha/spotify-no-titlebar` in
`data/integration/cef-noframe.c`. Setup compiles it with `gcc`, `cc`, or
`clang` to `~/.local/lib/nocturne/cef-noframe.so`. The managed
`~/.local/bin/spotify` wrapper prepends the shim to `LD_PRELOAD` before
executing the real Spotify binary. Setup also installs a per-user
`~/.local/share/applications/spotify.desktop` override so dock, launcher, and
`spotify:` URI opens launch the wrapper rather than `/usr/bin/spotify`. A
pre-existing launcher file at that path is backed up once under
`~/.local/state/nocturne/spotify-backups/spotify.desktop` before replacement.

The shim interposes `cef_window_create_top_level`, forces `is_frameless=1` and
`with_standard_window_buttons=0` on the CEF window delegate, and checks the
delegate's self-reported size before patching. Default offsets `208` and `216`
match CEF branches 7559 and 7922 and are validated at runtime on newer builds
such as 8078; a mismatched delegate layout is left untouched. Runtime switches
are `CEF_NOFRAME_DEBUG=1` for stderr diagnostics, `CEF_NOFRAME_DISABLE=1` for
passthrough, and `CEF_NOFRAME_OFFSET` or `CEF_NOFRAME_BTNS_OFFSET` for
override offsets. A missing compiler or build failure stops setup with an
error. Launching Spotify with `CEF_NOFRAME_DEBUG=1 ~/.local/bin/spotify` prints
whether the shim patched the delegate.

When Spotify has been initialized and a Spicetify backup exists, setup runs
`spicetify -n apply`; without an existing backup it runs
`spicetify -n backup apply`. The `-n` flag keeps setup from restarting a
running Spotify. If the Spotify prefs file configured by Spicetify, or
`${XDG_CONFIG_HOME:-$HOME/.config}/spotify/prefs`, does not exist, setup still
installs the extensions, theme, shim, and launcher override and configures
Spicetify but warns and skips apply. Launch Spotify once, quit it, and rerun
`./install.sh --skip-packages`. Download, config, compile, or apply failures
stop setup with an error and can be retried by rerunning setup. Spicetify
requires network access for extension downloads.

## Install profiles

Profiles live in `~/.config/nocturne/install.conf`. Each profile stores only
`backup_retention`. Legacy `packages`, `components`, and `aur_helper` fields
in old files are ignored, and any old profile file can be deleted safely.
Packages and dotfile components are always fixed.

```bash
./install.sh profile list
./install.sh profile show workstation
./install.sh profile delete workstation
./install.sh --profile workstation --dry-run
./install.sh --backup-retention 5 --save-profile workstation
```

`./install.sh update` reloads the profile named `default` when it exists, and
otherwise uses the default retention.

## Managed files

The installer copies these config files as regular files for the installed
components:

- `~/.config/nocturne/niri/config.kdl`
- `~/.config/nocturne/noctalia/config.toml`
- `~/.config/nocturne/noctalia/assets/shark.svg`
- `~/.config/nocturne/noctalia/palettes/NocturneCrimson.json`
- `~/.config/nocturne/noctalia/palettes/NocturneMonochrome.json`
- `~/.config/nocturne/kitty/kitty.conf`
- `~/.config/nocturne/fish/config.fish`
- `~/.config/nocturne/starship/starship.toml`
- `~/.config/nocturne/fastfetch/config.jsonc`
- `~/.config/nocturne/fastfetch/ellen-joe.ans`
- `~/.config/nocturne/btop/btop.conf`
- `~/.config/opencode/cli.json`
- `~/.config/ponytail/config.json`
- `~/.local/bin/caveman`

Managed files are regular files, not symlinks into the repository, so deleting
or moving the local checkout leaves the installed configs working.
`~/.config/nocturne/<component>` directories are real directories, so extra
files or app-generated state stay outside the repository. Native locations
such as `~/.config/niri`, `~/.config/noctalia`, `~/.config/kitty`, and
`~/.config/fish/config.fish` are never modified. Generated theme files live
outside `~/.config` under `~/.local/state/nocturne/theme/` and are regular
generated files. They cover Niri colors, Kitty colors, GTK/Thunar CSS, the
btop theme (`nocturne.theme`), and the htop config (`htoprc`), and are
regenerated by `./install.sh theme set` or setup. The default wallpapers are
copied to `~/Pictures/Wallpapers/Ellen.png` and `Ellen.mp4` as regular files.
Installed file hashes are recorded in
`~/.local/state/nocturne/managed-files.tsv`.
`~/.local/state/noctalia/settings.toml` is app-managed state; setup removes
its keys that conflict with the shipped config plus stale wallpaper path keys,
leaving state outside those declarations intact.
`~/.local/state/noctalia/mpvpaper/assignments.json` is written by setup with
the default wildcard assignment to `~/Pictures/Wallpapers/Ellen.mp4` so the
Noctalia video wallpaper plugin starts it on every output.
`~/.local/bin/nocturne-wallpaper-focus` is compiled from
`src/bin/nocturne-wallpaper-focus.rs` during setup with `rustc` and installed
atomically as a regular binary; Niri starts it at session startup and it
freezes mpvpaper through Noctalia IPC whenever a window has focus. A failed
build stops setup after managed dotfiles are already installed, and uninstall
removes the binary.
GTK and Thunar CSS is copied as regular files to
`~/.config/gtk-3.0/gtk.css`, `~/.config/gtk-3.0/thunar.css`,
`~/.config/gtk-4.0/gtk.css`, and `~/.config/gtk-4.0/thunar.css`; existing
files are backed up before replacement. The SDDM theme and configuration are
installed under `/usr/share/sddm/themes/nocturne` and `/etc/sddm.conf.d` with
their own backup under `~/.local/state/nocturne/sddm-backups/`.
`~/.config/opencode/opencode.json` is merged in place after backing up its
original content to
`~/.local/state/nocturne/harness-backups/opencode.json`; OpenCode plugins are
generated by Caveman and RTK under `~/.config/opencode/plugins/`, and the 27
mandatory skills live under `~/.config/opencode/skills/`. Previous skills are
backed up under `~/.local/state/nocturne/harness-backups/skills-<timestamp>/`.
Spicetify stays in its native `~/.config/spicetify/` tree:
`Extensions/adblock.js` and `Extensions/spicy-lyrics.mjs` are replaced from
upstream on each setup run after the original files are backed up once under
`~/.local/state/nocturne/spicetify-backups/Extensions/`.
`Themes/Nocturne/color.ini`, `Themes/Nocturne/user.css`, and its `.nocturne`
marker are installed from `data/spicetify/nocturne/`, with a pre-existing
`Nocturne` directory backed up once under
`~/.local/state/nocturne/spicetify-backups/Themes/Nocturne/`. `config-xpui.ini`
is updated through the Spicetify CLI to select the theme and extensions while
preserving unrelated keys. The compiled Spotify shim lives at
`~/.local/lib/nocturne/cef-noframe.so`, and the launcher override lives at
`~/.local/share/applications/spotify.desktop` with any original backed up
under `~/.local/state/nocturne/spotify-backups/`.

Each installed component points its application at the isolated tree through
`data/integration/links.tsv`:

- **Niri** uses `~/.config/systemd/user/niri.service.d/nocturne.conf`, which
  sets `NIRI_CONFIG=%h/.config/nocturne/niri/config.kdl`,
  `NOCTALIA_CONFIG_HOME=%h/.config/nocturne`,
  `KITTY_CONFIG_DIRECTORY=%h/.config/nocturne/kitty`, and `TERMINAL=kitty` for
  the user `niri.service`, and `~/.config/uwsm/env-niri.d/nocturne`, which
  exports the same variables for UWSM Niri session units.
- **Wrappers** in `~/.local/bin` are regular file copies of
  `data/integration/wrapper.sh`. The wrapper derives the real command from its
  own name, finds the real binary outside `~/.local/bin`, and applies the
  isolated config path. Kitty uses `KITTY_CONFIG_DIRECTORY`, Noctalia receives
  `NOCTALIA_CONFIG_HOME`, Starship receives `STARSHIP_CONFIG`, Fastfetch
  receives `--config ~/.config/nocturne/fastfetch/config.jsonc`, btop receives
  its config and generated theme directory, htop receives the generated
  `HTOPRC`, and Spotify prepends the compiled no-titlebar shim to `LD_PRELOAD`.
- **Noctalia** reads its config and palettes from
  `~/.config/nocturne/noctalia/`. Its built-in lock screen runs on
  `Super+Shift+L` through `noctalia msg session lock`, with the pixel
  transition, blurred desktop, themed widgets, and lock-before-suspend enabled.
- **Kitty** includes the generated colors from
  `~/.local/state/nocturne/theme/kitty-colors.conf`; `Mod+T` launches Kitty
  with `KITTY_CONFIG_DIRECTORY` set to `~/.config/nocturne/kitty`.
- **Fish** loads `~/.config/nocturne/fish/config.fish` through
  `~/.config/fish/conf.d/nocturne.fish`, adds `~/.local/bin` to `PATH`,
  defines the Fastfetch greeting, and initializes Starship, direnv, zoxide,
  and fzf when installed.
- **Starship** uses named ANSI colors in its `nocturne` palette so the prompt
  follows the active terminal theme.
- **Fastfetch** is required and runs automatically from the Fish greeting with
  `--key-padding-left 5`. Its config defines the colored ANSI ASCII Ellen Joe
  portrait (`ellen-joe.ans`) and the bordered Nocturne Crimson info card.
- **btop** uses the generated `nocturne.theme` with transparent background
  (`theme_background = false`) and keeps the GPU box enabled.
- **htop** uses generated colors from `~/.local/state/nocturne/theme/htoprc`
  while preserving non-color layout fields across theme changes.
- **OpenCode** reads native `~/.config/opencode/opencode.json` and `cli.json`,
  with Caveman proxy routes on `127.0.0.1:8787`, the Caveman MCP server,
  Ponytail in ultra mode, RTK's hook-only plugin, and the 27 mandatory skills
  under `~/.config/opencode/skills/`.

Setup also copies:

- `~/.local/bin/nocturne` from the repository CLI wrapper
- `~/.local/bin/htop` and `~/.local/bin/spotify` from the wrapper integration
- `~/.local/share/fish/completions/nocturne.fish`

Setup does not write shell PATH blocks or source blocks. Fish configures
`PATH` itself with `fish_add_path --global $HOME/.local/bin`. Legacy v0.1.0
managed PATH and source blocks in `~/.bashrc`, `~/.zshrc`, and
`~/.config/fish/conf.d/nocturne-path.fish` are removed by the legacy cleanup;
the old `~/.local/state/nocturne/path-blocks.tsv`,
`source-blocks.tsv`, and `shell-backups/` are removed as well. Other rc
content is preserved, and symlinked rc files are skipped.

Setup sets the login shell to the installed `fish` binary with `chsh`. The
previous and applied shells are recorded in
`~/.local/state/nocturne/default-shell.tsv`. When setup runs without a
terminal, it tries `sudo -n` or `doas -n`; when no privilege helper works, or
`chsh` is missing or fails, it prints the manual command and leaves the login
shell unchanged. `uninstall` restores the previous shell only if the current
login shell still matches the applied shell; otherwise it leaves the user's
choice in place and removes the state file.

## Installer commands

```bash
./install.sh                  # install fixed packages, copy configs, reset theme and wallpaper
./install.sh doctor           # read-only package, config, service, theme, login shell, and backup report
./install.sh --dry-run        # show planned actions without changing anything
./install.sh --skip-packages  # skip pacman; install configs, OpenCode harness and skills, Spicetify extensions, theme, and no-titlebar shim when installed, wallpaper, login shell, and SDDM when available
./install.sh restore          # restore the latest backup snapshot
./install.sh restore <name>   # restore a named or path snapshot
./install.sh uninstall        # remove managed files, Spotify shim, and launcher override; restore GTK/SDDM and launcher backups and login shell
./install.sh update           # pull fast-forward updates and reapply configs
./install.sh prune            # rotate backups using the configured retention
./install.sh prune 5          # keep the latest 5 backup snapshots
./install.sh profile list     # list saved install profiles
./install.sh theme            # show the saved theme and runtime state
./install.sh theme list       # list profiles and modes
./install.sh theme preview nocturne-crimson dark
./install.sh theme set nocturne-crimson light
./install.sh theme set nocturne-monochrome auto
./install.sh theme mode dark
./install.sh --help
```

Once the wrapper is installed and `~/.local/bin` is on Fish's `PATH`, the same
commands work through `nocturne` from any directory:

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

When a file at a managed isolated path such as
`~/.config/nocturne/niri/config.kdl`, an integration target such as
`~/.local/bin/kitty` or
`~/.config/systemd/user/niri.service.d/nocturne.conf`, or a parent path along
those routes is a real file, a directory, or a symlink, setup moves it into a
timestamped snapshot before installing regular file copies. This includes old
Nocturne symlinks that point into the repository, so migration back to the
previous symlink layout is possible on rollback or restore. A real
`~/.config/nocturne/niri` directory with other files is kept; only the
conflicting file is moved. A native `~/.config/niri` file is left alone. Setup
does not append to native shell rc files; legacy Nocturne-marked shell blocks
are removed by legacy cleanup, and unrelated content is preserved.

Backups live at:

```text
~/.local/state/nocturne/backups/<timestamp>/
  manifest.tsv
  .config/nocturne/niri/config.kdl
  .config/nocturne/noctalia/config.toml
  .config/nocturne/kitty/kitty.conf
```

`manifest.tsv` stores the entry type, relative path, and original symlink
target for each moved path. Running setup again after a successful install is
idempotent and creates no new backup because existing copies match their
sources. Files in `~/.config/nocturne/<component>/` that are not managed by
Nocturne are left alone.

Historical symlinks created by older Nocturne layouts (for example
`~/.config/niri/config.kdl`, `~/.config/noctalia`, `~/.config/alacritty`, or
`~/.config/fish/config.fish` pointing into this repository) are removed before
conflict scanning and replaced with the isolated layout. They are not treated
as user conflicts. Current-layout symlinks under `~/.config/nocturne/` and
`~/.local/bin/` pointing into the repository are backed up and replaced with
regular file copies. Retired trees under `~/.config/nocturne/alacritty`,
`ghostty`, `foot`, `wezterm`, `bash`, and `zsh` lose only owned symlinks and
empty directories; user files are left alone. Legacy v0.1.0 PATH and source
blocks, their old state files and shell backups, and retired generated terminal
theme files are cleaned up in the same pass.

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

Restore copies snapshot entries back. If a current file, symlink, or directory
sits at a restore target, it is moved to a `<timestamp>-pre-restore` snapshot
first, so current data is never overwritten. The managed file state is cleared
because the restored snapshot becomes user-owned configuration. The original
snapshot is kept and can be restored again. Restore leaves shell rc files and
the saved login shell state untouched; missing sourced configs are skipped by
their `[ -r ... ]` guards. Rerun `./install.sh --skip-packages` to reinstall
Nocturne after restoring. After a successful restore, old snapshots are rotated
while protecting both the restored source snapshot and the new pre-restore
snapshot.

### Uninstall

`./install.sh uninstall` removes managed files that are unchanged since setup,
verified against the hashes in `~/.local/state/nocturne/managed-files.tsv` or
the current source file. This covers the config copies, CLI wrapper, Fish
completion, application wrappers, the Fish conf.d loader, the Niri drop-in, and
the UWSM Niri environment file. Files edited by the user are preserved, and old
symlinks pointing into the repository plus folded directory symlinks from older
installs are removed. Legacy cleanup also removes retired owned links, retired
generated terminal theme files, and any legacy v0.1.0 shell blocks. Generated
GTK and Thunar CSS files are removed and
backed-up CSS files are restored. The Spotify wrapper, compiled no-titlebar
shim, and Nocturne launcher override are removed, and a backed-up launcher
file is restored when present. Spicetify extensions, the Nocturne Spicetify
theme, and `config-xpui.ini` remain in place. The Nocturne SDDM theme and
configuration are removed and their backup, when present, is restored;
`sddm.service` stays enabled. If the recorded login shell is still the one setup applied, uninstall
restores the previous login shell and removes
`~/.local/state/nocturne/default-shell.tsv`; if the user already changed the
shell, uninstall leaves it unchanged and drops the state file. Legacy shell
state and backups are removed with the legacy shell cleanup. User-created
files, extra configs, native configs, backup snapshots, and the copied
wallpapers at `~/Pictures/Wallpapers/Ellen.png` and `Ellen.mp4` are left
untouched. A user file
at `~/.local/bin/nocturne` or `~/.local/bin/<cmd>` is never deleted.

### Doctor

`./install.sh doctor` is read-only and reports:

- core package status, package satisfaction counts, missing packages, and
  font availability
- installed AUR helpers
- managed file status, conflicts, backup count, latest snapshot, and
  retention
- PipeWire socket and user service process state
- saved theme state, resolved variant, generated files, and Noctalia runtime
- current login shell, Fish path, whether Fish is the login shell, and saved
  login-shell restore state

## Existing install without package changes

```bash
./install.sh --skip-packages
```

This skips pacman and AUR entirely and does not require `stow` or any package
manager. Missing runtime commands such as `niri`, `noctalia`, `kitty`, `fish`,
`fastfetch`, or `starship` produce warnings, not failures. The harness layer
still updates the OpenCode stack from upstream latest, and the Spicetify
extensions, Nocturne theme, and Spotify no-titlebar shim are refreshed when
`spicetify` is installed; both need network access. Missing `spicetify` is
skipped with a warning. The theme layer still
generates the local theme files,
installs GTK and Thunar CSS, copies the default wallpapers, writes the
mpvpaper default assignment, and clears saved overrides. Noctalia is updated
when it is running. If `sddm` is installed, its
Nocturne theme and service are still applied; otherwise the SDDM step is
skipped with a message. The login shell is set to Fish when `chsh` and the
required privilege path are available.

## Other distributions

The installer checks for `pacman`. Without pacman it skips package
installation automatically. Install `niri`, `noctalia`, `kitty`, `fish`,
`fastfetch`, `starship`, and the other tools from your distribution, then run:

```bash
./install.sh
```

If any of `niri`, `noctalia`, `kitty`, `fish`, `fastfetch`, or `starship` is
missing, setup stops with the list of missing commands. `--skip-packages`
skips that check and warns about missing runtime commands. AUR packages are
skipped with a warning when pacman is unavailable.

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
nocturne doctor             # package, config, service, theme, and login shell status
nocturne theme              # saved theme and Noctalia runtime status
nocturne theme set nocturne-crimson dark
ls ~/.local/state/nocturne/theme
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
managed file copies, OpenCode harness and skills, Spicetify extensions,
Nocturne Spicetify theme, Spotify no-titlebar shim and launcher override, and
login shell with packages skipped. The harness and Spicetify steps still use
network access for upstream tools, skills, and extensions. It reloads
the `default` install profile when one is saved, otherwise it uses the default
retention. If the pull fails, nothing is reapplied. The equivalent manual
sequence is:

```bash
cd ~/nocturne
git pull --ff-only
./install.sh --skip-packages
```

If you are updating from a revision with older Nocturne symlink layouts,
existing links still point to the old repository paths. Run
`./install.sh setup` after pulling, or `./install.sh --skip-packages`. Setup
removes historical symlinks that match known older targets, backs up
current-layout symlinks under `~/.config/nocturne/` and `~/.local/bin/`, and
replaces them with regular file copies. The matching wrappers, Fish loader,
and systemd drop-ins are copied as regular files as well. Retired Alacritty,
Ghostty, Foot, WezTerm, Bash, and Zsh trees and their shell blocks are cleaned
up in the same pass. Native configs and real user files are left alone and
backed up only if they conflict with a new isolated target.

Noctalia hot reloads its TOML files, and setup resets the theme to default
`nocturne-crimson` dark, regenerates all six generated targets, reinstalls the
GTK and Thunar CSS, replaces `~/Pictures/Wallpapers/Ellen.png` and
`Ellen.mp4`, clears stale Noctalia wallpaper overrides, applies the static
fallback when Noctalia is reachable, and rewrites the mpvpaper default
assignment. It also refreshes the SDDM theme when `sddm` is installed and sets
the login shell to Fish. Niri normally reloads config changes live; save
`config.kdl` once or restart the session if colors do not refresh.

## Tests

```bash
./scripts/check.sh
```

`scripts/check.sh` runs `cargo fmt --check`, `cargo clippy --all-targets
--locked --offline -- -D warnings`, `cargo test --locked --offline`, and
`cargo build --release --locked --offline`, then checks the Bash bootstrap and
integration scripts with `bash -n` and `shellcheck`, checks Fish syntax,
validates the Niri, Starship, Fastfetch, Kitty, and btop configs, and runs
the Rust theme asset test in `tests/theme_assets.rs`. Focused commands are:

```bash
cargo test --locked --offline
cargo test --locked --offline --test installer_core
cargo test --locked --offline --test installer_features
cargo test --locked --offline --test wallpaper_focus
cargo test --locked --offline --test theme_assets
```

The Rust installer suites use a temporary HOME and a sandboxed PATH with
command stubs and no `stow` command. They exercise fresh minimal setup,
preinstalled packages, stale and folded symlinks, current-layout repository
symlink migration to regular copies, backups, rollback, uninstall ownership
for modified files, restore ownership, dry-run, non-Arch fallback, doctor
reports, fixed package and component lists, removed CLI flags, Fastfetch
config and automatic Fish greeting, btop and htop wrappers, htop layout
preservation across theme changes, legacy layout migration, legacy shell block
cleanup, integration wrappers and drop-ins, native config preservation,
default login shell setup and restore, AUR helper auto-detection and
bootstrap, retention-only install profiles, backup rotation, theme switching,
preview, auto fallback, Noctalia IPC failures, theme state validation, default
wallpaper copy, overwrite, and Noctalia sync, UWSM environment delivery, GTK
and Thunar CSS installation and restore, SDDM theme installation, backup,
rollback, and uninstall, OpenCode harness configuration, mandatory skill
replacement, and failure retry, Spicetify extension installation, existing
extension backup, Nocturne theme and launcher backup, Spotify no-titlebar
compiler failure, wrapper preload and uninstall, first-run skip, and failure
retry, plus the focus-aware wallpaper pause daemon, curl bootstrap
clone/update/refusal behavior, and piped argument forwarding.

`tests/theme_assets.rs` validates token files and contrast, Noctalia
palette JSON, static config syntax and wiring, the SDDM theme metadata and
palette wiring, the UWSM integration link, the btop default config key set,
and renders all six generated theme files for every profile and variant in a
temporary HOME through the Rust `nocturne theme set` command. It validates
the btop theme map and htop color map against the active tokens. When local
tools are present it also runs `niri validate`, Kitty config parsing, and
`fish -n`. CI runs `scripts/check.sh` as a non-root user, then performs a
generated theme pass after `./install.sh theme set` in the Arch container.

## Troubleshooting

- **Pacman fails or is locked**: finish the other package transaction, fix
  the error, then rerun `./install.sh`. No configs were changed yet.
- **Keyring or mirror errors**: refresh with `sudo pacman -Syu` and rerun.
- **AUR helper bootstrap fails**: install `base-devel` and `git`, or install
  `paru` or `yay` manually, then rerun.
- **AUR package install fails**: fix the helper error and rerun; configs were
  not touched. Confirm package names against the fixed AUR list above.
- **Permission error on a config**: inspect with `./install.sh doctor`; fix
  ownership of root-owned files, then rerun as your user.
- **GPU does not start Niri**: setup warns when `/dev/dri` is absent. Install
  the driver for your GPU (`mesa` covers Intel and AMD).
- **`XDG_CONFIG_HOME` warning**: unset it so Niri and Noctalia use
  `~/.config`, or apply the configs manually.
- **A terminal, btop, or htop still uses default colors**: run
  `./install.sh theme set <profile> <mode>` to generate all six files, check
  `./install.sh theme` for their paths, and confirm the wrapper uses the
  generated files. `htop` keeps its layout fields when theme colors change; if
  colors do not update, check that `HTOPRC` points to
  `~/.local/state/nocturne/theme/htoprc`.
- **Login shell is still Bash**: setup warns when `chsh` is missing or the
  non-interactive privilege call fails. Check `getent passwd "$USER"` and run
  `chsh -s "$(command -v fish)" "$USER"` (with sudo or doas when needed), then
  log out and back in.
- **Fish cannot find `~/.local/bin`**: confirm
  `~/.config/fish/conf.d/nocturne.fish` exists as a copy of
  `data/integration/fish-nocturne.fish` and
  `~/.config/nocturne/fish/config.fish` calls `fish_add_path`, then open a new
  Fish session.
- **Fastfetch greeting does not appear**: confirm the `fastfetch` package is
  installed, `~/.local/bin/fastfetch` exists, and
  `~/.config/nocturne/fish/config.fish` defines `fish_greeting` with
  `fastfetch --key-padding-left 5`.
- **Legacy Nocturne shell blocks remain**: rerun `./install.sh --skip-packages`
  to clean up v0.1.0 path and source blocks and legacy state files.
- **Spotify has not been launched yet**: setup installs the extensions,
  theme, shim, and launcher override and configures Spicetify but skips apply.
  Open Spotify once, quit it, then rerun `./install.sh --skip-packages`.
- **Spicetify extensions or theme do not load**: confirm `spicetify` is
  installed, both extension filenames appear in `spicetify config extensions`,
  `spicetify config current_theme` and `color_scheme` report `Nocturne`, the
  files exist under `~/.config/spicetify/Extensions/` and
  `~/.config/spicetify/Themes/Nocturne/`, and a backup exists under
  `~/.local/state/spicetify/Backup/`. Rerun `./install.sh --skip-packages` to
  refresh and apply them.
- **Spotify still shows the white title bar**: confirm
  `~/.local/lib/nocturne/cef-noframe.so` and
  `~/.local/share/applications/spotify.desktop` exist, then launch Spotify from
  the application launcher or with `~/.local/bin/spotify` rather than
  `/usr/bin/spotify`. Run `CEF_NOFRAME_DEBUG=1 ~/.local/bin/spotify` and read
  the stderr line from `[cef-noframe]`; if the delegate size is too small for
  the compiled offsets, set `CEF_NOFRAME_OFFSET` and `CEF_NOFRAME_BTNS_OFFSET`
  to the offsets for the installed CEF branch.
- **Spotify no-titlebar build fails**: confirm `gcc`, `cc`, or `clang` is
  installed. The mandatory `gcc` package is part of the official set; rerun
  `./install.sh --skip-packages` after installing a compiler.
- **Thunar ignores the Nocturne theme**: run `./install.sh theme set
  nocturne-crimson dark`, then restart Thunar. Check
  `~/.config/gtk-3.0/thunar.css` and `~/.config/gtk-4.0/thunar.css` exist and
  contain the generated header.
- **SDDM shows the old theme or does not start**: confirm `sddm` is installed,
  rerun `./install.sh --skip-packages`, inspect
  `/etc/sddm.conf.d/99-nocturne.conf` for `Current=nocturne`, and check
  `systemctl status sddm.service` and
  `~/.local/state/nocturne/sddm-backups/` if an old theme needs restoring.
- **Theme command fails**: confirm the checkout is intact with
  `cargo test --locked --offline --test theme_assets`. Theme state lives under
  `~/.local/state/nocturne/theme/`; an invalid state file is reported by
  `./install.sh theme` and replaced on the next `theme set` or `theme mode`.
- **Noctalia palette stays on the old colors**: Noctalia was not reachable
  when the theme command ran. Start the session and rerun
  `./install.sh theme set <profile> <mode>` or
  `./install.sh theme mode <mode>`.
- **Wallpaper stays on an old image**: rerun `./install.sh --skip-packages`
  to replace `~/Pictures/Wallpapers/Ellen.png` and `Ellen.mp4`, clear saved
  Noctalia wallpaper overrides, and rewrite the mpvpaper assignment, then
  restart Noctalia if it was already running.
- **Animated wallpaper does not start**: confirm `mpvpaper` is installed,
  `~/.local/state/noctalia/mpvpaper/assignments.json` points to
  `~/Pictures/Wallpapers/Ellen.mp4`, the `noctalia/mpvpaper` plugin is
  enabled, and Noctalia was restarted after setup.
- **`nocturne: command not found`**: open a new Fish session or run
  `fish_add_path ~/.local/bin` so `~/.local/bin` is on `PATH`, then run
  `nocturne doctor`.
- **Too many backups**: run `nocturne prune 10` or lower the retention with
  `--backup-retention`; active and pre-restore snapshots are never removed by
  rotation.
