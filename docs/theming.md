# Theming

Nocturne ships the `nocturne-crimson` theme by default: ink backgrounds, warm
ivory text, cool grey surfaces, crimson accents, and subtle shark teal
highlights. A neutral `nocturne-monochrome` profile is included as well. Every
profile provides dark and light variants.

Nocturne Crimson is inspired by Ellen Joe from Zenless Zone Zero, a favorite
character of the repository owner, Evren (`evreniel`).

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

Theme switching never edits the repository files. It writes generated files
under `~/.local/state/nocturne/theme/` and updates the running Noctalia shell
over IPC when it is reachable.

## How the theme is wired

| Path | Purpose |
| --- | --- |
| `themes/<profile>/<variant>.theme` | Color tokens for Niri and Alacritty |
| `noctalia/.config/noctalia/palettes/` | Noctalia version 2 custom palettes |
| `~/.local/state/nocturne/theme/state` | Saved profile, mode, and resolved variant |
| `~/.local/state/nocturne/theme/niri-colors.kdl` | Generated Niri focus ring and border colors |
| `~/.local/state/nocturne/theme/alacritty.toml` | Generated Alacritty colors |

- **Noctalia**: `config.toml` sets `[theme] source = "custom"` and
  `custom_palette = "NocturneCrimson"`. Both `NocturneCrimson.json` and
  `NocturneMonochrome.json` contain dark and light variants with full terminal
  colors.
- **Niri**: `config.kdl` keeps fallback colors matching Nocturne Crimson dark
  and ends with an optional include of the generated colors:

  ```kdl
  include optional=true "~/.local/state/nocturne/theme/niri-colors.kdl"
  ```

  The include is optional so a fresh checkout still validates, and it comes
  after the fallback blocks so the generated colors take precedence.
- **Alacritty**: `alacritty.toml` imports
  `~/.local/state/nocturne/theme/alacritty.toml` through `[general] import`.
  Alacritty skips the import when the generated file does not exist yet.
- **Tokens**: the token files are the source of truth. Tests verify that the
  Noctalia palette JSON matches them exactly.

Generated files are rendered into a temporary directory, validated with
`niri validate` when Niri is installed, and then moved into place. A failed
validation keeps the previous state and colors untouched.

## Auto mode

- When Noctalia is running, the theme command sets Noctalia to `auto`, asks
  Noctalia which mode is resolved right now, and writes that dark or light
  variant for Niri and Alacritty.
- When Noctalia is not running, the command warns and uses a local fallback:
  `light` from 07:00 to 18:59, otherwise `dark`.
- Noctalia follows its own schedule after that. The generated Niri and
  Alacritty files keep the last resolved variant, so rerun
  `./install.sh theme mode auto` after the schedule flips to refresh them.
- `./install.sh` and `./install.sh --skip-packages` regenerate the saved theme
  files and sync a running Noctalia without replacing a saved profile or mode.
  An invalid state file is reported and replaced with the default
  `nocturne-crimson` dark state.

Run theme changes inside the graphical session so Noctalia is reachable. If
`noctalia msg` fails, the command still writes the Niri and Alacritty files and
prints a warning. Niri normally reloads config changes live. If the colors do
not refresh, save `config.kdl` once or restart the session.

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
```

- `mode`: `dark`, `light`, or `auto` following the location schedule.
- `source`: `custom`, `builtin`, `wallpaper`, or `community`.
- `custom_palette`: palette name under `palettes/`, for example
  `NocturneCrimson` or `NocturneMonochrome`.
- `terminal_colors`: `palette` matches the scheme, `standard` keeps
  recognizable terminal hues.
- `sync_color_scheme`: mirrors the mode to the desktop portal so browsers,
  Electron, Qt, and GTK apps follow along.

The shipped `config.toml` is a Stow symlink into the repository. Use the theme
command or Noctalia Settings for machine-local changes; Noctalia stores runtime
overrides in `~/.local/state/noctalia/settings.toml`. Edit the repository file
only when changing the shipped default.

For a wallpaper-derived palette, set `source = "wallpaper"` and pick a scheme
with `wallpaper_scheme` (`m3-monochrome` collapses the palette to one hue). Set
the image in Noctalia Settings. The path stays on your machine and is never
committed here.

## Blur

The Niri config enables blur for windows and Noctalia surfaces. Tune it with
the `blur` block in `niri/.config/niri/config.kdl`: `passes`, `offset`,
`noise`, and `saturation`.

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
niri validate -c niri/.config/niri/config.kdl
noctalia config validate ./noctalia/.config/noctalia/config.toml
```

The theme asset test checks token completeness, six digit hex values, JSON and
TOML syntax, palette and token parity, contrast ratios, and public repository
formatting rules.
