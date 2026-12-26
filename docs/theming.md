# Theming

Nocturne ships the `nocturne-crimson` theme by default: ink backgrounds, warm
ivory text, cool grey surfaces, crimson accents, and subtle shark teal
highlights. A neutral `nocturne-monochrome` profile is included as well. Every
profile provides dark and light variants.

Nocturne Crimson is inspired by Ellen Joe from Zenless Zone Zero, a favorite
character of the repository owner, Evren (`evreniel`).

Optional component configs ship in their own Stow trees: terminals (`kitty`,
`ghostty`, `foot`, `wezterm`), shells (`bash`, `zsh`, `fish`), CLI tools
(`starship`, `btop`, `fastfetch`), and editors (`zed`, `code`, `vscodium`,
`neovim`, `helix`, `vim`, `emacs`, `sublime-text`). Generated color files cover
Niri, Alacritty, Kitty, Ghostty, Foot, WezTerm, Neovim, and Vim. Zed, Helix,
Emacs, Sublime Text, VS Code, and VSCodium use static Nocturne Crimson dark
theme files or color customizations.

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
| `data/themes/<profile>/<variant>.theme` | Color tokens for desktop, terminals, and editors |
| `stow/noctalia/.config/noctalia/palettes/` | Noctalia version 2 custom palettes |
| `~/.local/state/nocturne/theme/state` | Saved profile, mode, and resolved variant |
| `~/.local/state/nocturne/theme/niri-colors.kdl` | Generated Niri focus ring and border colors |
| `~/.local/state/nocturne/theme/alacritty.toml` | Generated Alacritty colors |
| `~/.local/state/nocturne/theme/kitty-colors.conf` | Generated Kitty colors |
| `~/.local/state/nocturne/theme/ghostty-colors` | Generated Ghostty colors |
| `~/.local/state/nocturne/theme/foot-colors.ini` | Generated Foot colors |
| `~/.local/state/nocturne/theme/wezterm-colors.lua` | Generated WezTerm colors table |
| `~/.local/state/nocturne/theme/nvim.lua` | Generated Neovim highlights |
| `~/.local/state/nocturne/theme/vim.vim` | Generated Vim highlights |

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
- **Kitty**: `kitty.conf` ends with
  `include ~/.local/state/nocturne/theme/kitty-colors.conf`.
- **Ghostty**: `config` loads
  `config-file = ?~/.local/state/nocturne/theme/ghostty-colors`; the leading
  question mark ignores a missing generated file.
- **Foot**: `foot.ini` includes the generated colors from `[main]` with
  `include=-~/.local/state/nocturne/theme/foot-colors.ini`.
- **WezTerm**: `wezterm.lua` loads the generated Lua table with
  `pcall(dofile, ...)` and assigns it to `config.colors` only when it returns
  a table.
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
untouched.

## Terminals, shells, and CLI tools

Shipped optional configs are starters. They are Stow symlinks into the
repository, so use local include files or app state for machine-specific
changes; the installer backs up conflicting files before Stow links them.

- **Kitty** (`~/.config/kitty/kitty.conf`), **Ghostty**
  (`~/.config/ghostty/config`), **Foot** (`~/.config/foot/foot.ini`), and
  **WezTerm** (`~/.config/wezterm/wezterm.lua`) use JetBrainsMono Nerd Font
  and wire the generated theme files listed above.
- **Bash** (`~/.bashrc`), **Zsh** (`~/.zshrc`), and **Fish**
  (`~/.config/fish/config.fish`) set history and completion defaults, carry an
  idempotent `~/.local/bin` PATH update, and initialize Starship, fzf, and
  zoxide only when installed. Each sources an optional local file:
  `~/.bashrc.local`, `~/.zshrc.local`, and
  `~/.config/fish/config.local.fish`.
- **Starship** (`~/.config/starship.toml`) defines the `nocturne` palette and
  uses `bold primary` for repository roots. Validate it with
  `STARSHIP_CONFIG="$PWD/stow/starship/.config/starship.toml" starship print-config`.
- **btop** (`~/.config/btop/btop.conf`) selects `color_theme = "nocturne"` and
  loads `~/.config/btop/themes/nocturne.theme` from the same component tree.
- **fastfetch** (`~/.config/fastfetch/config.jsonc`) uses the Crimson dark
  palette and shows the title, OS, hardware, and color modules.

## Editor themes

Zed, Helix, Emacs, Sublime Text, VS Code, and VSCodium ship static Nocturne
Crimson **dark** themes or color customizations. They do not switch when the
active profile or mode changes. Neovim and Vim follow the generated theme for
the active profile, mode, and resolved variant.

- **Zed** (`~/.config/zed/`): `themes/nocturne-crimson.json` is a Zed theme
  schema v0.2.0 file with `author`, `name`, and `themes`. `settings.json` uses
  `"theme": { "mode": "system", "light": "Nocturne Crimson", "dark": "Nocturne
  Crimson" }`; `keymap.json` adds theme picker, project panel, dock, duplicate
  line, move line, and format bindings. `auto_install_extensions` enables
  astro, dockerfile, html, kdl, lua, nix, svelte, toml, and vue extensions.
- **VS Code and VSCodium** (`~/.config/Code/User/` and
  `~/.config/VSCodium/User/`): `settings.json` selects built-in
  `Default Dark Modern` and applies `workbench.colorCustomizations` plus
  `editor.tokenColorCustomizations` for the Nocturne Crimson dark palette.
  `keybindings.json` adds theme picker, sidebar, terminal, duplicate/move
  line, format, and organize imports shortcuts. VS Code and VSCodium have no
  user-level extension recommendation setting; save recommendations in a
  workspace `.vscode/extensions.json` instead. Useful extensions for this
  setup include `rust-lang.rust-analyzer`, `ms-python.python`, `golang.go`,
  `dbaeumer.vscode-eslint`, `esbenp.prettier-vscode`,
  `tamasfe.even-better-toml`, and `redhat.vscode-yaml`.
- **Neovim** (`~/.config/nvim/init.lua`): starter options, leader mappings,
  split navigation, LSP formatting binding, diagnostics, undo directory, and
  generated theme loading. The comments list suggested plugins: tokyonight,
  telescope, nvim-tree, lspconfig, mason, treesitter, gitsigns, which-key,
  and lualine. Install them with your plugin manager.
- **Vim** (`~/.config/vim/vimrc`): read when `~/.vimrc` and `~/.vim/vimrc`
  are absent. It configures relative numbers, whitespace, undo, mappings, and
  the generated theme fallback, and lists suggested plugins in comments:
  fugitive, surround, commentary, nerdtree, fzf.vim, gitgutter, and airline.
- **Helix** (`~/.config/helix/`): `config.toml` selects `theme = "nocturne"`,
  relative line numbers, multiple buffers, cursor shapes, and basic editor
  toggles. `themes/nocturne.toml` contains the static Crimson dark palette and
  style rules.
- **Emacs** (`~/.config/emacs/`): `init.el` loads when `~/.emacs.el`,
  `~/.emacs`, and `~/.emacs.d/init.el` are absent. It configures completion,
  line numbers, scrolling, backup behavior, and `themes/` on
  `custom-theme-load-path`, then loads `nocturne-crimson` from
  `themes/nocturne-crimson-theme.el`. Suggested packages are listed in
  comments: vertico, orderless, consult, marginalia, corfu, cape, magit,
  projectile, which-key, helpful, and org-roam.
- **Sublime Text 4** (`~/.config/sublime-text/Packages/User/`):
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
- `./install.sh` and `./install.sh --skip-packages` regenerate the saved theme
  files and sync a running Noctalia without replacing a saved profile or mode.
  An invalid state file is reported and replaced with the default
  `nocturne-crimson` dark state.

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
the `blur` block in `stow/niri/.config/niri/config.kdl`: `passes`, `offset`,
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
niri validate -c stow/niri/.config/niri/config.kdl
noctalia config validate ./stow/noctalia/.config/noctalia/config.toml
```

The theme asset test checks token completeness, six digit hex values, JSON and
TOML syntax, palette and token parity, contrast ratios, static component
config wiring, all eight generated theme files per profile and variant, and
public repository formatting rules. It runs tool-based checks when `niri`,
`foot`, `luac`, `nvim`, `fish`, `zsh`, and other config tools are installed.
