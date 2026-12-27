# Setup

Machine setup and management for Nocturne, from a minimal Arch Linux install
or an existing desktop.

## What the installer does

`./install.sh` runs three layers:

1. **Packages**: checks the core package set and any optional catalog packages
   you select. Missing official packages are installed from the Arch
   repositories with one `sudo pacman -Syu --needed --noconfirm` transaction.
   AUR packages use an installed helper (`paru`, or `yay` when `paru` is
   absent); if neither exists, `paru` is bootstrapped automatically. If every
   requirement is already present, pacman and sudo are not touched.
2. **Dotfiles**: removes historical Nocturne layout symlinks, scans the
   isolated config targets and integration paths for conflicts, backs up
   anything in the way, links the selected config components with
   `stow --no-folding`, and validates the Niri and Noctalia configs when those
   tools are present. A stow or validation failure restores the previous
   state. Setup also installs application wrappers, shell integrations, the
   Niri systemd drop-in, the `nocturne` CLI wrapper, shell completions, and
   managed PATH blocks.
3. **Theme**: writes eight generated color files under
   `~/.local/state/nocturne/theme/` for the saved profile and mode, or
   `nocturne-crimson` dark on a fresh install, and applies the palette to a
   running Noctalia shell. The generated set covers Niri, Alacritty, Kitty,
   Ghostty, Foot, WezTerm, Neovim, and Vim.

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

### Optional component configs

`data/catalog/components.tsv` defines the core components and 18 optional config
components. Core defaults select only `niri`, `noctalia`, and `alacritty`.
Optional components are linked only when selected, and their packages are
never selected automatically.

| Group | Components | Package notes |
| --- | --- | --- |
| Terminals | `kitty`, `ghostty`, `foot`, `wezterm` | official packages |
| Shells | `bash`, `zsh`, `fish` | `bash` needs no package entry; configs live under `~/.config/nocturne/<shell>/` and are loaded through source blocks or the fish entry |
| CLI tools | `starship`, `btop`, `fastfetch` | official packages |
| Editors | `zed`, `code`, `vscodium`, `neovim`, `helix`, `vim`, `emacs`, `sublime-text` | `vscodium` uses the AUR `vscodium-bin` package and `sublime-text` uses AUR `sublime-text-4`; commands are `codium`, `nvim`, `zeditor`, `hx`, and `subl` where they differ from package names |

A component is available when its package is selected in the run, its package
is installed (checked with its command or `pacman -T`), or its command is on
`PATH`. `bash` has no package entry and is available whenever the `bash`
command exists. Shipped optional configs are starter configs:
- Zed, Helix, Emacs, Sublime Text, VS Code, and VSCodium use static Nocturne
  Crimson dark themes or color customizations.
- Terminal configs and Neovim/Vim include or import the generated files under
  `~/.local/state/nocturne/theme/`.
- Recommended extensions and plugins are listed in [Theming](theming.md).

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
2. Missing selected AUR packages are installed with the detected AUR helper
   (`paru`, or `yay` when `paru` is absent). If neither is installed, `paru` is
   bootstrapped from the AUR automatically without a prompt. AUR builds run as
   your user with `makepkg`, never as root.
3. Historical Nocturne symlinks are removed before conflict scanning.
   Existing files or symlinks at the isolated targets
   (`~/.config/nocturne/<component>/...`), integration paths
   (`~/.local/bin/<cmd>`, the Niri drop-in, the fish entry), and parent paths
   along those routes are copied to
   `~/.local/state/nocturne/backups/<timestamp>/` with a `manifest.tsv`.
   Native config locations such as `~/.config/niri` are never touched.
4. `stow --no-folding -d stow -t "$HOME" -R ...` creates the symlinks under
   `~/.config/nocturne/<component>/`. Application wrappers link to
   `data/integration/wrapper.sh`, the fish entry links to
   `data/integration/fish-nocturne.fish`, Niri gets
   `~/.config/systemd/user/niri.service.d/nocturne.conf`, and the `nocturne`
   wrapper and completions are linked. `niri validate` and
   `noctalia config validate` check the installed files when those tools are
   available. If validation fails, installed links are removed and the backup
   snapshot is restored.
5. Eight theme files are generated under `~/.local/state/nocturne/theme/` and
   written atomically with mode 644. Generated Niri colors are validated with
   `niri validate` when Niri is installed. A running Noctalia shell receives
   the saved palette and mode; an existing saved theme is kept.
6. Managed source blocks are added to `~/.bashrc` and `~/.zshrc` for selected
   bash and zsh components without deleting user content. Existing rc files
   are copied to `~/.local/state/nocturne/shell-backups/` before a block is
   added, and `~/.local/state/nocturne/source-blocks.tsv` tracks them. The
   managed PATH block is then written to the selected shell targets or
   `$SHELL` fallback; fish gets a separate
   `~/.config/fish/conf.d/nocturne-path.fish` next to the fish entry.

## Interactive wizard

The wizard opens by default on a TTY when no selection flags are passed.

On an interactive terminal the wizard runs as a full-screen TUI using the
Nocturne Crimson palette and an Ellen Joe inspired shark-fin banner:

- Arrow keys or `j`/`k` move, and `PgUp`, `PgDn`, `Home`, and `End` jump.
- `Space` toggles the highlighted item in multi-select lists and `Enter`
  submits the screen. In single-select screens such as profiles and
  confirmation, the highlighted row is the choice.
- `A` toggles every visible unlocked item in multi-select lists.
- The package selection screen is filterable: type to narrow by name,
  description, or tag, use `Backspace` to edit, and `Ctrl+U` to clear. `Space`
  toggles the highlighted match and `Enter` confirms the selection.
- Locked components are marked `[-]` and show why they are unavailable, such
  as `package ghostty is not installed or selected`. They cannot be toggled.
- `Esc` or `Q` aborts the wizard without changes. In the profile name input,
  `Esc` skips saving the profile and `Enter` on a blank name does the same.

When stdin or stdout is not a terminal, or `--wizard` is forced through piped
input, the wizard falls back to line-based prompts:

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
  status. Every catalog component ships config files. Core components are
  always ready; an optional component is ready when its package is installed
  or was selected earlier in the wizard, and otherwise shows the reason, such
  as `package ghostty is not installed or selected`. Enter numbers, IDs,
  `all`, `core`, or `none`; `all` adds every available component, and a blank
  answer also selects all available components.
- If any AUR package is selected, the installer uses `paru` or `yay` when one
  is already installed, and otherwise bootstraps `paru` from the AUR
  automatically without asking.
- The wizard offers to save the selection as an install profile, prints the
  full install summary, and asks for confirmation before changing anything.
- An invalid answer is rejected with a prompt; EOF aborts without changes.

Use `--wizard` to force the wizard on a TTY or through scripted input, and
`--no-wizard` to disable it. Non-TTY runs never open the wizard and use the
core defaults unless flags or a profile provide a selection.

## Catalog and selection

The catalog contains 21 package groups and 132 packages, including 8 AUR
entries. AUR entries are labeled `[AUR]` in the catalog and package lists.

```bash
./install.sh catalog                  # list all groups and packages
./install.sh catalog browser          # search names and descriptions
./install.sh catalog brave-bin        # show an AUR entry with its tag
```

Headless selection flags:

```bash
./install.sh --packages kitty,starship --components core,kitty,starship --dry-run
./install.sh --groups cli-quality --components core,btop,fastfetch
./install.sh --packages brave-bin
./install.sh --components niri,noctalia,alacritty
./install.sh --components all
./install.sh --skip-packages --components core,kitty,starship
```

- `--packages <list>` adds catalog packages by name.
- `--groups <list>` adds every package in the listed groups.
- `--components <list>` accepts component IDs, `core`, `all`, or `none`.
  `core` selects `niri`, `noctalia`, and `alacritty`. Optional components must
  be available: select their package in the same run with `--packages`, or
  have the package or command installed already. `all` selects every available
  component, which always includes the core components and `bash` and includes
  other optional components when their package or command is available.
  `--skip-packages` cannot make a missing package available; use it after
  installing the optional tools yourself.
- `--backup-retention <n>` sets how many backup snapshots to keep.
- `--save-profile <name>` saves the final selection as a profile.
- `--skip-packages` only sets up dotfiles, CLI, and theme; it cannot be
  combined with package or group selection.

Optional components and their config paths:

| Component | Packages | Managed config paths and integration |
| --- | --- | --- |
| `kitty` | `kitty` | `~/.config/nocturne/kitty/kitty.conf`; wrapper `kitty` |
| `ghostty` | `ghostty` | `~/.config/nocturne/ghostty/config`; wrapper `ghostty` |
| `foot` | `foot` | `~/.config/nocturne/foot/foot.ini`; wrapper `foot` |
| `wezterm` | `wezterm` | `~/.config/nocturne/wezterm/wezterm.lua`; wrapper `wezterm` |
| `bash` | none | `~/.config/nocturne/bash/bashrc`; source block in `~/.bashrc` |
| `zsh` | `zsh` | `~/.config/nocturne/zsh/zshrc`; source block in `~/.zshrc` |
| `fish` | `fish` | `~/.config/nocturne/fish/config.fish`; entry `~/.config/fish/conf.d/nocturne.fish` |
| `starship` | `starship` | `~/.config/nocturne/starship/starship.toml`; wrapper `starship` |
| `btop` | `btop` | `~/.config/nocturne/btop/btop.conf`, `themes/nocturne.theme`; wrapper `btop` |
| `fastfetch` | `fastfetch` | `~/.config/nocturne/fastfetch/config.jsonc`; wrapper `fastfetch` |
| `zed` | `zed` | `~/.config/nocturne/zed/settings.json`, `keymap.json`, `themes/nocturne-crimson.json`; wrapper `zeditor` |
| `code` | `code` | `~/.config/nocturne/code/User/settings.json`, `keybindings.json`; wrapper `code` |
| `vscodium` | `vscodium-bin` | `~/.config/nocturne/vscodium/User/settings.json`, `keybindings.json`; wrapper `codium` |
| `neovim` | `neovim` | `~/.config/nocturne/neovim/init.lua`; wrapper `nvim` |
| `helix` | `helix` | `~/.config/nocturne/helix/config.toml`, `themes/nocturne.toml`; wrapper `hx` |
| `vim` | `vim` | `~/.config/nocturne/vim/vimrc`; wrapper `vim` |
| `emacs` | `emacs` | `~/.config/nocturne/emacs/init.el`, `themes/nocturne-crimson-theme.el`; wrapper `emacs` |
| `sublime-text` | `sublime-text-4` | `~/.config/nocturne/sublime-text/Packages/User/Preferences.sublime-settings`, `Nocturne.sublime-color-scheme`; wrapper `subl` |

AUR packages remain optional and are never selected by default. AUR
installation auto-detects `paru` or `yay` and checks for `git`, `make`, `gcc`,
and `fakeroot` before building a missing helper. When neither helper is
installed, `paru` is bootstrapped from `https://aur.archlinux.org/paru.git`
automatically. On non-Arch systems, selected AUR packages are skipped with a
warning.

## Install profiles

Profiles live in `~/.config/nocturne/install.conf`. Each profile stores the
selected packages, components, and backup retention. Legacy `aur_helper`
lines are accepted and ignored; the AUR helper is auto-detected.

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
`./install.sh theme set` or setup.

Each selected component points its application at the isolated tree through
`data/integration/links.tsv`:

- **Niri** uses `~/.config/systemd/user/niri.service.d/nocturne.conf`, which
  sets `NIRI_CONFIG=%h/.config/nocturne/niri/config.kdl` for the user
  `niri.service`.
- **Wrappers** in `~/.local/bin` are symlinks to
  `data/integration/wrapper.sh`. The wrapper derives the real command from its
  own name, finds the real binary outside `~/.local/bin`, and applies the
  isolated config path. Terminals use their config flags or environment
  variables (`--config-file`, `KITTY_CONFIG_DIRECTORY`, `--config`,
  `WEZTERM_CONFIG_FILE`); Neovim and Vim use `-u`; Emacs uses
  `--init-directory`; btop uses `--config` and `--themes-dir`; fastfetch uses
  `--config`; Helix, Zed, and Sublime Text receive `XDG_CONFIG_HOME`; VS Code
  and VSCodium receive `--user-data-dir`; Noctalia receives
  `NOCTALIA_CONFIG_HOME`; Starship receives `STARSHIP_CONFIG`.
- **Bash and zsh** get managed source blocks in `~/.bashrc` and `~/.zshrc`
  that source `~/.config/nocturne/bash/bashrc` and
  `~/.config/nocturne/zsh/zshrc`.
- **Fish** gets `~/.config/fish/conf.d/nocturne.fish`, which sources
  `~/.config/nocturne/fish/config.fish` when present.

Editor-specific notes:

- **Zed** reads `~/.config/nocturne/zed/themes/nocturne-crimson.json` through
  `~/.config/nocturne/zed/settings.json` when launched through the `zeditor`
  wrapper. Its theme mode is `system` and both light and dark resolve to
  Nocturne Crimson. The dictionary includes `author`, `name`, `themes`, and
  `$schema` for Zed theme schema v0.2.0.
- **VS Code and VSCodium** wrappers pass `--user-data-dir` under the isolated
  config root and use the built-in `Default Dark Modern` theme with
  `workbench.colorCustomizations` and `editor.tokenColorCustomizations`; no
  local theme extension is required.
- **Neovim** is launched with `-u ~/.config/nocturne/neovim/init.lua` and
  loads `~/.local/state/nocturne/theme/nvim.lua` with `dofile`;
  `:NocturneTheme` reloads it.
- **Vim** is launched with `-u ~/.config/nocturne/vim/vimrc` and sources
  `~/.local/state/nocturne/theme/vim.vim` when present.
- **Helix** (`hx`) runs with `XDG_CONFIG_HOME=~/.config/nocturne` and loads
  the static dark theme from
  `~/.config/nocturne/helix/themes/nocturne.toml` through `config.toml`.
- **Emacs** runs with
  `--init-directory=~/.config/nocturne/emacs`. It adds `themes/` to
  `custom-theme-load-path` and loads the `nocturne-crimson` deftheme.
- **Sublime Text 4** (`subl`) runs with
  `XDG_CONFIG_HOME=~/.config/nocturne` and uses
  `Preferences.sublime-settings` to select `Nocturne.sublime-color-scheme`
  with `Default Dark.sublime-theme`.
- **Shell starters** source optional local files: `~/.bashrc.local`,
  `~/.zshrc.local`, and `~/.config/fish/config.local.fish`. They integrate
  Starship, fzf, and zoxide only when those commands exist.

Setup also links:

- `~/.local/bin/nocturne` to the repository CLI wrapper
- `~/.local/share/bash-completion/completions/nocturne`
- `~/.local/share/zsh/site-functions/_nocturne`
- `~/.local/share/fish/completions/nocturne.fish`

Managed source blocks use `# >>> nocturne source >>>` and
`# <<< nocturne source <<<` markers in `~/.bashrc` and `~/.zshrc`. Existing
rc content is kept, and a symlinked rc file is left untouched rather than
replaced. Existing rc files are copied to
`~/.local/state/nocturne/shell-backups/` before a source block is added, and
`~/.local/state/nocturne/source-blocks.tsv` tracks created blocks.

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
./install.sh uninstall        # remove Nocturne symlinks and managed shell blocks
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

When a file at a managed isolated path such as
`~/.config/nocturne/niri/config.kdl`, `~/.config/nocturne/kitty/kitty.conf`, an
integration target such as `~/.local/bin/alacritty`,
`~/.config/fish/conf.d/nocturne.fish`, or
`~/.config/systemd/user/niri.service.d/nocturne.conf`, or a parent path along
those routes is a real file, a directory, or a symlink not pointing into this
clone, setup moves it into a timestamped snapshot before linking. A real
`~/.config/nocturne/niri` directory with other files is kept; only the
conflicting file is moved. A native `~/.config/niri` file is left alone. Shell
source and PATH blocks append to existing `~/.bashrc` and `~/.zshrc` content
instead of replacing the files; their backups live separately under
`~/.local/state/nocturne/shell-backups/`.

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
shell source and PATH blocks stay in place until `uninstall`; missing sourced
configs are skipped by their `[ -r ... ]` guards. After a successful restore,
old snapshots are rotated while protecting both the restored source snapshot
and the new pre-restore snapshot.

### Uninstall

`./install.sh uninstall` removes only symlinks that point into the current
clone, including the CLI wrapper, completions, application wrappers, the Niri
drop-in, and the fish entry, plus folded directory symlinks from older Stow
invocations. It also removes managed source blocks and PATH blocks, and
deletes a shell rc file that Nocturne created itself when a block was its only
content. Shell backups, user-created files, extra configs, native configs,
and backup snapshots are left untouched. A user file at
`~/.local/bin/nocturne` or `~/.local/bin/<cmd>` is never deleted.

### Doctor

`./install.sh doctor` is read-only and reports:

- core package status, missing packages, font availability, and selected or
  installed optional packages
- installed AUR helpers and catalog package count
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
the `default` install profile when one is saved, otherwise it uses the core
defaults. If the pull fails, nothing is reapplied. The equivalent manual
sequence is:

```bash
cd ~/nocturne
git pull --ff-only
./install.sh --skip-packages --no-wizard
```

If you are updating from a revision with older Nocturne symlink layouts,
existing links still point to the old repository paths. Run
`./install.sh setup` after pulling, or
`./install.sh --skip-packages --no-wizard`. Setup removes only symlinks that
match known historical Nocturne targets, replaces them with links under
`~/.config/nocturne/`, and adds the matching wrappers, systemd drop-in, fish
entry, and shell source blocks. Native configs and real user files are left
alone and backed up only if they conflict with a new isolated target.

Noctalia hot reloads its TOML files, and setup regenerates the saved theme
files for all eight generated targets. Niri normally reloads config changes
live; save `config.kdl` once or restart the session if colors do not refresh.
Neovim can reload the generated theme with `:NocturneTheme`; terminal and Vim
configs normally need a new instance or reload command.

## Tests

```bash
for file in install.sh lib/*.sh cli/bin/nocturne cli/completions/nocturne.bash tests/installer_test.sh stow/bash/.config/nocturne/bash/bashrc data/integration/wrapper.sh; do
  bash -n "$file"
done
shellcheck -x install.sh lib/*.sh cli/bin/nocturne cli/completions/nocturne.bash tests/installer_test.sh stow/bash/.config/nocturne/bash/bashrc data/integration/wrapper.sh
for file in cli/completions/nocturne.fish stow/fish/.config/nocturne/fish/config.fish data/integration/fish-nocturne.fish; do
  fish -n "$file"
done
for file in cli/completions/_nocturne stow/zsh/.config/nocturne/zsh/zshrc; do
  zsh -n "$file"
done
luac -p stow/wezterm/.config/nocturne/wezterm/wezterm.lua stow/neovim/.config/nocturne/neovim/init.lua
python3 tests/theme_assets_test.py
bash tests/installer_test.sh
```

The installer suite uses a temporary HOME and a sandboxed PATH with command
stubs. It exercises fresh minimal setup, preinstalled packages, partial and
stale symlinks, backups, rollback, uninstall, restore ownership, dry-run,
non-Arch fallback, doctor reports, catalog parsing and search, scripted wizard
flow, component picker, optional component linking for all 18 trees, legacy
layout migration, integration wrappers and drop-ins, native config
preservation, source blocks and shell PATH behavior, AUR helper auto-detection
and bootstrap, install profiles, backup rotation, path blocks, theme switching,
preview, auto fallback, Noctalia IPC failures, and theme state validation. GNU Stow is used when
available; local runs can point `PATH` at a Stow installation, and CI runs
against the real Stow package.

`tests/theme_assets_test.py` validates token files and contrast, Noctalia
palette JSON, static config syntax and wiring for all components, and renders
all eight generated theme files for every profile and variant in a temporary
HOME. When local tools are present it also runs `niri validate`, `luac -p`,
headless Neovim loads, and `foot --check-config` against generated files. CI
additionally runs `starship print-config`, `fastfetch --format json`, btop
config key checks, shell syntax checks, and a generated theme pass after
`./install.sh theme set`.

## Troubleshooting

- **Pacman fails or is locked**: finish the other package transaction, fix
  the error, then rerun `./install.sh`. No configs were changed yet.
- **Keyring or mirror errors**: refresh with `sudo pacman -Syu` and rerun.
- **AUR helper bootstrap fails**: install `base-devel` and `git`, or install
  `paru` or `yay` manually, then rerun.
- **AUR package install fails**: fix the helper error and rerun; configs were
  not touched. Use `nocturne catalog <query>` to confirm the package name.
- **Permission error on a config**: inspect with `./install.sh doctor`; fix
  ownership of root-owned files, then rerun as your user.
- **GPU does not start Niri**: setup warns when `/dev/dri` is absent. Install
  the driver for your GPU (`mesa` covers Intel and AMD).
- **`XDG_CONFIG_HOME` warning**: unset it so Niri and Noctalia use
  `~/.config`, or apply the configs manually.
- **Optional component is skipped or disabled**: its package is not installed
  or selected in the same run. Pass `--packages <pkg>` with `--components
  <id>`, or install the package first and rerun. `--skip-packages` cannot add
  a missing package.
- **A terminal or editor still uses default colors**: run
  `./install.sh theme set <profile> <mode>` to generate all eight files, check
  `./install.sh theme` for their paths, and confirm the shipped include,
  import, or load line is present. Zed, Helix, Emacs, Sublime Text, VS Code,
  and VSCodium use static Nocturne Crimson dark files, so they do not follow
  light or monochrome profiles.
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
