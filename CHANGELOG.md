# Changelog

All notable changes to Nocturne are documented here. The format follows Keep a
Changelog and versions follow Semantic Versioning.

> Historical note: releases `v0.1.0` and `v0.2.0` were reissued on 2027-01-01
> under the `1.0.0` target as pre-releases `v1.0.0-beta.1` and
> `v1.0.0-beta.2` to follow SemVer pre-release naming. Their original release
> dates are preserved below.

## 1.0.0 - 2027-01-02

First stable release. Consolidates the 1.0.0 beta line and adds fresh Arch
setup hardening, GPU and NetworkManager handling, Spicetify setup without a
first launch, and resource footprint documentation.

- Release notes: [docs/releases/v1.0.0.md](docs/releases/v1.0.0.md)
- Release: https://github.com/evreniel/nocturne/releases/tag/v1.0.0

### Added

- Setup multilib gate: on Arch, setup ensures `[multilib]` is enabled in
  `/etc/pacman.conf` before packages or dotfiles, including with
  `--skip-packages`. Commented blocks are enabled or a missing block is
  appended, the previous file is backed up to
  `~/.local/state/nocturne/system-backups/pacman.conf`, and the rewrite is
  atomic, root-owned, and mode 644. Active multilib is skipped without
  privilege calls, dry-run only prints, and failure stops setup before
  dotfiles.
- Automatic GPU and firmware detection: `src/hardware.rs` reads PCI display
  devices and `data/nvidia-gpus.tsv` classifies Intel, AMD, modern NVIDIA with
  kernel-specific module packages, and legacy NVIDIA AUR stacks (580xx, 470xx,
  390xx, 340xx). Hybrid GPUs are deduplicated, existing modules are preserved,
  and virtual or unknown devices produce warnings. Failed legacy AUR installs
  warn and become pending instead of aborting setup.
- NetworkManager in the fixed package set and safe enablement: setup enables
  `NetworkManager.service` at the end without `--now` only when none of
  `systemd-networkd`, `iwd`, `dhcpcd`, `wpa_supplicant`, or `connman` is
  enabled. Otherwise it reports the conflict and manual switch commands.
  `--skip-packages` enables it only when `networkmanager` is installed.
- Spicetify setup without requiring a first Spotify launch: setup reads the
  full Spotify version from `/opt/spotify/spotify --version` or the package
  version, makes `/opt/spotify` writable with `chown -R <uid>:<gid>` only when
  needed, seeds `~/.config/spotify/prefs` with `app.last-launched-version` mode
  600 or updates only that key, compares `Backup.version` and `Backup.with`
  with installed versions, restores stale applied backups before reapplying,
  and always runs Spicetify with `-n`. Missing prefs or mixed Spotify Apps
  report pending details in the summary and doctor.
- Resource footprint documentation in README and setup docs: storage estimate
  ~25-26 GiB, recommended free disk 30-40 GiB, idle RAM ~1.2-1.8 GiB, and
  4 GiB minimum / 8 GiB comfortable RAM, with measurement basis and local
  usage commands.
- Hermetic environment overrides and expanded stubs for pacman config, PCI
  sysfs, modules directory, kernel release, and Spotify directory, with focused
  tests for bootstrap, multilib, GPU, legacy NVIDIA, NetworkManager, and
  Spicetify.

### Changed

- Fixed package set is now 158 packages: 16 core, 129 official, and 13 AUR,
  adding `networkmanager`; doctor reports satisfaction for 142 official and
  AUR packages.
- Bootstrap and installer hardening: `bootstrap.sh` installs missing `git`
  with `pacman -Syu --needed --noconfirm`; `install.sh` checks `rustc`,
  `cargo`, and a C linker (`cc`, `gcc`, `clang`), installs missing `rustup`
  and `gcc` in one full-upgrade transaction on Arch, keeps non-Arch `rustup`
  fallback with explicit prerequisite errors, and writes nothing in `--dry-run`
  when Rust or a linker is missing.
- README and setup docs now cover fresh minimal Arch prerequisites (`curl`
  and `sudo`), the multilib gate, 129 official and 158 total packages, GPU and
  legacy NVIDIA packages, NetworkManager, Spicetify without a first launch,
  SDDM login guidance, resource footprint, and updated troubleshooting.

### Fixed

- Fresh minimal Arch installs now enable multilib, install a C linker, and
  provision matching GPU and firmware packages before building and applying
  Nocturne.
- Spicetify themes and extensions can be configured without launching Spotify
  once beforehand when the prefs file can be read or seeded, and stale backups
  are restored before reapply instead of being skipped.

### Security

- Setup validates `/etc/pacman.conf` via the multilib gate, backs up the
  original, and replaces it atomically as root-owned mode 644 with `sudo` or
  `doas`, failing before dotfiles if the change cannot be completed.

## 1.0.0-beta.3 - 2027-01-01

Third beta pre-release for the 1.0.0 target. Adds the Rust installer and
wallpaper daemon, Noctalia lock screen, glass top bar, Spotify and Spicetify
theming with the frameless window, and expanded coding and analysis packages.

- Release notes: [docs/releases/v1.0.0-beta.3.md](docs/releases/v1.0.0-beta.3.md)
- Release: https://github.com/evreniel/nocturne/releases/tag/v1.0.0-beta.3

### Added

- Installer and manager rewritten from Bash and Python to a std-only Rust
  crate (`Cargo.toml`, `Cargo.lock`, `src/`) with two binaries: `nocturne` and
  `nocturne-wallpaper-focus`. `install.sh` stays a thin Bash bootstrap that
  verifies system `rustc` and `cargo` or installs stable Rust with `rustup`,
  builds offline with `cargo build --release --locked --offline` into
  `$XDG_CACHE_HOME/nocturne/build`, and executes the CLI; `--dry-run` before
  Rust exists prints the bootstrap plan without writing. The old `lib/*.sh`,
  `cli/bin/nocturne`, shell installer tests, and Python wallpaper test are
  removed, replaced by Rust library and integration tests under `src/` and
  `tests/` plus `scripts/check.sh`.
- Focus-aware wallpaper daemon rewritten in Rust
  (`src/bin/nocturne-wallpaper-focus.rs`) and compiled during setup with
  `rustc --edition 2021 -O -C strip=symbols` to
  `~/.local/bin/nocturne-wallpaper-focus` with atomic install, staging cleanup,
  and uninstall removal. The daemon preserves pause, resume, retry, reconnect,
  lock file, and signal cleanup behavior without Python runtime dependencies.
- Noctalia built-in lock screen replaces swaylock: `Super+Shift+L` invokes
  `noctalia msg session lock`, locks before suspend, keeps the `pixel`
  transition, and enables the blurred desktop with surface tint and themed
  login, clock, and welcome widgets plus session, media, weather, Caps Lock,
  keyboard layout, password reveal, and unlock hint controls.
- Mandatory coding and analysis packages added to the fixed set: official
  `actionlint`, `base-devel`, `composer`, `cppcheck`, `direnv`,
  `git-filter-repo`, `github-cli`, `gitleaks`, `jdk-openjdk`, `lazygit`,
  `mingw-w64-gcc`, `npm`, `php`, `php-gd`, `php-sqlite`, `platformio-core`,
  `platformio-core-udev`, `python`, `python-pipx`, `rustup`, `shellcheck`,
  `syft`, `trivy`, and `zip`; AUR `android-studio`, `appimagetool-bin`,
  `hadolint-bin`, and `linuxdeploy-appimage`. Official mandatory packages are
  now 128, AUR packages 13, and the fixed set 157 packages; `rustup`
  bootstraps the stable toolchain when `rustc` has none.
- Mandatory Spotify and Spicetify setup: `spotify` and `spicetify-cli` in the
  AUR package set, the Spicy Lyrics (Spikerko) and adblockify (ririxi)
  extensions installed to `~/.config/spicetify/Extensions`, enabled through
  `spicetify config extensions` with existing settings preserved, backed up
  once under `~/.local/state/nocturne/spicetify-backups/Extensions/`, and
  applied with `spicetify -n backup apply` or `spicetify -n apply` without
  restarting Spotify. Setup warns and skips apply until Spotify has been
  launched once.
- Mandatory Nocturne crimson Spicetify theme installed to
  `~/.config/spicetify/Themes/Nocturne` from `data/spicetify/nocturne/`,
  selected with `current_theme` and `color_scheme` set to `Nocturne`, and backed
  up once under `~/.local/state/nocturne/spicetify-backups/Themes/Nocturne` when
  a pre-existing theme directory is replaced.
- Spotify white title bar removal: the MIT-licensed CEF `LD_PRELOAD` shim from
  `AlpSha/spotify-no-titlebar` is vendored in `data/integration/cef-noframe.c`
  and compiled to `~/.local/lib/nocturne/cef-noframe.so`, the
  `~/.local/bin/spotify` wrapper preloads it, and
  `~/.local/share/applications/spotify.desktop` routes launcher and URI opens
  through the wrapper with any original backed up once under
  `~/.local/state/nocturne/spotify-backups/`. `gcc` is now a mandatory official
  package for the shim build.

### Changed

- Theme asset validation moved from `tests/theme_*.py` to the Rust
  integration test `tests/theme_assets.rs`, including generated-file checks
  and the btop default config key check. `scripts/check.sh` and CI run the
  theme checks without Python, and the Python test files and cache ignore
  rules were removed.
- Focus-aware wallpaper daemon source is now Rust instead of Python, and
  `~/.local/bin/nocturne-wallpaper-focus` is a compiled binary rather than a
  managed script copy. CI now runs Rust formatting, clippy, tests, and a
  release build through `scripts/check.sh` before the generated-theme install
  smoke test.
- Nocturne Spicetify playback progress bar now uses a wavy crimson fill
  chased by an animated Ellen Joe-inspired shark with a bobbing body, chomping
  jaw, needle teeth, red eye, SHARK graffiti, star and X stickers, crossed
  band-aid, stitched scar, and notched fins and tail. The fill and shark follow
  Spotify's progress timing variable and snap on seek. The bar is taller (7 px)
  with a muted track and a hidden slider handle.
- Spotify's small playing equalizer icon now uses the Nocturne crimson
  `#EA5367` in track lists and shortcut cards instead of Spotify green, using
  a CSS color filter that preserves the original animation.
- Noctalia top bar now uses a full-width borderless glass layout: 28 px
  thickness, 0.38 opacity, square corners, Inter at 0.95 scale, a colorized
  shark logo in the control-center button, active window, and minimal
  workspaces on the left, and tray, notifications, clipboard, network,
  Bluetooth, peeking volume and battery, and clock on the right. The bar
  launcher is removed in favor of the Super+Space launcher keybind. Active
  window titles scroll on hover, workspaces label only occupied tags, and
  notifications hide when no unread items remain.
- Setup now reconciles `~/.local/state/noctalia/settings.toml` against the
  shipped Noctalia config: keys declared in `config.toml` and saved wallpaper
  path keys are removed, state outside those declarations is kept, and a
  running shell receives `config-reload` when the file changes. Shipped bar,
  dock, theme, and lock screen defaults apply without manual state deletion.
- Noctalia dock pinned apps now include OBS Studio and Steam after Zed and
  before Spotify.
- Niri window focus ring is thinner and translucent crimson (`width 2`,
  active color `#EA5367B3` fallback) and windows now have a soft drop shadow
  (`softness 45`, `spread 0`, `offset x=0 y=10`, color `#000000B3`) for a
  sleeker floating look. Generated Niri colors append `B3` alpha to the theme
  primary color.

### Removed

- `swaylock` is removed from the core package set, Niri keybinds, runtime
  command checks, and doctor; the password-protected Noctalia lock screen owns
  `Super+Shift+L`, and the conflicting `Mod+Shift+L` monitor bind is removed
  while `Mod+Shift+Right` remains.

### Fixed

- Spicetify setup now trims spaces around `prefs_path` in `config-xpui.ini`,
  so setup runs `spicetify apply` automatically when Spotify's prefs file
  exists instead of skipping it until setup is rerun.
- Harness setup accepts symlinked executables such as the `bin/caveman` link
  created by npm, and the npm test stub now mirrors that layout on fresh
  installs and reruns.

## 1.0.0-beta.2 - 2026-12-28

Second beta release. Adds Kitty, Fish, Starship, Fastfetch, btop/htop themes,
animated focus-aware wallpaper, Noctalia dock defaults, the OpenCode harness,
the curl bootstrap installer, and a visual README.

- Release notes: [docs/releases/v1.0.0-beta.2.md](docs/releases/v1.0.0-beta.2.md)
- Release: https://github.com/evreniel/nocturne/releases/tag/v1.0.0-beta.2

### Added

- Kitty as the default terminal with a Nocturne config using JetBrainsMono Nerd
  Font, padding, background opacity and blur, hidden window decorations,
  separator tabs, and generated colors. `Mod+T`, the Kitty wrapper, the Niri
  drop-in, and the UWSM environment set `KITTY_CONFIG_DIRECTORY`.
- Custom app keybinds: `Mod+B` opens Brave Origin, `Mod+E` opens Thunar, and
  `Mod+Z` opens Zed.
- Fish as the default login and interactive shell, with Starship, direnv,
  zoxide, fzf, and eza integration loaded from the isolated Fish config and
  `~/.local/bin` added with `fish_add_path`.
- Starship config using the named ANSI `nocturne` palette so the prompt follows
  the active terminal theme.
- Login shell setup through `chsh` that records the previous and applied shells
  in `~/.local/state/nocturne/default-shell.tsv` and restores the previous
  shell on uninstall only when the login shell still matches.
- Legacy cleanup for retired Nocturne symlinks, trees, generated terminal theme
  files, and v0.1.0 PATH and source shell blocks.
- Fastfetch as a required core component with a colored ANSI ASCII Ellen Joe
  portrait, a bordered Nocturne Crimson info card, and automatic startup from
  the Fish greeting.
- Installer state for managed file copies under
  `~/.local/state/nocturne/managed-files.tsv`, preserving user-modified files
  on uninstall.
- Nano in the mandatory official package set as the terminal text editor.
- btop as a managed component with a generated Nocturne theme and transparent
  background, plus a htop wrapper using a generated `htoprc` that preserves
  non-color layout fields across theme changes.
- Animated Ellen Joe default wallpaper (`data/wallpapers/Ellen.mp4`) installed
  to `~/Pictures/Wallpapers/Ellen.mp4`, with a wildcard Noctalia mpvpaper
  assignment written to `~/.local/state/noctalia/mpvpaper/assignments.json`.
- `mpvpaper` in the mandatory AUR package set for the animated wallpaper.
- Focus-aware animated wallpaper daemon
  (`~/.local/bin/nocturne-wallpaper-focus`) that pauses mpvpaper through
  Noctalia IPC whenever any Niri window is focused, resumes playback only on
  an empty desktop, and restores playback on exit. The Noctalia mpvpaper
  plugin `auto_pause` setting is turned off so the daemon is the single pause
  controller.
- Noctalia defaults for bar opacity 0.5, shell screen corners, pixel
  lockscreen and wallpaper transitions, wallpaper transition on startup, and
  the `noctalia/mpvpaper` plugin with `video_directory =
  "~/Pictures/Wallpapers"`.
- Noctalia dock defaults: enabled with 0.5 background opacity, radius 20,
  Smart auto-hide without reserved space, and pinned apps in order: Brave
  Origin, Kitty, Thunar, Obsidian, Zed, and Spotify.
- Mandatory gaming compatibility packages: `vkd3d` in the official set and
  `dxvk-bin` plus `proton-ge-custom-bin` in the AUR set.
- Mandatory OpenCode coding harness: `opencode` in the official package set,
  Caveman with local compress max profile, RTK with hook-only filtering and
  sqlite recall, Ponytail ultra mode, and the 27-skill Lean Core set installed
  from upstream latest via `npx skills`.
- Direct OpenCode configuration management: `~/.config/opencode/opencode.json`
  is backed up and merged with Caveman proxy routes, MCP, and Ponytail plugin
  wiring, while unused legacy keys are removed; `cli.json`, Ponytail
  `config.json`, and the `caveman` wrapper are managed copies.
- Global OpenCode skill cleanup with backup under
  `~/.local/state/nocturne/harness-backups/`, replacing previous skills in
  `~/.config/opencode/skills`, `~/.agents/skills`, and `~/.claude/skills` with
  the mandatory Lean Core skills.

### Changed

- Managed configs are installed as regular file copies under
  `~/.config/nocturne/<component>/`, and integration wrappers, drop-ins, the
  Fish loader, completion, and CLI wrapper are installed as regular files under
  `~/.config` and `~/.local`. Old symlinks pointing into the repository are
  backed up and replaced, so deleting the local checkout no longer breaks the
  installed configuration.
- Niri draws focus rings and borders as outlines instead of solid background
  rectangles, so translucent windows such as Kitty keep their transparency and
  background blur when focused.
- Theme rendering emits six files: Niri, Kitty, GTK, Thunar, the btop theme,
  and the htop config. The btop and htop themes use a warm palette without
  blue, teal, or cyan accents, and retired generated `nvim.lua` and `vim.vim`
  files are removed while user-owned files are preserved.
- Core package set is now 17 packages, including Kitty, Fish, and Fastfetch;
  the mandatory official set is 103 packages, including Nano, OpenCode, and
  vkd3d; the mandatory AUR set is 7 packages, including mpvpaper, dxvk-bin,
  and proton-ge-custom-bin.
- Installed dotfile components are now eight: `niri`, `noctalia`, `kitty`,
  `fish`, `starship`, `fastfetch`, `btop`, and `opencode`, plus
  wrapper-managed `htop`.
- Installer test suite expanded to 54 tests.
- Curl bootstrap installer: `install.sh` switches to remote bootstrap mode when
  piped from curl, fetches `bootstrap.sh`, clones or fast-forward updates
  `~/nocturne` (or `NOCTURNE_DIR`, or the saved install root), refuses dirty or
  non-Nocturne directories, installs git if missing on Arch, and forwards all
  installer arguments. `bootstrap.sh` supports `NOCTURNE_DIR`,
  `NOCTURNE_REPO_URL`, `NOCTURNE_REF`, and `NOCTURNE_BOOTSTRAP_URL` overrides.
- README redesigned as a visual showcase with a hero preview GIF, screenshot
  gallery, feature table, step-by-step Quick Start, compact keybind and harness
  sections, architecture and tech stack tables, and updated documentation
  links.

### Removed

- GNU Stow dependency and symlink-based dotfile deployment.
- Unused optional editor config trees, wrapper integrations, and generated
  theme outputs for VS Code, VSCodium, Sublime Text, Emacs, Helix, Neovim, and
  Vim.
- Alacritty, Ghostty, Foot, WezTerm, Bash, and Zsh starter config trees,
  wrappers, shell completions, and generated theme outputs.
- Bash and Zsh PATH and source block modules and their managed completion
  links.

## 1.0.0-beta.1 - 2026-12-27

First beta release. Nocturne is a keyboard driven Niri and Noctalia desktop for
Arch Linux with the Nocturne Crimson theme, isolated dotfiles, a fixed package
set installer, and a matching SDDM login theme.

- Release notes: [docs/releases/v1.0.0-beta.1.md](docs/releases/v1.0.0-beta.1.md)
- Release: https://github.com/evreniel/nocturne/releases/tag/v1.0.0-beta.1

### Added

- Niri scrollable-tiling config with keybinds, window rules, and workspace
  layout, plus the isolated Niri systemd user drop-in and UWSM session
  environment.
- Noctalia shell config with the Nocturne Crimson and Nocturne Monochrome custom
  palettes for bar, launcher, notifications, lock screen, wallpaper, and OSD.
- Theme system with `nocturne-crimson` (default) and `nocturne-monochrome`
  profiles, each in `dark`, `light`, and `auto` modes, driven by shared color
  tokens with contrast checks.
- Theme rendering for ten generated files: Niri, Alacritty, Kitty, Ghostty,
  Foot, WezTerm, Neovim, Vim, GTK, and Thunar CSS.
- `nocturne` CLI wrapper with bash, zsh, and fish completions, plus theme,
  profile, update, backup, restore, prune, uninstall, and doctor commands.
- Fixed package set installer for Arch Linux: 16 core packages, 101 official
  packages, and 4 AUR packages, with automatic `paru` or `yay` detection and
  automatic `paru` bootstrap when neither helper is installed.
- Isolated dotfile layout under `~/.config/nocturne/<component>/` linked with
  GNU Stow `--no-folding`, application wrappers, legacy symlink migration, and
  backup and rollback of conflicting files.
- Nocturne SDDM login theme: an original static Qt 6 theme with user, password,
  session, keyboard, and power controls, installed with system config and
  managed backups.
- GTK 3, GTK 4, and Thunar CSS generated from the active theme and installed
  into `~/.config/gtk-3.0` and `~/.config/gtk-4.0`.
- Default `Ellen.png` wallpaper copied to `~/Pictures/Wallpapers/Ellen.png` and
  applied to a running Noctalia shell.
- Optional reference config trees for other terminals, shells, CLI tools, and
  editors under `stow/`.
- Installer test suite with 47 sandboxed tests and theme asset validation for
  both profiles and all four variants.
- CI workflows for shell, config, and generated theme validation, pull request
  metadata checks, Gitleaks secret scanning, and Trivy filesystem scanning.

### Changed

- Repository rebuilt as Nocturne on 2026-12-26 from the earlier Event Loop
  Visualizer repository.
- Dotfile management consolidated to three linked components (`niri`,
  `noctalia`, `alacritty`) and a fixed package set. Package and component
  selection flags, the package catalog command, and the `aur_helper` profile
  field were removed.
- Noctalia reads its configuration and palettes from
  `~/.config/nocturne/noctalia` through `NOCTALIA_CONFIG_HOME` in the Niri
  systemd drop-in and UWSM environment file.
- Installer profiles now store only `backup_retention`; old `packages`,
  `components`, and `aur_helper` entries are accepted and ignored.
- Setup resets the theme to `nocturne-crimson` dark and replaces the default
  wallpaper on every run.

### Fixed

- SDDM power controls now render through a `ListModel` with typed delegate
  roles instead of undefined `modelData`.
- Thunar titlebar, header bar, and header backgrounds now render opaque
  `surface` colors instead of transparent areas that flickered under the Niri
  focus ring.
- Noctalia spawned from Niri or UWSM now receives `NOCTALIA_CONFIG_HOME` and
  reads the Nocturne palette and wallpaper.

### Security

- Installer hardening for path validation, backup snapshots, restore
  ownership, shell block updates, and input validation.
- Gitleaks secret scan over full history and Trivy filesystem scan for HIGH
  and CRITICAL findings on push, pull request, and weekly schedule.
- Repository rulesets `main-protection` and `release-tags` require pull
  requests, signed commits, required checks, and protect version tags.
