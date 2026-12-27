# Setup

Machine setup and management for Nocturne, from a minimal Arch Linux install
or an existing desktop.

## What the installer does

`./install.sh` runs three layers:

1. **Packages**: checks the fixed core and mandatory package set. Missing
   official packages are installed from the Arch repositories with one
   `sudo pacman -Syu --needed --noconfirm` transaction. Missing AUR packages
   are installed with an existing helper (`paru`, or `yay` when `paru` is
   absent); if neither exists, `paru` is bootstrapped automatically. If every
   requirement is already present, pacman is not touched; sudo is still used
   for the SDDM theme and service installation.
2. **Dotfiles**: removes historical Nocturne layout symlinks, scans the
   isolated config targets and integration paths for conflicts, backs up
   anything in the way, links the `niri`, `noctalia`, and `alacritty` config
   components with `stow --no-folding`, and validates the Niri and Noctalia
   configs when those tools are present. A stow or validation failure restores
   the previous state. Setup also installs application wrappers, the Niri
   systemd drop-in, the UWSM Niri environment file, the `nocturne` CLI
   wrapper, shell completions, and a managed PATH block.
3. **Theme, wallpaper, and login manager**: writes ten generated theme files
   under `~/.local/state/nocturne/theme/` for the saved profile and mode, or
   `nocturne-crimson` dark on a fresh install, applies the palette to a running
   Noctalia shell, and installs the GTK 3, GTK 4, and Thunar CSS into
   `~/.config/gtk-3.0` and `~/.config/gtk-4.0` after backing up conflicting
   files. Setup copies `data/wallpapers/Ellen.png` to
   `~/Pictures/Wallpapers/Ellen.png`, overwriting any existing file, clears
   saved Noctalia wallpaper overrides, and applies the wallpaper to a running
   Noctalia shell. It also installs the Nocturne SDDM theme under
   `/usr/share/sddm/themes/nocturne`, selects it in
   `/etc/sddm.conf.d/99-nocturne.conf`, and enables `sddm.service`.

Run it as your normal user. The script refuses to run as root and uses sudo or
doas for package installation and for the SDDM theme and service installation.
Setup has no wizard and no package, group, or component selection flags.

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
- `uwsm`: session launcher; reads `NIRI_CONFIG` and
  `NOCTALIA_CONFIG_HOME` from `~/.config/uwsm/env-niri.d/nocturne`
- `sddm`: display manager; Nocturne installs and enables its login theme
- `thunar`: file manager themed by the generated GTK 3 and GTK 4 CSS
- `alacritty`: terminal on `Mod+T`
- `swaylock`: screen lock on `Super+Alt+L`
- `xwayland-satellite`: X11 application support
- `xdg-desktop-portal`, `xdg-desktop-portal-gnome`, `xdg-desktop-portal-gtk`:
  screencasting and file picker portals
- `pipewire`, `pipewire-pulse`, `wireplumber`: audio and volume control
- `playerctl`: media keys
- `noto-fonts`: installed only when `fc-list` reports no fonts

Mandatory official packages (101):

```text
age aircrack-ng bat bind binwalk btop buildah checksec chromium clamav
curl discord dnsmasq dsniff edk2-ovmf ettercap exploitdb eza fail2ban
fastfetch fd ffmpeg firefox firejail fzf gamemode gdb ghidra git gnupg
gobuster hashcat hcxdumptool hcxtools htop hydra iproute2 john jq kdenlive
kismet libreoffice-fresh libvirt ltrace lynis mangohud masscan metasploit
mitmproxy mpv mtr nikto nmap noto-fonts-emoji obs-studio obsidian
openbsd-netcat openssh openssl pacman-contrib pass patchelf podman
podman-compose qemu-full radare2 reaver reflector ripgrep rizin rkhunter
rsync skopeo socat sops sqlmap starship steam strace swtpm tcpdump
tealdeer telegram-desktop traceroute ttf-jetbrains-mono-nerd
ttf-nerd-fonts-symbols ufw unzip virt-manager wget whois wifite wine
winetricks wireshark-cli wireshark-qt yara zaproxy zathura zed zoxide
```

Mandatory AUR packages (4):

```text
brave-origin-bin feroxbuster ffuf suricata
```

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

Setup runs non-interactively:

1. Missing core, official, and AUR packages are listed and installed. On
   Arch the package step is a full system upgrade, as required before
   installing packages. Configs are not touched if pacman fails.
2. Missing AUR packages are installed with the detected AUR helper
   (`paru`, or `yay` when `paru` is absent). If neither is installed, `paru`
   is bootstrapped from the AUR automatically without a prompt. AUR builds run
   as your user with `makepkg`, never as root.
3. Historical Nocturne symlinks are removed before conflict scanning.
   Existing files or symlinks at the isolated targets
   (`~/.config/nocturne/<component>/...`), integration paths
   (`~/.local/bin/alacritty`, `~/.local/bin/noctalia`, the Niri drop-in),
   and parent paths along those routes are copied to
   `~/.local/state/nocturne/backups/<timestamp>/` with a `manifest.tsv`.
   Native config locations such as `~/.config/niri` are never touched.
4. `stow --no-folding -d stow -t "$HOME" -R niri noctalia alacritty`
   creates the symlinks under `~/.config/nocturne/<component>/`. Application
   wrappers link to `data/integration/wrapper.sh`, Niri gets
   `~/.config/systemd/user/niri.service.d/nocturne.conf`, and the `nocturne`
   wrapper and bash, zsh, and fish completions are linked. `niri validate`
   and `noctalia config validate` check the installed files when those tools
   are available. If validation fails, installed links are removed and the
   backup snapshot is restored.
5. Ten theme files are generated under `~/.local/state/nocturne/theme/` and
   written atomically with mode 644. They cover Niri, Alacritty, Kitty,
   Ghostty, Foot, WezTerm, Neovim, Vim, and the GTK/Thunar CSS pair. Generated
   Niri colors are validated with `niri validate` when Niri is installed.
   Setup always resets the theme state to default `nocturne-crimson` dark,
   overwriting any saved profile or mode, and applies it to a running Noctalia
   shell. The generated `gtk.css` and `thunar.css` are installed to both
   `~/.config/gtk-3.0/` and `~/.config/gtk-4.0/`; existing non-Nocturne files
   are backed up under `~/.local/state/nocturne/gtk-backups/` and restored by
   `uninstall`.
6. `data/wallpapers/Ellen.png` is copied to
   `~/Pictures/Wallpapers/Ellen.png` with mode 644, replacing any existing
   file at that path. Saved `path` values for `[wallpaper.default]`,
   `[wallpaper.last]`, and `[wallpaper.monitors.<connector>]` are removed
   from `~/.local/state/noctalia/settings.toml`, and a running Noctalia shell
   receives `noctalia msg wallpaper-set ~/Pictures/Wallpapers/Ellen.png`.
   The shipped Noctalia config declares the same path under
   `[wallpaper.default]`.
7. The static Nocturne SDDM theme is installed to
   `/usr/share/sddm/themes/nocturne` together with `Ellen.png`. Existing SDDM
   theme or config files are backed up under
   `~/.local/state/nocturne/sddm-backups/`. Setup writes
   `/etc/sddm.conf.d/99-nocturne.conf` with `Current=nocturne` and runs
   `sudo systemctl enable sddm.service`. A failed install restores the
   previous files and removes the backup snapshot it just created. When
   `--skip-packages` is used and the `sddm` command is absent, this step is
   skipped with a message.
8. The managed PATH block is written to the shell reported by `$SHELL`
   (`~/.bashrc`, `~/.zshrc`, or `~/.config/fish/conf.d/nocturne-path.fish`).
   Existing rc files are backed up to `~/.local/state/nocturne/shell-backups/`
   before a block is added, and `~/.local/state/nocturne/path-blocks.tsv`
   tracks created files. Setup does not add shell source blocks because no
   optional shell components are linked; `uninstall` still removes any source
   blocks left by older Nocturne versions.

## Fixed packages and components

Packages and dotfile components are fixed. Unselected packages and the former
package catalog were removed, along with the `catalog` command and the
`--packages`, `--groups`, `--components`, `--wizard`, and `--no-wizard` flags.
Unknown options and commands fail with an error.

Linked dotfile components:

| Component | Managed config paths and integration |
| --- | --- |
| `niri` | `~/.config/nocturne/niri/config.kdl`; drop-in `~/.config/systemd/user/niri.service.d/nocturne.conf`; UWSM `~/.config/uwsm/env-niri.d/nocturne` |
| `noctalia` | `~/.config/nocturne/noctalia/config.toml` and palettes; wrapper `~/.local/bin/noctalia` |
| `alacritty` | `~/.config/nocturne/alacritty/alacritty.toml`; wrapper `~/.local/bin/alacritty` |

Optional starter config trees for other terminals, shells, CLI tools, and
editors remain in `stow/` for reference, but the installer does not link them
and their applications are not configured. The theme renderer still generates
all ten theme files so those configs work if used manually.

`data/wallpapers/Ellen.png` is the shipped default wallpaper asset. Setup
copies it to `~/Pictures/Wallpapers/Ellen.png` on every run, replacing any
existing file at that destination. The file is a plain copy, not a Stow
symlink, and `uninstall` leaves it in place. The same image is installed as
`Ellen.png` inside the Nocturne SDDM theme and shown beside the login form.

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

Stow manages these config files for the core components:

- `~/.config/nocturne/niri/config.kdl`
- `~/.config/nocturne/noctalia/config.toml`
- `~/.config/nocturne/noctalia/palettes/NocturneCrimson.json`
- `~/.config/nocturne/noctalia/palettes/NocturneMonochrome.json`
- `~/.config/nocturne/alacritty/alacritty.toml`

With `--no-folding`, `~/.config/nocturne/<component>` directories are real
directories, so extra files or app-generated state stay outside the
repository. Native locations such as `~/.config/niri`, `~/.config/noctalia`,
and `~/.config/alacritty` are never modified. Generated theme files live
outside `~/.config` under `~/.local/state/nocturne/theme/` and are not
symlinks into the repository. They cover Niri, Alacritty, Kitty, Ghostty,
Foot, WezTerm, Neovim, and Vim, and are regenerated by
`./install.sh theme set` or setup. The default wallpaper is copied to
`~/Pictures/Wallpapers/Ellen.png` and is not managed as a symlink.
`~/.local/state/noctalia/settings.toml` is app-managed state; setup only
removes stale wallpaper path keys from it, leaving other settings intact.
GTK and Thunar CSS is copied as regular files to
`~/.config/gtk-3.0/gtk.css`, `~/.config/gtk-3.0/thunar.css`,
`~/.config/gtk-4.0/gtk.css`, and `~/.config/gtk-4.0/thunar.css`; existing
files are backed up before replacement. The SDDM theme and configuration are
installed under `/usr/share/sddm/themes/nocturne` and `/etc/sddm.conf.d` with
their own backup under `~/.local/state/nocturne/sddm-backups/`.

Each linked component points its application at the isolated tree through
`data/integration/links.tsv`:

- **Niri** uses `~/.config/systemd/user/niri.service.d/nocturne.conf`, which
  sets `NIRI_CONFIG=%h/.config/nocturne/niri/config.kdl` and
  `NOCTALIA_CONFIG_HOME=%h/.config/nocturne` for the user `niri.service`, and
  `~/.config/uwsm/env-niri.d/nocturne`, which exports the same variables for
  UWSM Niri session units.
- **Wrappers** in `~/.local/bin` are symlinks to
  `data/integration/wrapper.sh`. The wrapper derives the real command from its
  own name, finds the real binary outside `~/.local/bin`, and applies the
  isolated config path. Alacritty uses `--config-file`; Noctalia receives
  `NOCTALIA_CONFIG_HOME`. The wrapper still supports other application names
  for manual use with optional trees.
- **Noctalia** reads its config and palettes from
  `~/.config/nocturne/noctalia/`.
- **Alacritty** imports the generated colors from
  `~/.local/state/nocturne/theme/alacritty.toml`.

Setup also links:

- `~/.local/bin/nocturne` to the repository CLI wrapper
- `~/.local/share/bash-completion/completions/nocturne`
- `~/.local/share/zsh/site-functions/_nocturne`
- `~/.local/share/fish/completions/nocturne.fish`

Managed PATH blocks use `# >>> nocturne path >>>` and
`# <<< nocturne path <<<` markers in `~/.bashrc`, `~/.zshrc`, or
`~/.config/fish/conf.d/nocturne-path.fish`, following `$SHELL`. Existing rc
files are copied to `~/.local/state/nocturne/shell-backups/` before the block
is added, and `~/.local/state/nocturne/path-blocks.tsv` tracks created files.
Symlinked rc files are left untouched.

Managed source blocks from older versions use `# >>> nocturne source >>>` and
`# <<< nocturne source <<<` markers. The remaining source block helpers are
kept so `uninstall` can remove those blocks without touching user content.

## Installer commands

```bash
./install.sh                  # install fixed packages, link core configs, reset theme and wallpaper
./install.sh doctor           # read-only package, config, theme, service, and backup report
./install.sh --dry-run        # show planned actions without changing anything
./install.sh --skip-packages  # skip package checks and pacman, install configs, theme, and wallpaper
./install.sh restore          # restore the latest backup snapshot
./install.sh restore <name>   # restore a named or path snapshot
./install.sh uninstall        # remove symlinks and shell blocks, restore GTK and SDDM backups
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

When a file at a managed isolated path such as
`~/.config/nocturne/niri/config.kdl`, an integration target such as
`~/.local/bin/alacritty` or
`~/.config/systemd/user/niri.service.d/nocturne.conf`, or a parent path along
those routes is a real file, a directory, or a symlink not pointing into this
clone, setup moves it into a timestamped snapshot before linking. A real
`~/.config/nocturne/niri` directory with other files is kept; only the
conflicting file is moved. A native `~/.config/niri` file is left alone. The
PATH block appends to existing rc content instead of replacing the file; its
backup lives separately under `~/.local/state/nocturne/shell-backups/`.

Backups live at:

```text
~/.local/state/nocturne/backups/<timestamp>/
  manifest.tsv
  .config/nocturne/niri/config.kdl
  .config/nocturne/noctalia/config.toml
  .config/nocturne/alacritty/alacritty.toml
```

`manifest.tsv` stores the entry type, relative path, and original symlink
target for each moved path. Running setup again after a successful install is
idempotent and creates no new backup.

Historical symlinks created by older Nocturne layouts (for example
`~/.config/niri/config.kdl`, `~/.config/noctalia`, `~/.bashrc`, or
`~/.config/fish/config.fish` pointing into this repository) are removed before
conflict scanning and replaced with the isolated layout. They are not treated
as user conflicts.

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
overwritten. The original snapshot is kept and can be restored again. Managed
PATH and legacy source blocks stay in place until `uninstall`; missing sourced
configs are skipped by their `[ -r ... ]` guards. After a successful restore,
old snapshots are rotated while protecting both the restored source snapshot
and the new pre-restore snapshot.

### Uninstall

`./install.sh uninstall` removes only symlinks that point into the current
clone, including the CLI wrapper, completions, application wrappers, the
Niri drop-in, and the UWSM Niri environment file, plus folded directory
symlinks from older Stow invocations. It also removes managed source blocks
and PATH blocks, and deletes a shell rc file that Nocturne created itself when
a block was its only content. Generated GTK and Thunar CSS files are removed
and backed-up CSS files are restored. The Nocturne SDDM theme and configuration
are removed and their backup, when present, is restored; `sddm.service` stays
enabled. Shell backups, user-created files, extra configs, native configs,
backup snapshots, and the copied wallpaper at
`~/Pictures/Wallpapers/Ellen.png` are left untouched. A user file at
`~/.local/bin/nocturne` or `~/.local/bin/<cmd>` is never deleted.

### Doctor

`./install.sh doctor` is read-only and reports:

- core package status, package satisfaction counts, missing packages, and
  font availability
- installed AUR helpers
- managed symlink status, conflicts, backup count, latest snapshot, and
  retention
- PipeWire socket and user service process state
- saved theme state, resolved variant, generated files, and Noctalia runtime
- managed source-block status, PATH block status, and whether `nocturne` is on
  `PATH`

## Existing install without package changes

```bash
./install.sh --skip-packages
```

This skips pacman and AUR entirely and only requires `stow`. Missing runtime
commands such as `niri` or `noctalia` produce warnings, not failures. The
theme layer still generates the local theme files, installs GTK and Thunar
CSS, copies the default wallpaper, and clears saved overrides. Noctalia is
updated when it is running. If `sddm` is installed, its Nocturne theme and
service are still applied; otherwise the SDDM step is skipped with a message.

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
dotfiles, CLI links, PATH block, and theme with packages skipped. It reloads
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
removes only symlinks that match known historical Nocturne targets, replaces
them with links under `~/.config/nocturne/`, and adds the matching wrappers
and systemd drop-in. Native configs and real user files are left alone and
backed up only if they conflict with a new isolated target.

Noctalia hot reloads its TOML files, and setup resets the theme to default
`nocturne-crimson` dark, regenerates all ten generated targets, reinstalls the
GTK and Thunar CSS, replaces `~/Pictures/Wallpapers/Ellen.png`, clears stale
Noctalia wallpaper overrides, and applies the wallpaper when Noctalia is
reachable. It also refreshes the SDDM theme when `sddm` is installed. Niri
normally reloads config changes live; save `config.kdl` once or restart the
session if colors do not refresh.

## Tests

```bash
for file in install.sh lib/*.sh cli/bin/nocturne cli/completions/nocturne.bash tests/installer_test.sh data/integration/wrapper.sh; do
  bash -n "$file"
done
shellcheck -x install.sh lib/*.sh cli/bin/nocturne cli/completions/nocturne.bash tests/installer_test.sh data/integration/wrapper.sh
fish -n cli/completions/nocturne.fish
if command -v zsh >/dev/null; then zsh -n cli/completions/_nocturne; fi
python3 tests/theme_assets_test.py
bash tests/installer_test.sh
```

The installer suite uses a temporary HOME and a sandboxed PATH with command
stubs. It exercises fresh minimal setup, preinstalled packages, partial and
stale symlinks, backups, rollback, uninstall, restore ownership, dry-run,
non-Arch fallback, doctor reports, fixed package and component lists, removed
CLI flags, legacy layout migration, integration wrappers and drop-ins, native
config preservation, shell PATH behavior, AUR helper auto-detection and
bootstrap, retention-only install profiles, backup rotation, theme switching,
preview, auto fallback, Noctalia IPC failures, theme state validation,
default wallpaper copy, overwrite, and Noctalia sync, UWSM environment
delivery, GTK and Thunar CSS installation and restore, and SDDM theme
installation, backup, rollback, and uninstall.
GNU Stow is used when available; local runs can point `PATH` at a Stow
installation, and CI runs against the real Stow package.

`tests/theme_assets_test.py` validates token files and contrast, Noctalia
palette JSON, static config syntax and wiring, the SDDM theme metadata and
palette wiring, the UWSM integration link, and renders all ten generated
theme files for every profile and variant in a temporary HOME. When local
tools are present it also runs `niri validate`, `luac -p`, headless Neovim
loads, and `foot --check-config` against generated files. CI additionally runs
`starship print-config`, `fastfetch --format json`, btop config key checks,
shell syntax checks, and a generated theme pass after
`./install.sh theme set`.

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
- **A terminal or editor still uses default colors**: run
  `./install.sh theme set <profile> <mode>` to generate all ten files, check
  `./install.sh theme` for their paths, and confirm the shipped include,
  import, or load line is present. Optional editor config trees are not
  linked by the installer.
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
  `python3 tests/theme_assets_test.py`. Theme state lives under
  `~/.local/state/nocturne/theme/`; an invalid state file is reported by
  `./install.sh theme` and replaced on the next `theme set` or `theme mode`.
- **Noctalia palette stays on the old colors**: Noctalia was not reachable
  when the theme command ran. Start the session and rerun
  `./install.sh theme set <profile> <mode>` or
  `./install.sh theme mode <mode>`.
- **Wallpaper stays on an old image**: rerun `./install.sh --skip-packages`
  to replace `~/Pictures/Wallpapers/Ellen.png` and clear saved Noctalia
  wallpaper overrides, then restart Noctalia if it was already running.
- **`nocturne: command not found`**: open a new shell or source your shell
  config so `~/.local/bin` is on `PATH`, then run `nocturne doctor`.
- **Too many backups**: run `nocturne prune 10` or lower the retention with
  `--backup-retention`; active and pre-restore snapshots are never removed by
  rotation.
