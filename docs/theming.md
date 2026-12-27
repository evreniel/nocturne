# Theming

Nocturne ships the `nocturne-crimson` theme by default: ink backgrounds, warm
ivory text, cool grey surfaces, crimson accents, and subtle shark teal
highlights. A neutral `nocturne-monochrome` profile is included as well. Every
profile provides dark and light variants.

Nocturne Crimson is inspired by Ellen Joe from Zenless Zone Zero, a favorite
character of the repository owner, Evren (`evreniel`).

Core component configs are copied as regular files under
`~/.config/nocturne/<component>/`: `niri`, `noctalia`, `kitty`, `fish`,
`starship`, and `fastfetch`. Noctalia, Kitty, Starship, and Fastfetch reach
those directories through wrapper files in `~/.local/bin`; Niri uses its
systemd drop-in and UWSM environment file, and Fish loads its config through
`~/.config/fish/conf.d/nocturne.fish`. Optional starter trees for CLI tools
(`btop`) and editors (`zed`, `code`, `vscodium`, `neovim`, `helix`, `vim`,
`emacs`, `sublime-text`) remain in `stow/` for reference, but the installer
does not copy them. Generated theme files cover six outputs: Niri, Kitty,
Neovim, Vim, and GTK/Thunar CSS. Zed,
Helix, Emacs, Sublime Text, VS Code, and VSCodium use static Nocturne Crimson
dark theme files or color customizations.

## Profiles

| Profile | Description |
| --- | --- |
| `nocturne-crimson` | Ink, ivory, cool grey, crimson, and shark teal (default) |
| `nocturne-monochrome` | Neutral greys with no chromatic accent |

Modes:

- `dark`: dark surfaces and light text.
- `light`: ivory surfaces and dark text.
- `auto`: follow Noctalia's day and night schedule, with a local time fallback
  when Noctalia is not running.

### Nocturne Crimson colors

| Role | Dark | Light |
| --- | --- | --- |
| Background (`surface`) | `#0B0E13` | `#F4EFE8` |
| Elevated surface (`surface_container`) | `#141922` | `#EAE2D8` |
| Text (`on_surface`) | `#E8E4DD` | `#14171C` |
| Muted text (`on_surface_variant`) | `#9AA3B2` | `#5C6470` |
| Primary accent (`primary`) | `#EA5367` | `#B01E2F` |
| Secondary (`secondary`) | `#8FA3B8` | `#586A7C` |
| Tertiary, shark teal (`tertiary`) | `#3FA7B2` | `#1F6F78` |
| Error (`error`) | `#FF6B6B` | `#B3261E` |
| Hover (`hover`) | `#1C222C` | `#E7D8D4` |
| Border (`outline_variant`) | `#3B4454` | `#C9BEB2` |

Terminal colors use the same surfaces, accent, and full 16-color ANSI sets.
`tests/theme_assets_test.py` checks the palette's UI text pairs and the ANSI
colors against the terminal background for a 4.5 contrast ratio. The
monochrome profile uses neutral greys with the same checks.

## Theme command

Run the theme command from the repository checkout:

```bash
./install.sh theme list
./install.sh theme preview nocturne-crimson dark
./install.sh theme preview nocturne-monochrome light
./install.sh theme set nocturne-crimson light
./install.sh theme set nocturne-crimson auto
./install.sh theme set nocturne-monochrome dark
./install.sh theme mode dark
./install.sh theme
```

- `theme` or `theme show`: show the saved profile, mode, generated files, and
  Noctalia runtime state.
- `theme list`: list profiles and modes.
- `theme preview [profile] [mode]`: print 24-bit terminal swatches and hex
  values before applying. With `NO_COLOR=1` it prints hex values only.
- `theme set <profile> [mode]`: apply a profile. When the mode is omitted, the
  current saved mode is kept, or `dark` is used for a fresh state.
- `theme mode <dark|light|auto>`: change the mode of the current profile.
- `theme help`: print usage.

Theme switching never edits the repository files. It writes six generated
theme files under `~/.local/state/nocturne/theme/`, installs the GTK and
Thunar CSS from the generated pair into `~/.config/gtk-3.0` and
`~/.config/gtk-4.0`, and updates the running Noctalia shell over IPC when it
is reachable. Setup resets the theme to `nocturne-crimson` dark on every run;
`theme set` and `theme mode` apply the selected profile and mode without
resetting it.

## How the theme is wired

| Path | Purpose |
| --- | --- |
| `data/themes/<profile>/<variant>.theme` | Color tokens for desktop, terminals, and editors |
| `stow/noctalia/.config/nocturne/noctalia/palettes/` | Noctalia version 2 custom palettes |
| `~/.local/state/nocturne/theme/state` | Saved profile, mode, and resolved variant |
| `~/.local/state/nocturne/theme/niri-colors.kdl` | Generated Niri focus ring and border colors |
| `~/.local/state/nocturne/theme/kitty-colors.conf` | Generated Kitty colors |
| `~/.local/state/nocturne/theme/nvim.lua` | Generated Neovim highlights |
| `~/.local/state/nocturne/theme/vim.vim` | Generated Vim highlights |
| `~/.local/state/nocturne/theme/gtk.css` | Generated GTK 3 and GTK 4 base palette |
| `~/.local/state/nocturne/theme/thunar.css` | Generated Thunar window, sidebar, path bar, and status CSS |
| `~/.config/gtk-3.0/gtk.css`, `~/.config/gtk-3.0/thunar.css` | Installed GTK 3 and Thunar CSS |
| `~/.config/gtk-4.0/gtk.css`, `~/.config/gtk-4.0/thunar.css` | Installed GTK 4 and Thunar CSS |
| `/usr/share/sddm/themes/nocturne/` | Static Nocturne Crimson SDDM login theme and `Ellen.png` |
| `/etc/sddm.conf.d/99-nocturne.conf` | Managed SDDM theme selection (`Current=nocturne`) |

- **Noctalia**: `config.toml` sets `[theme] source = "custom"` and
  `custom_palette = "NocturneCrimson"`. Both `NocturneCrimson.json` and
  `NocturneMonochrome.json` contain dark and light variants with full terminal
  colors.
- **Niri**: the user service drop-in and the UWSM environment file
  `~/.config/uwsm/env-niri.d/nocturne` read
  `~/.config/nocturne/niri/config.kdl` and set `NIRI_CONFIG`,
  `NOCTALIA_CONFIG_HOME`, `KITTY_CONFIG_DIRECTORY`, and `TERMINAL`. The
  drop-in uses systemd `%h` paths for `niri.service`; the UWSM file exports the
  same variables for UWSM Niri session units. The config keeps fallback colors
  matching Nocturne Crimson dark and ends with an optional include of the
  generated colors:

  ```kdl
  include optional=true "~/.local/state/nocturne/theme/niri-colors.kdl"
  ```

  The include is optional so a fresh checkout still validates, and it comes
  after the fallback blocks so the generated colors take precedence.
- **Kitty**: `kitty.conf` ends with
  `include ~/.local/state/nocturne/theme/kitty-colors.conf`. The generated
  colors use unquoted hex values for the terminal background, foreground,
  cursor, selection, borders, tabs, and 16 ANSI colors. The wrapper in
  `~/.local/bin/kitty`, the Niri drop-in, the UWSM environment file, and the
  `Mod+T` bind set `KITTY_CONFIG_DIRECTORY=~/.config/nocturne/kitty`.
- **Neovim**: `init.lua` reads
  `~/.local/state/nocturne/theme/nvim.lua` with `dofile` when present and
  defines `:NocturneTheme` to reload it. The generated file sets
  `vim.g.colors_name = "nocturne"`, `background`, and highlight groups.
- **Vim**: `vimrc` sources `~/.local/state/nocturne/theme/vim.vim` when present
  and falls back to `desert` dark when the file is missing.
- **Tokens**: the token files are the source of truth. Tests verify that the
  Noctalia palette JSON and the generated files match them exactly.

Generated files are rendered into a temporary directory, validated with
`niri validate` when Niri is installed, written with mode 644, and then moved
into place atomically. A failed validation keeps the previous state and colors
untouched. After the state files are written, the generated `gtk.css` and
`thunar.css` are copied atomically to both GTK config directories. Existing
non-Nocturne CSS files are backed up once under
`~/.local/state/nocturne/gtk-backups/`; `uninstall` removes the generated CSS
and restores the backed-up files. If GTK installation fails, previous CSS
files are restored and `theme set` fails without applying the new palette to
Noctalia.

## GTK and Thunar

The `gtk.css` files define the Nocturne palette with `@define-color` entries
for accent, window, header bar, popover, view, card, and sidebar colors, then
import `thunar.css`. The `thunar.css` files style the Thunar background,
sidebar, standard view frame, rubberband selection, tabs, location and path
buttons, entries, buttons, and status bar with the active profile and mode.
Both GTK 3 and GTK 4 receive the same generated pair. Thunar is a mandatory
package, so the theme is always installed by setup and refreshed by every theme
change. Existing CSS files are backed up before replacement rather than
overwritten without recovery.

## Default wallpaper

The shipped Nocturne wallpaper is `data/wallpapers/Ellen.png`. Setup copies it
to `~/Pictures/Wallpapers/Ellen.png` with mode 644 on every run, replacing any
existing file, and Noctalia declares that path under `[wallpaper.default]` in
its shipped `config.toml`. Setup clears saved `path` values for
`[wallpaper.default]`, `[wallpaper.last]`, and per-monitor wallpaper tables
from `~/.local/state/noctalia/settings.toml`, then applies the wallpaper to a
running Noctalia shell with `noctalia msg wallpaper-set`. Other Noctalia
settings in `settings.toml` are left untouched.

The installed wallpaper is a plain file copy independent of the repository. To keep a
different wallpaper across reinstallations, use a separate filename or pick
it in Noctalia Settings after setup; the next setup run resets the active
wallpaper to `~/Pictures/Wallpapers/Ellen.png` again. The same image is
copied into `/usr/share/sddm/themes/nocturne/Ellen.png` for the login theme.

## SDDM login theme

`data/sddm/nocturne/` contains an original static Qt 6 SDDM theme with
`metadata.desktop`, `Main.qml`, and `theme.conf`. Metadata uses
`Author=Evren`, `Name=Nocturne`, `License=MIT`, `MainScript=Main.qml`, and
`Theme-API=2.0`. `Main.qml` uses Nocturne Crimson dark colors throughout,
with the clock and date above the login form on the left, leading user and
key icons in the pill fields, a pill Login button, four circular power
controls, and session and keyboard labels near the bottom. On the right, the
framed `Ellen.png` portrait sits over a nested perspective square grid drawn
with QML Canvas. There are no animations and no copied assets or credits from
external SDDM themes.

Setup installs the theme to `/usr/share/sddm/themes/nocturne` alongside
`Ellen.png`, writes `/etc/sddm.conf.d/99-nocturne.conf` with
`# Managed by Nocturne.` and `[Theme] Current=nocturne`, and runs
`sudo systemctl enable sddm.service`. Existing theme or config files are
backed up under `~/.local/state/nocturne/sddm-backups/` before replacement.
The install stages copies of the previous files and rolls them back if any
install or `systemctl enable` step fails. `uninstall` removes the managed
theme and config and restores the backup when one exists. SDDM does not follow
`theme set`; the login theme stays on Nocturne Crimson dark.

## Terminals, shells, and CLI tools

Core component configs are regular file copies installed under
`~/.config/nocturne/<component>/`, independent of the repository checkout.
The installer backs up conflicting files before copying and leaves native
config directories untouched. Optional starter configs for CLI tools and
editors remain in `stow/` for reference and are not copied by setup.

- **Kitty** (`~/.config/nocturne/kitty/kitty.conf`) is the default terminal,
  launched by `Mod+T` with `KITTY_CONFIG_DIRECTORY` pointing at
  `~/.config/nocturne/kitty`. It uses JetBrainsMono Nerd Font, 8 px padding,
  0.82 background opacity, 20 blur, hidden window decorations, and a
  separator tab bar. Its wrapper in `~/.local/bin` applies the same isolated
  config directory, and the config includes the generated
  `~/.local/state/nocturne/theme/kitty-colors.conf`.
- **Fish** (`~/.config/nocturne/fish/config.fish`) is the default login and
  interactive shell. Setup runs `chsh` to make the installed `fish` binary the
  login shell and records the previous shell for `uninstall`. Fish loads the
  isolated config through `~/.config/fish/conf.d/nocturne.fish`, adds
  `~/.local/bin` with `fish_add_path --global`, defines `fish_greeting` to run
  `fastfetch --key-padding-left 5` on every interactive startup, and
  initializes Starship, direnv, zoxide, and fzf when they are installed. It
  also sets the `ls` eza
  alias and Git abbreviations, and sources
  `~/.config/fish/config.local.fish` when present. Setup does not write shell
  PATH or source blocks to Bash or Zsh rc files; legacy v0.1.0 blocks are
  removed during migration.
- **Starship** (`~/.config/nocturne/starship/starship.toml`) defines the
  `nocturne` palette with named ANSI colors (`bright-red`, `blue`, `cyan`,
  `red`, `white`, `bright-black`, `black`) so the prompt follows the active
  terminal theme. Its wrapper exports `STARSHIP_CONFIG`, or validate it with
  `STARSHIP_CONFIG="$PWD/stow/starship/.config/nocturne/starship/starship.toml" starship print-config`.
- **btop** (`stow/btop/.config/nocturne/btop/btop.conf`) is an optional
  starter config that selects `color_theme = "nocturne"` and loads
  `~/.config/nocturne/btop/themes/nocturne.theme` through the wrapper's
  `--themes-dir`.
- **fastfetch** (`~/.config/nocturne/fastfetch/config.jsonc`) is a required
  component copied from `stow/fastfetch/.config/nocturne/fastfetch/`. It uses
  the Crimson dark palette, a colored ANSI ASCII Ellen Joe portrait
  (`ellen-joe.ans`), and a bordered info card with system, hardware, network,
  session, and status modules. The `~/.local/bin/fastfetch` wrapper passes the
  isolated config path, and the Fish greeting runs it with
  `--key-padding-left 5` automatically.

## Editor themes

Zed, Helix, Emacs, Sublime Text, VS Code, and VSCodium ship static Nocturne
Crimson **dark** themes or color customizations. They do not switch when the
active profile or mode changes. Neovim and Vim follow the generated theme for
the active profile, mode, and resolved variant. The editor configs are
optional starter trees; setup does not copy them, and the wrapper names below
appear in `data/integration/links.tsv` for manual use.

- **Zed** (`~/.config/nocturne/zed/`, via the `zeditor` wrapper):
  `themes/nocturne-crimson.json` is a Zed theme schema v0.2.0 file with
  `author`, `name`, and `themes`. `settings.json` uses
  `"theme": { "mode": "system", "light": "Nocturne Crimson", "dark": "Nocturne
  Crimson" }`; `keymap.json` adds theme picker, project panel, dock, duplicate
  line, move line, and format bindings. `auto_install_extensions` enables
  astro, dockerfile, html, kdl, lua, nix, svelte, toml, and vue extensions.
- **VS Code and VSCodium** (`~/.config/nocturne/code/User/` and
  `~/.config/nocturne/vscodium/User/`, via the `code` and `codium` wrappers
  passing `--user-data-dir`): `settings.json` selects built-in
  `Default Dark Modern` and applies `workbench.colorCustomizations` plus
  `editor.tokenColorCustomizations` for the Nocturne Crimson dark palette.
  `keybindings.json` adds theme picker, sidebar, terminal, duplicate/move
  line, format, and organize imports shortcuts. VS Code and VSCodium have no
  user-level extension recommendation setting; save recommendations in a
  workspace `.vscode/extensions.json` instead. Useful extensions for this
  setup include `rust-lang.rust-analyzer`, `ms-python.python`, `golang.go`,
  `dbaeumer.vscode-eslint`, `esbenp.prettier-vscode`,
  `tamasfe.even-better-toml`, and `redhat.vscode-yaml`.
- **Neovim** (`~/.config/nocturne/neovim/init.lua`, via the `nvim` wrapper
  passing `-u`): starter options, leader mappings,
  split navigation, LSP formatting binding, diagnostics, undo directory, and
  generated theme loading. The comments list suggested plugins: tokyonight,
  telescope, nvim-tree, lspconfig, mason, treesitter, gitsigns, which-key,
  and lualine. Install them with your plugin manager.
- **Vim** (`~/.config/nocturne/vim/vimrc`, via the `vim` wrapper passing
  `-u`): configures relative numbers, whitespace, undo, mappings, and the
  generated theme fallback, and lists suggested plugins in comments:
  fugitive, surround, commentary, nerdtree, fzf.vim, gitgutter, and airline.
- **Helix** (`~/.config/nocturne/helix/`, via the `hx` wrapper setting
  `XDG_CONFIG_HOME`): `config.toml` selects `theme = "nocturne"`,
  relative line numbers, multiple buffers, cursor shapes, and basic editor
  toggles. `themes/nocturne.toml` contains the static Crimson dark palette and
  style rules.
- **Emacs** (`~/.config/nocturne/emacs/`, via the `emacs` wrapper passing
  `--init-directory`): `init.el` configures completion, line numbers,
  scrolling, backup behavior, and `themes/` on `custom-theme-load-path`, then
  loads `nocturne-crimson` from
  `themes/nocturne-crimson-theme.el`. Suggested packages are listed in
  comments: vertico, orderless, consult, marginalia, corfu, cape, magit,
  projectile, which-key, helpful, and org-roam.
- **Sublime Text 4** (`~/.config/nocturne/sublime-text/Packages/User/`, via
  the `subl` wrapper setting `XDG_CONFIG_HOME`):
  `Preferences.sublime-settings` selects `Nocturne.sublime-color-scheme` with
  `Default Dark.sublime-theme`. The color scheme is a JSON
  `.sublime-color-scheme` file with globals and syntax rules.

## Auto mode

- When Noctalia is running, the theme command sets Noctalia to `auto`, asks
  Noctalia which mode is resolved right now, and writes that dark or light
  variant for all generated theme files.
- When Noctalia is not running, the command warns and uses a local fallback:
  `light` from 07:00 to 18:59, otherwise `dark`.
- Noctalia follows its own schedule after that. The generated theme files keep
  the last resolved variant, so rerun `./install.sh theme mode auto` after the
  schedule flips to refresh them.
- `./install.sh` and `./install.sh --skip-packages` reset the theme state to
  default `nocturne-crimson` dark on every run, overwriting any saved profile
  or mode, then regenerate all six theme files, reinstall GTK and Thunar CSS,
  refresh the SDDM theme, and sync a running Noctalia.
  Setup also overwrites `~/Pictures/Wallpapers/Ellen.png` and resets the
  Noctalia wallpaper to that file. Managed config copies, wrappers, the Fish
  loader, and Niri/UWSM integration files are reinstalled; setup also sets the
  login shell to Fish and removes legacy shell blocks without touching
  unrelated native config content. Use `./install.sh theme set` afterward to switch away
  from the default theme, and pick a different wallpaper in Noctalia Settings
  if desired.

Run theme changes inside the graphical session so Noctalia is reachable. If
`noctalia msg` fails, the command still writes all generated theme files and
prints a warning. Niri normally reloads config changes live. If the colors do
not refresh, save `config.kdl` once or restart the session. Terminal and Vim
configs normally need a new instance or reload command; Neovim can reload with
`:NocturneTheme`.

## Noctalia customization

The shipped Noctalia block is:

```toml
[theme]
mode = "dark"
shell_mode = "follow"
source = "custom"
custom_palette = "NocturneCrimson"
terminal_colors = "palette"
sync_color_scheme = true

[wallpaper.default]
path = "~/Pictures/Wallpapers/Ellen.png"
```

- `mode`: `dark`, `light`, or `auto` following the location schedule.
- `source`: `custom`, `builtin`, `wallpaper`, or `community`.
- `custom_palette`: palette name under `palettes/`, for example
  `NocturneCrimson` or `NocturneMonochrome`.
- `terminal_colors`: `palette` matches the scheme, `standard` keeps
  recognizable terminal hues.
- `sync_color_scheme`: mirrors the mode to the desktop portal so browsers,
  Electron, Qt, and GTK apps follow along.

The shipped `config.toml` is copied as a regular file to
`~/.config/nocturne/noctalia/config.toml`, and the `noctalia` wrapper points
Noctalia at that isolated tree. Use the theme command or Noctalia Settings for
machine-local changes; Noctalia stores runtime overrides in
`~/.local/state/noctalia/settings.toml`. Edit the repository source file when
changing the shipped default, then rerun setup to refresh the installed copy.

For a wallpaper-derived palette, set `source = "wallpaper"` and pick a scheme
with `wallpaper_scheme` (`m3-monochrome` collapses the palette to one hue).
Pick a machine-local image in Noctalia Settings or replace the file at
`~/Pictures/Wallpapers/Ellen.png`; setup overwrites that file and the active
wallpaper selection on the next run. Only the shipped default asset is
committed in the repository.

## Blur

The Niri config enables blur for windows and Noctalia surfaces. Tune it with
the `blur` block in `stow/niri/.config/nocturne/niri/config.kdl`: `passes`,
`offset`, `noise`, and `saturation`. Installed sessions read the config
through the `niri.service` drop-in at
`~/.config/systemd/user/niri.service.d/nocturne.conf` and, under UWSM,
through `~/.config/uwsm/env-niri.d/nocturne`.

## Rounded corners

`window-rule { geometry-corner-radius 20 }` rounds every window. Raise or lower
the value to taste, then restart the session.

## App theming

Noctalia templates can write your palette into app configs. See the official
[App Theming](https://docs.noctalia.dev/noctalia/theming/app-theming/) guide
and the [Template Reference](https://docs.noctalia.dev/noctalia/theming/templates/).

## Validation

```bash
python3 tests/theme_assets_test.py
niri validate -c stow/niri/.config/nocturne/niri/config.kdl
noctalia config validate ./stow/noctalia/.config/nocturne/noctalia/config.toml
```

The theme asset test checks token completeness, six digit hex values, JSON and
TOML syntax, palette and token parity, contrast ratios, static component
config wiring, all six generated theme files per profile and variant, the
SDDM theme metadata and palette wiring, the UWSM Niri environment link, and
public repository formatting rules. It runs tool-based checks when `niri`,
`kitty`, `luac`, `nvim`, `fish`, and other config tools are installed.
