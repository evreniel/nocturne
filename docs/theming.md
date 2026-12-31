# Theming

Nocturne ships the `nocturne-crimson` theme by default: ink backgrounds, warm
ivory text, cool grey surfaces, crimson accents, and subtle shark teal
highlights. A neutral `nocturne-monochrome` profile is included as well. Every
profile provides dark and light variants.

Nocturne Crimson is inspired by Ellen Joe from Zenless Zone Zero, a favorite
character of the repository owner, Evren (`evreniel`).

Core component configs are copied as regular files under
`~/.config/nocturne/<component>/`: `niri`, `noctalia`, `kitty`, `fish`,
`starship`, `fastfetch`, and `btop`. Noctalia, Kitty, Starship, Fastfetch,
btop, and htop reach their configs through wrapper files in `~/.local/bin`;
Niri uses its systemd drop-in and UWSM environment file, and Fish loads its
config through `~/.config/fish/conf.d/nocturne.fish`. The `zed` tree remains
in `stow/` as an optional static Crimson dark reference config and is not
copied by the installer. Generated theme files cover six outputs: Niri colors,
Kitty colors, GTK/Thunar CSS, the btop theme, and the htop config. btop and
htop follow the active profile and mode.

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
`tests/theme_assets.rs` checks the palette's UI text pairs and the ANSI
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
theme files under `~/.local/state/nocturne/theme/`: Niri colors, Kitty colors,
GTK and Thunar CSS, the btop theme (`nocturne.theme`), and the htop config
(`htoprc`). It installs the GTK and Thunar CSS from the generated pair into
`~/.config/gtk-3.0` and `~/.config/gtk-4.0`, and updates the running Noctalia
shell over IPC when it is reachable. Setup resets the theme to
`nocturne-crimson` dark on every run;
`theme set` and `theme mode` apply the selected profile and mode without
resetting it.

## How the theme is wired

| Path | Purpose |
| --- | --- |
| `data/themes/<profile>/<variant>.theme` | Color tokens for desktop, terminals, and editors |
| `stow/noctalia/.config/nocturne/noctalia/palettes/` | Noctalia version 2 custom palettes |
| `~/.local/state/nocturne/theme/state` | Saved profile, mode, and resolved variant |
| `~/.local/state/nocturne/theme/niri-colors.kdl` | Generated Niri focus ring and border colors, with a translucent active ring |
| `~/.local/state/nocturne/theme/kitty-colors.conf` | Generated Kitty colors |
| `~/.local/state/nocturne/theme/gtk.css` | Generated GTK 3 and GTK 4 base palette |
| `~/.local/state/nocturne/theme/thunar.css` | Generated Thunar window, sidebar, path bar, and status CSS |
| `~/.local/state/nocturne/theme/nocturne.theme` | Generated btop theme |
| `~/.local/state/nocturne/theme/htoprc` | Generated htop colors with preserved layout fields |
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
  after the fallback blocks so the generated colors take precedence. The active
  ring color appends `B3` alpha (about 70 percent opacity) to the theme
  `primary` color so the focus ring stays soft.
- **Kitty**: `kitty.conf` ends with
  `include ~/.local/state/nocturne/theme/kitty-colors.conf`. The generated
  colors use unquoted hex values for the terminal background, foreground,
  cursor, selection, borders, tabs, and 16 ANSI colors. The wrapper in
  `~/.local/bin/kitty`, the Niri drop-in, the UWSM environment file, and the
  `Mod+T` bind set `KITTY_CONFIG_DIRECTORY=~/.config/nocturne/kitty`.
- **btop**: `btop.conf` selects `color_theme = "nocturne"` and keeps
  `theme_background = false` so the terminal background stays translucent.
  The wrapper passes `--themes-dir ~/.local/state/nocturne/theme`, where the
  generated `nocturne.theme` lives.
- **htop**: the wrapper sets `HTOPRC=~/.local/state/nocturne/theme/htoprc`.
  The renderer rewrites the color keys for the active profile and mode while
  preserving non-color layout fields from the existing generated `htoprc`.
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

The shipped Nocturne wallpapers are `data/wallpapers/Ellen.png` (static
fallback and SDDM poster) and `data/wallpapers/Ellen.mp4` (animated default).
Setup copies both to `~/Pictures/Wallpapers/` with mode 644 on every run,
replacing any existing files. The Noctalia config enables the
`noctalia/mpvpaper` plugin with `video_directory = "~/Pictures/Wallpapers"`;
setup writes `~/.local/state/noctalia/mpvpaper/assignments.json` with a
wildcard `*` assignment to `~/Pictures/Wallpapers/Ellen.mp4` so mpvpaper plays
the animation on every output. Noctalia declares the PNG under
`[wallpaper.default]` as the static fallback. The `auto_pause` plugin setting
is `off`; the compiled Rust focus daemon
`~/.local/bin/nocturne-wallpaper-focus` pauses mpvpaper through Noctalia IPC
when any Niri window is focused and resumes it only when the active workspace
is empty.

Setup clears from `~/.local/state/noctalia/settings.toml` every key that the
shipped Noctalia config also declares, plus saved `path` values for
`[wallpaper.default]`, `[wallpaper.last]`,
`[wallpaper.monitors.<connector>]`, and `[[wallpaper.favorite]]`. State
outside those declarations is preserved. Setup applies the static
fallback to a running Noctalia shell with `noctalia msg wallpaper-set`, then
reloads the shell with `noctalia msg config-reload` when the state file
changed. A running Noctalia shell must be restarted after setup to load the
new mpvpaper assignment.

The installed wallpapers are plain file copies independent of the repository.
To keep a different wallpaper across reinstallations, use separate filenames
or pick it in Noctalia Settings after setup; the next setup run resets the
default wallpapers and mpvpaper assignment again. The same PNG image is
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
config directories untouched. The `zed` tree remains in `stow/` as reference
only and is not copied by setup.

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
- **btop** (`~/.config/nocturne/btop/btop.conf`) is a required component
  copied from `stow/btop/.config/nocturne/btop/`. It selects
  `color_theme = "nocturne"`, keeps `theme_background = false` for terminal
  transparency, and loads the generated
  `~/.local/state/nocturne/theme/nocturne.theme` through the wrapper's
  `--themes-dir`. The generated btop and htop themes use the warm Nocturne
  palette (crimson, amber, green, magenta, ivory) without blue, teal, or cyan
  accents.
- **htop** (`~/.local/state/nocturne/theme/htoprc`) is generated for the active
  theme. The `~/.local/bin/htop` wrapper exports `HTOPRC` to that file, and
  layout fields are preserved when colors are regenerated.
- **fastfetch** (`~/.config/nocturne/fastfetch/config.jsonc`) is a required
  component copied from `stow/fastfetch/.config/nocturne/fastfetch/`. It uses
  the Crimson dark palette, a colored ANSI ASCII Ellen Joe portrait
  (`ellen-joe.ans`), and a bordered info card with system, hardware, network,
  session, and status modules. The `~/.local/bin/fastfetch` wrapper passes the
  isolated config path, and the Fish greeting runs it with
  `--key-padding-left 5` automatically.

## Editor themes

Zed is the required editor package and ships a static Nocturne Crimson dark
theme in the optional reference tree under `stow/zed/`. It does not switch
when the active profile or mode changes, and setup does not copy it.

- **Zed** (`stow/zed/.config/nocturne/zed/`, via the optional `zeditor`
  wrapper if used manually): `themes/nocturne-crimson.json` is a Zed theme
  schema v0.2.0 file with `author`, `name`, and `themes`. `settings.json` uses
  `"theme": { "mode": "system", "light": "Nocturne Crimson", "dark": "Nocturne
  Crimson" }`; `keymap.json` adds theme picker, project panel, dock, duplicate
  line, move line, and format bindings. `auto_install_extensions` enables
  astro, dockerfile, html, kdl, lua, nix, svelte, toml, and vue extensions.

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
  Setup also overwrites `~/Pictures/Wallpapers/Ellen.png` and
  `~/Pictures/Wallpapers/Ellen.mp4`, rewrites the Noctalia mpvpaper default
  assignment, and resets the static fallback. Managed config copies, wrappers,
  the Fish loader, and Niri/UWSM integration files are reinstalled; setup also
  sets the
  login shell to Fish and removes legacy shell blocks without touching
  unrelated native config content. Use `./install.sh theme set` afterward to switch away
  from the default theme, and pick a different wallpaper in Noctalia Settings
  if desired.

Run theme changes inside the graphical session so Noctalia is reachable. If
`noctalia msg` fails, the command still writes all generated theme files and
prints a warning. Niri normally reloads config changes live. If the colors do
not refresh, save `config.kdl` once or restart the session. Kitty, btop, and
htop normally need a new instance or reload command; btop can be restarted
after a theme change.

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

[wallpaper]
transition = ["pixel"]
transition_on_startup = true

[wallpaper.default]
path = "~/Pictures/Wallpapers/Ellen.png"

[bar.default]
position = "top"
thickness = 28
background_opacity = 0.38
border = "outline_variant"
border_width = 0
radius = 0
radius_top_left = 0
radius_top_right = 0
radius_bottom_left = 0
radius_bottom_right = 0
concave_edge_corners = false
margin_ends = 0
margin_edge = 0
padding = 16
widget_spacing = 8
font_family = "Inter"
font_scale = 0.95
start = ["control-center", "active_window", "workspaces"]
center = []
end = ["tray", "notifications", "clipboard", "network", "bluetooth", "volume", "battery", "clock"]

[widget.control-center]
custom_image = "~/.config/nocturne/noctalia/assets/shark.svg"
custom_image_colorize = true

[widget.workspaces]
style = "minimal"
labels_only_when_occupied = true

[widget.clock]
format = "{:%a %d %b %H:%M}"
tooltip_format = "{:%A, %B %d, %Y}"

[widget.volume]
peek = true

[widget.battery]
peek = true

[widget.notifications]
hide_when_no_unread = true

[dock]
enabled = true
background_opacity = 0.5
radius = 20
reserve_space = false
auto_hide = false
smart_auto_hide = true
pinned = ["brave-origin", "kitty", "thunar", "obsidian", "dev.zed.Zed", "com.obsproject.Studio", "steam", "spotify"]
```

- `mode`: `dark`, `light`, or `auto` following the location schedule.
- `source`: `custom`, `builtin`, `wallpaper`, or `community`.
- `custom_palette`: palette name under `palettes/`, for example
  `NocturneCrimson` or `NocturneMonochrome`.
- `terminal_colors`: `palette` matches the scheme, `standard` keeps
  recognizable terminal hues.
- `sync_color_scheme`: mirrors the mode to the desktop portal so browsers,
  Electron, Qt, and GTK apps follow along.
- Dock defaults: enabled with `background_opacity = 0.5`, `radius = 20`,
  `reserve_space = false`, and Smart auto-hide (`auto_hide = false`,
  `smart_auto_hide = true`). `pinned` uses desktop entry IDs in display order:
  Brave Origin, Kitty, Thunar, Obsidian, Zed, OBS Studio, Steam, and Spotify.
- Top bar defaults: a full-width borderless glass top bar at 28 px with
  `background_opacity = 0.38`, square corners on all four sides,
  `border_width = 0`, `padding = 16`, `widget_spacing = 8`, and Inter at
  `font_scale = 0.95`. The left lane holds the control center button with a
  colorized shark logo from `assets/shark.svg`, the active window title, and
  workspaces; the center lane is empty; the right lane holds the tray,
  notifications, clipboard, network, Bluetooth, volume, battery, and clock.
  The launcher is removed from the bar; Super+Space opens it. Wallpaper, media,
  brightness, and session are removed from the bar. Active-window titles use
  16 px icons with hover scrolling, workspaces use the minimal style labeled
  only for occupied or active tags, network and Bluetooth hide labels, volume
  and battery peek on hover, notifications hide when there are no unread items,
  and the clock reads `Wed 31 Dec 14:05` with a full date tooltip.
- Lock screen defaults: Noctalia's built-in lock screen replaces swaylock on
  `Super+Shift+L` (`noctalia msg session lock`). It locks before suspend, uses
  the `pixel` transition with `blurred_desktop = true`, a 1000 ms transition,
  0.5 blur intensity, 0.3 surface tint, no grace period, a required password,
  and fingerprint unlock. The enabled `[lockscreen_widgets]` ship a login box
  on `eDP-1` with `surface_container` background at 0.75 opacity, 16 px box
  radius, 8 px input radius, session, media, weather, login button, Caps Lock,
  keyboard layout, password reveal, and unlock hint controls, plus a digital
  clock and welcome widget centered above it.

The shipped `config.toml`, `assets/shark.svg`, and palettes are copied as
regular files under `~/.config/nocturne/noctalia/`, and the `noctalia` wrapper
points Noctalia at that isolated tree. Noctalia loads
`~/.local/state/noctalia/settings.toml` after the shipped config, so GUI
changes become overrides there. Setup clears every state key that the shipped
config also declares, keeps state outside those declarations, and
reloads a running shell with `config-reload` when the state file changes, so
shipped bar, dock, and theme defaults apply without deleting `settings.toml`
by hand. Edit the repository source file when changing a shipped default, then
rerun setup to refresh the installed copy.

For a wallpaper-derived palette, set `source = "wallpaper"` and pick a scheme
with `wallpaper_scheme` (`m3-monochrome` collapses the palette to one hue).
Pick a machine-local image in Noctalia Settings or replace the files at
`~/Pictures/Wallpapers/Ellen.png` and `Ellen.mp4`; setup overwrites those
files and the active wallpaper selection on the next run. Only the shipped
default assets are committed in the repository.

## Blur

The Niri config enables blur for windows and Noctalia surfaces. Tune it with
the `blur` block in `stow/niri/.config/nocturne/niri/config.kdl`: `passes`,
`offset`, `noise`, and `saturation`. Installed sessions read the config
through the `niri.service` drop-in at
`~/.config/systemd/user/niri.service.d/nocturne.conf` and, under UWSM,
through `~/.config/uwsm/env-niri.d/nocturne`.

## Rounded corners, border, and shadow

`window-rule { geometry-corner-radius 20 }` rounds every window. The active
window focus ring is a 2px translucent crimson outline (`#EA5367B3` fallback,
generated from the theme primary color). Window shadows are enabled with
`softness 45`, `spread 0`, `offset x=0 y=10`, and `color "#000000B3"` for a
soft floating look. Tune these values in
`stow/niri/.config/nocturne/niri/config.kdl`, apply with setup, then reload
the session config interactively with:

```bash
niri msg action load-config-file
```

## App theming

Noctalia templates can write your palette into app configs. See the official
[App Theming](https://docs.noctalia.dev/noctalia/theming/app-theming/) guide
and the [Template Reference](https://docs.noctalia.dev/noctalia/theming/templates/).

## Validation

```bash
cargo test --locked --offline --test theme_assets
niri validate -c stow/niri/.config/nocturne/niri/config.kdl
noctalia config validate ./stow/noctalia/.config/nocturne/noctalia/config.toml
```

The theme asset test checks token completeness, six digit hex values, JSON and
TOML syntax, palette and token parity, contrast ratios, static component
config wiring, all six generated theme files per profile and variant, the
SDDM theme metadata and palette wiring, the UWSM Niri environment link, and
public repository formatting rules. It runs tool-based checks when `niri`,
`kitty`, `fish`, and other config tools are installed.
