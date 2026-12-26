# Theming

Nocturne ships a monochrome starting point: pure black surfaces in dark mode,
the built-in Noctalia palette, and palette-derived terminal colors.

## Noctalia theme

Edit `noctalia/.config/noctalia/config.toml`. The shipped block:

```toml
[theme]
mode = "dark"
shell_mode = "follow"
source = "builtin"
builtin = "Noctalia"
pure_black_dark = true
terminal_colors = "palette"
sync_color_scheme = true
```

Options:

- `mode`: `dark`, `light`, or `auto` following the location schedule.
- `source`: `builtin`, `wallpaper`, `community`, or `custom`.
- `builtin`: one of the bundled palettes, for example `Catppuccin`, `Nord`,
  `Gruvbox`, `Tokyo-Night`.
- `pure_black_dark`: replaces dark background roles with pure black.
- `terminal_colors`: `palette` matches the scheme, `standard` keeps
  recognizable red, green, and blue hues.
- `sync_color_scheme`: mirrors the mode to the desktop portal so browsers,
  Electron, Qt, and GTK apps follow along.

## Wallpaper

For a wallpaper-derived palette set `source = "wallpaper"` and pick a scheme
with `wallpaper_scheme` (`m3-monochrome` collapses the palette to one hue). Set
the image in Noctalia Settings, the path stays on your machine and is never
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
