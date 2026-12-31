mod common;

use common::{bin_path, repo_root};
use nocturne::json::Json;
use std::collections::{BTreeMap, BTreeSet};
use std::ffi::OsString;
use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicUsize, Ordering};

const PROFILES: [(&str, &str); 2] = [
    ("nocturne-crimson", "NocturneCrimson"),
    ("nocturne-monochrome", "NocturneMonochrome"),
];
const VARIANTS: [&str; 2] = ["dark", "light"];
const UI_KEYS: [&str; 16] = [
    "primary",
    "on_primary",
    "secondary",
    "on_secondary",
    "tertiary",
    "on_tertiary",
    "error",
    "on_error",
    "surface",
    "on_surface",
    "surface_container",
    "on_surface_variant",
    "outline_variant",
    "hover",
    "on_hover",
    "shadow",
];
const ANSI_COLORS: [&str; 8] = [
    "black", "red", "green", "yellow", "blue", "magenta", "cyan", "white",
];
const TERMINAL_KEYS: [(&str, &str); 6] = [
    ("background", "term_background"),
    ("foreground", "term_foreground"),
    ("cursor", "term_cursor"),
    ("cursor_text", "term_cursor_text"),
    ("selection_bg", "term_selection_bg"),
    ("selection_fg", "term_selection_fg"),
];
const CONTRAST_PAIRS: [(&str, &str); 13] = [
    ("primary", "on_primary"),
    ("secondary", "on_secondary"),
    ("tertiary", "on_tertiary"),
    ("error", "on_error"),
    ("surface", "on_surface"),
    ("surface_container", "on_surface_variant"),
    ("hover", "on_hover"),
    ("surface", "primary"),
    ("surface_container", "primary"),
    ("hover", "primary"),
    ("surface", "error"),
    ("term_selection_bg", "term_selection_fg"),
    ("term_cursor", "term_cursor_text"),
];
const ANSI_CONTRAST_KEYS: [&str; 13] = [
    "ansi_red",
    "ansi_green",
    "ansi_yellow",
    "ansi_blue",
    "ansi_magenta",
    "ansi_cyan",
    "bright_black",
    "bright_red",
    "bright_green",
    "bright_yellow",
    "bright_blue",
    "bright_magenta",
    "bright_cyan",
];
const THEME_FILES: [&str; 6] = [
    "niri-colors.kdl",
    "kitty-colors.conf",
    "gtk.css",
    "thunar.css",
    "nocturne.theme",
    "htoprc",
];
const CORE_COMPONENTS: [&str; 7] = [
    "niri",
    "noctalia",
    "kitty",
    "fish",
    "starship",
    "fastfetch",
    "btop",
];

const BTOP_TOKENS: [(&str, &str); 48] = [
    ("main_bg", "surface"),
    ("main_fg", "on_surface"),
    ("title", "on_surface"),
    ("hi_fg", "primary"),
    ("selected_bg", "term_selection_bg"),
    ("selected_fg", "term_selection_fg"),
    ("inactive_fg", "ansi_white"),
    ("graph_text", "on_surface"),
    ("meter_bg", "surface_container"),
    ("proc_misc", "ansi_white"),
    ("cpu_box", "primary"),
    ("mem_box", "primary"),
    ("net_box", "primary"),
    ("proc_box", "primary"),
    ("div_line", "outline_variant"),
    ("temp_start", "ansi_green"),
    ("temp_mid", "ansi_yellow"),
    ("temp_end", "error"),
    ("cpu_start", "ansi_red"),
    ("cpu_mid", "primary"),
    ("cpu_end", "bright_red"),
    ("free_start", "ansi_green"),
    ("free_mid", "bright_green"),
    ("free_end", "bright_green"),
    ("cached_start", "ansi_magenta"),
    ("cached_mid", "bright_magenta"),
    ("cached_end", "ansi_yellow"),
    ("available_start", "ansi_yellow"),
    ("available_mid", "bright_yellow"),
    ("available_end", "on_surface"),
    ("used_start", "primary"),
    ("used_mid", "ansi_red"),
    ("used_end", "bright_red"),
    ("download_start", "ansi_green"),
    ("download_mid", "bright_green"),
    ("download_end", "ansi_yellow"),
    ("upload_start", "ansi_magenta"),
    ("upload_mid", "bright_magenta"),
    ("upload_end", "primary"),
    ("process_start", "ansi_yellow"),
    ("process_mid", "primary"),
    ("process_end", "ansi_red"),
    ("proc_pause_bg", "term_selection_bg"),
    ("proc_follow_bg", "hover"),
    ("proc_banner_bg", "surface_container"),
    ("proc_banner_fg", "on_surface"),
    ("followed_bg", "hover"),
    ("followed_fg", "on_hover"),
];

const HTOP_COLORS: [(&str, &str); 35] = [
    ("color_background", "surface"),
    ("color_text", "on_surface"),
    ("color_highlight", "primary"),
    ("color_selected", "term_selection_bg"),
    ("color_cpu_low", "ansi_green"),
    ("color_cpu_med", "ansi_yellow"),
    ("color_cpu_high", "ansi_red"),
    ("color_mem_used", "primary"),
    ("color_mem_buffers", "ansi_magenta"),
    ("color_mem_cache", "ansi_yellow"),
    ("color_mem_available", "ansi_green"),
    ("color_process_normal", "on_surface"),
    ("color_process_running", "primary"),
    ("color_process_sleeping", "ansi_white"),
    ("color_process_zombie", "error"),
    ("color_process_stopped", "ansi_yellow"),
    ("color_header", "ansi_white"),
    ("color_border", "outline_variant"),
    ("color_separator", "surface_container"),
    ("color_function_key", "primary"),
    ("color_function_desc", "on_surface"),
    ("color_tree_line", "outline_variant"),
    ("color_tree_collapsed", "primary"),
    ("color_tree_expanded", "ansi_yellow"),
    ("color_load_low", "ansi_green"),
    ("color_load_med", "ansi_yellow"),
    ("color_load_high", "error"),
    ("color_priority_high", "error"),
    ("color_priority_normal", "on_surface"),
    ("color_priority_low", "ansi_white"),
    ("color_swap_used", "ansi_magenta"),
    ("color_swap_cache", "ansi_yellow"),
    ("color_temp_cool", "ansi_green"),
    ("color_temp_warm", "ansi_yellow"),
    ("color_temp_hot", "error"),
];

const JSON_FILES: [(&str, &str, bool); 4] = [
    (
        "zed_settings",
        "stow/zed/.config/nocturne/zed/settings.json",
        false,
    ),
    (
        "zed_keymap",
        "stow/zed/.config/nocturne/zed/keymap.json",
        false,
    ),
    (
        "zed_theme",
        "stow/zed/.config/nocturne/zed/themes/nocturne-crimson.json",
        false,
    ),
    (
        "fastfetch",
        "stow/fastfetch/.config/nocturne/fastfetch/config.jsonc",
        true,
    ),
];

const TEXT_CHECKS: [(&str, &[&str]); 5] = [
    (
        "stow/kitty/.config/nocturne/kitty/kitty.conf",
        &[
            "include ~/.local/state/nocturne/theme/kitty-colors.conf",
            "font_family JetBrainsMono Nerd Font",
            "window_padding_width 8",
            "background_opacity 0.82",
            "background_blur 20",
            "hide_window_decorations yes",
        ],
    ),
    (
        "stow/fish/.config/nocturne/fish/config.fish",
        &[
            "fish_add_path --global $HOME/.local/bin",
            "function fish_greeting",
            "fastfetch --key-padding-left 5",
            "starship init fish | source",
            "direnv hook fish | source",
            "zoxide init fish | source",
            "fzf --fish | source",
            "alias ls='eza --icons --group-directories-first -1'",
            "abbr gd 'git diff'",
        ],
    ),
    (
        "stow/niri/.config/nocturne/niri/config.kdl",
        &[
            r##"include optional=true "~/.local/state/nocturne/theme/niri-colors.kdl""##,
            r#"TERMINAL "kitty""#,
            "spawn-sh \"KITTY_CONFIG_DIRECTORY=\\\"$HOME/.config/nocturne/kitty\\\" exec kitty\"",
            "draw-border-with-background false",
            "background-effect",
            "blur true",
            r##"active-color "#EA5367B3""##,
            "width 2",
            "shadow {",
            "softness 45",
            "spread 0",
            "offset x=0 y=10",
            r##"color "#000000B3""##,
            r#"Super+Shift+L hotkey-overlay-title="Lock the Screen: Noctalia" { spawn-sh "noctalia msg session lock"; }"#,
        ],
    ),
    (
        "stow/starship/.config/nocturne/starship/starship.toml",
        &[r#"palette = "nocturne""#, r#"primary = "bright-red""#],
    ),
    (
        "stow/fastfetch/.config/nocturne/fastfetch/config.jsonc",
        &["nocturne/fastfetch/ellen-joe.ans", r#""type": "title""#],
    ),
];

const RETIRED_TEXT: [(&str, &[&str]); 2] = [
    (
        "stow/fish/.config/nocturne/fish/config.fish",
        &["caelestia", "sequences.txt", "foot"],
    ),
    (
        "stow/niri/.config/nocturne/niri/config.kdl",
        &["alacritty", "wezterm"],
    ),
];

const STARSHIP_PALETTE: [(&str, &str); 8] = [
    ("primary", "bright-red"),
    ("secondary", "blue"),
    ("tertiary", "cyan"),
    ("error", "red"),
    ("on_surface", "white"),
    ("on_surface_variant", "bright-black"),
    ("surface", "black"),
    ("surface_container", "bright-black"),
];

const ANSI_NAMES: [&str; 18] = [
    "black",
    "red",
    "green",
    "yellow",
    "blue",
    "purple",
    "magenta",
    "cyan",
    "white",
    "bright-black",
    "bright-red",
    "bright-green",
    "bright-yellow",
    "bright-blue",
    "bright-purple",
    "bright-magenta",
    "bright-cyan",
    "bright-white",
];

const SDDM_METADATA: [(&str, &str); 9] = [
    ("Name", "Nocturne"),
    ("Author", "Evren"),
    ("License", "MIT"),
    ("Type", "sddm-theme"),
    ("MainScript", "Main.qml"),
    ("ConfigFile", "theme.conf"),
    ("Theme-Id", "nocturne"),
    ("Theme-API", "2.0"),
    ("QtVersion", "6"),
];

static NEXT_TEMP: AtomicUsize = AtomicUsize::new(1);

struct TempDir {
    path: PathBuf,
}

impl TempDir {
    fn new(label: &str) -> Self {
        let id = NEXT_TEMP.fetch_add(1, Ordering::SeqCst);
        let path =
            std::env::temp_dir().join(format!("nocturne-{label}-{}-{id}", std::process::id()));
        let _ = fs::remove_dir_all(&path);
        fs::create_dir_all(&path).unwrap();
        Self { path }
    }
}

impl Drop for TempDir {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.path);
    }
}

struct Ctx {
    root: PathBuf,
    path: OsString,
}

impl Ctx {
    fn new(stub_dir: &Path) -> Self {
        let original_home = std::env::var_os("HOME").map(PathBuf::from);
        let mut dirs = vec![stub_dir.to_path_buf()];
        if let Some(paths) = std::env::var_os("PATH") {
            for dir in std::env::split_paths(&paths) {
                if dir.as_os_str().is_empty() {
                    continue;
                }
                if let Some(home) = &original_home {
                    if dir == home.join(".local/bin") {
                        continue;
                    }
                }
                dirs.push(dir);
            }
        }
        let path = std::env::join_paths(dirs).unwrap_or_default();
        Self {
            root: repo_root(),
            path,
        }
    }

    fn find(&self, program: &str) -> Option<PathBuf> {
        for dir in std::env::split_paths(&self.path) {
            let candidate = dir.join(program);
            if let Ok(meta) = fs::metadata(&candidate) {
                if meta.is_file() && meta.permissions().mode() & 0o111 != 0 {
                    return Some(candidate);
                }
            }
        }
        None
    }

    fn configure(&self, command: &mut Command, home: &Path, runtime: &Path) {
        command
            .env("HOME", home)
            .env("XDG_CONFIG_HOME", home.join(".config"))
            .env("XDG_STATE_HOME", home.join(".local/state"))
            .env("XDG_DATA_HOME", home.join(".local/share"))
            .env("XDG_RUNTIME_DIR", runtime)
            .env("PATH", &self.path)
            .env("NOCTURNE_ROOT", &self.root)
            .env("NO_COLOR", "1")
            .env_remove("KITTY_CONFIG_DIRECTORY")
            .env_remove("STARSHIP_CONFIG")
            .env_remove("NOCTURNE_DIR")
            .env_remove("DRY_RUN")
            .env_remove("SKIP_PACKAGES");
    }

    fn run_tool(
        &self,
        label: &str,
        program: &str,
        args: &[&str],
        home: &Path,
        runtime: &Path,
        errors: &mut Vec<String>,
    ) {
        let Some(binary) = self.find(program) else {
            return;
        };
        let mut command = Command::new(binary);
        command.args(args).stdin(Stdio::null());
        self.configure(&mut command, home, runtime);
        let Ok(output) = command.output() else {
            errors.push(format!("{label}: {program} failed"));
            return;
        };
        if !output.status.success() {
            let stdout = String::from_utf8_lossy(&output.stdout);
            let stderr = String::from_utf8_lossy(&output.stderr);
            let source = if stderr.is_empty() { stdout } else { stderr };
            let line = source.trim().lines().next().unwrap_or("");
            errors.push(format!("{label}: {program} failed: {line}"));
        }
    }
}

struct RenderHome {
    _temp: TempDir,
    home: PathBuf,
    runtime: PathBuf,
}

impl RenderHome {
    fn new(label: &str) -> Self {
        let temp = TempDir::new(label);
        let home = temp.path.join("home");
        let runtime = temp.path.join("runtime");
        fs::create_dir_all(&home).unwrap();
        fs::create_dir_all(&runtime).unwrap();
        Self {
            _temp: temp,
            home,
            runtime,
        }
    }
}

#[test]
fn theme_assets() {
    let stub_dir = TempDir::new("theme-stub");
    let stub = stub_dir.path.join("noctalia");
    fs::write(&stub, "#!/bin/sh\nexit 1\n").unwrap();
    set_mode(&stub, 0o755);

    let ctx = Ctx::new(&stub_dir.path);
    let errors = &mut Vec::new();
    let required = required_tokens();
    let mut crimson_dark = BTreeMap::new();

    for (profile, palette_name) in PROFILES {
        let mut tokens_by_variant: BTreeMap<String, BTreeMap<String, String>> = BTreeMap::new();
        for variant in VARIANTS {
            let tokens = load_tokens(&ctx.root, profile, variant, errors);
            let keys: BTreeSet<String> = tokens.keys().cloned().collect();
            let missing: Vec<String> = required.difference(&keys).cloned().collect();
            let extra: Vec<String> = keys.difference(&required).cloned().collect();
            if !missing.is_empty() {
                errors.push(format!(
                    "data/themes/{profile}/{variant}.theme: missing {}",
                    missing.join(", ")
                ));
            }
            if !extra.is_empty() {
                errors.push(format!(
                    "data/themes/{profile}/{variant}.theme: unexpected {}",
                    extra.join(", ")
                ));
            }
            if profile == "nocturne-crimson" && variant == "dark" {
                crimson_dark = tokens.clone();
            }
            tokens_by_variant.insert(variant.to_string(), tokens);
        }
        validate_palette(&ctx.root, palette_name, &tokens_by_variant, errors);
        validate_generated_files(&ctx, profile, &tokens_by_variant, errors);
    }

    validate_static_configs(&ctx, &crimson_dark, errors);
    validate_components(&ctx.root, errors);
    scan_repo(&ctx.root, errors);
    validate_btop_defaults(&ctx, errors);

    if !errors.is_empty() {
        let lines: Vec<String> = errors.iter().map(|e| format!("FAIL: {e}")).collect();
        panic!("theme asset validation failed:\n{}", lines.join("\n"));
    }
    println!(
        "theme assets valid: {} profiles, {} variants, {} core components",
        PROFILES.len(),
        PROFILES.len() * VARIANTS.len(),
        CORE_COMPONENTS.len()
    );
}

fn set_mode(path: &Path, mode: u32) {
    let mut perms = fs::metadata(path).unwrap().permissions();
    perms.set_mode(mode);
    fs::set_permissions(path, perms).unwrap();
}

fn required_tokens() -> BTreeSet<String> {
    let mut tokens = BTreeSet::new();
    for key in UI_KEYS {
        tokens.insert(key.to_string());
    }
    for (_, token) in TERMINAL_KEYS {
        tokens.insert(token.to_string());
    }
    for color in ANSI_COLORS {
        tokens.insert(format!("ansi_{color}"));
        tokens.insert(format!("bright_{color}"));
    }
    tokens
}

fn is_upper_hex_color(value: &str) -> bool {
    let bytes = value.as_bytes();
    bytes.len() == 7
        && bytes[0] == b'#'
        && bytes[1..]
            .iter()
            .all(|byte| byte.is_ascii_digit() || (b'A'..=b'F').contains(byte))
}

fn is_hex_color(value: &str) -> bool {
    let bytes = value.as_bytes();
    bytes.len() == 7 && bytes[0] == b'#' && bytes[1..].iter().all(|b| b.is_ascii_hexdigit())
}

fn is_hex_value(value: &str) -> bool {
    let bytes = value.as_bytes();
    (bytes.len() == 7 || bytes.len() == 9)
        && bytes[0] == b'#'
        && bytes[1..].iter().all(|b| b.is_ascii_hexdigit())
}

fn load_tokens(
    root: &Path,
    profile: &str,
    variant: &str,
    errors: &mut Vec<String>,
) -> BTreeMap<String, String> {
    let relative = format!("data/themes/{profile}/{variant}.theme");
    let path = root.join(&relative);
    let mut tokens = BTreeMap::new();
    if !path.is_file() {
        errors.push(format!("missing token file: {relative}"));
        return tokens;
    }
    let Ok(text) = fs::read_to_string(&path) else {
        errors.push(format!("{relative}: cannot read token file"));
        return tokens;
    };
    for (index, raw) in text.lines().enumerate() {
        let number = index + 1;
        let line = raw.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        let Some((key, value)) = line.split_once('=') else {
            errors.push(format!("{relative}:{number}: expected key=value"));
            continue;
        };
        let key = key.trim();
        let value = value.trim();
        if !is_upper_hex_color(value) {
            errors.push(format!("{relative}:{number}: invalid color {value:?}"));
        }
        if tokens.contains_key(key) {
            errors.push(format!("{relative}:{number}: duplicate token {key}"));
        }
        tokens.insert(key.to_string(), value.to_ascii_uppercase());
    }
    tokens
}

fn token<'a>(tokens: &'a BTreeMap<String, String>, key: &str) -> &'a str {
    tokens.get(key).map(String::as_str).unwrap_or("")
}

fn luminance(color: &str) -> f64 {
    fn channel(color: &str, start: usize) -> f64 {
        u8::from_str_radix(&color[start..start + 2], 16).unwrap_or(0) as f64 / 255.0
    }
    fn linear(value: f64) -> f64 {
        if value <= 0.04045 {
            value / 12.92
        } else {
            ((value + 0.055) / 1.055).powf(2.4)
        }
    }
    let red = linear(channel(color, 1));
    let green = linear(channel(color, 3));
    let blue = linear(channel(color, 5));
    0.2126 * red + 0.7152 * green + 0.0722 * blue
}

fn contrast(first: &str, second: &str) -> f64 {
    let first_luma = luminance(first);
    let second_luma = luminance(second);
    let (high, low) = if first_luma >= second_luma {
        (first_luma, second_luma)
    } else {
        (second_luma, first_luma)
    };
    (high + 0.05) / (low + 0.05)
}

fn object_keys(value: &Json) -> Option<BTreeSet<&str>> {
    match value {
        Json::Object(entries) => Some(entries.iter().map(|(key, _)| key.as_str()).collect()),
        _ => None,
    }
}

fn validate_palette(
    root: &Path,
    palette_name: &str,
    tokens_by_variant: &BTreeMap<String, BTreeMap<String, String>>,
    errors: &mut Vec<String>,
) {
    let relative = format!("stow/noctalia/.config/nocturne/noctalia/palettes/{palette_name}.json");
    let path = root.join(&relative);
    if !path.is_file() {
        errors.push(format!("missing Noctalia palette: {relative}"));
        return;
    }
    let Ok(text) = fs::read_to_string(&path) else {
        errors.push(format!("{relative}: invalid JSON: cannot read file"));
        return;
    };
    let palette = match Json::parse(&text) {
        Ok(value) => value,
        Err(error) => {
            errors.push(format!("{relative}: invalid JSON: {error}"));
            return;
        }
    };
    let Json::Object(entries) = &palette else {
        errors.push(format!("{relative}: top level must be a JSON object"));
        return;
    };
    if palette.get("version") != Some(&Json::Number(2.0)) {
        errors.push(format!("{relative}: version must be 2"));
    }
    if palette.get("base").and_then(Json::as_str) != Some("Nocturne") {
        errors.push(format!("{relative}: base must be Nocturne"));
    }
    let top_keys: BTreeSet<&str> = entries.iter().map(|(key, _)| key.as_str()).collect();
    let expected_top: BTreeSet<&str> = ["version", "base", "dark", "light"].into_iter().collect();
    if top_keys != expected_top {
        errors.push(format!(
            "{relative}: unexpected top-level keys {top_keys:?}"
        ));
    }
    for variant in VARIANTS {
        let tokens = tokens_by_variant.get(variant).unwrap();
        let Some(palette_variant) = palette.get(variant) else {
            errors.push(format!("{relative}: missing {variant} variant"));
            continue;
        };
        let variant_keys = match object_keys(palette_variant) {
            Some(keys) => keys,
            None => {
                errors.push(format!("{relative}: missing {variant} variant"));
                continue;
            }
        };
        let expected_keys: BTreeSet<&str> = UI_KEYS
            .iter()
            .copied()
            .chain(std::iter::once("terminal"))
            .collect();
        if variant_keys != expected_keys {
            errors.push(format!(
                "{relative}: {variant} keys do not match the palette schema"
            ));
            continue;
        }
        for key in UI_KEYS {
            check_color(
                relative.as_str(),
                key,
                palette_variant.get(key),
                tokens.get(key),
                errors,
            );
        }
        validate_palette_terminal(&relative, palette_variant.get("terminal"), tokens, errors);
        validate_palette_contrast(&relative, variant, tokens, errors);
    }
}

fn check_color(
    label: &str,
    name: &str,
    value: Option<&Json>,
    expected: Option<&String>,
    errors: &mut Vec<String>,
) {
    let Some(text) = value.and_then(Json::as_str) else {
        errors.push(format!("{label}: {name} is not a six digit hex color"));
        return;
    };
    if !is_upper_hex_color(text) {
        errors.push(format!("{label}: {name} is not a six digit hex color"));
        return;
    }
    if let Some(expected) = expected {
        if text.to_ascii_uppercase() != *expected {
            errors.push(format!(
                "{label}: {name} is {text}, token file has {expected}"
            ));
        }
    }
}

fn validate_palette_terminal(
    label: &str,
    terminal: Option<&Json>,
    tokens: &BTreeMap<String, String>,
    errors: &mut Vec<String>,
) {
    let mut expected_keys: BTreeSet<&str> = TERMINAL_KEYS.iter().map(|(key, _)| *key).collect();
    expected_keys.insert("normal");
    expected_keys.insert("bright");
    let Some(terminal) = terminal else {
        errors.push(format!("{label}: terminal keys do not match the schema"));
        return;
    };
    if object_keys(terminal) != Some(expected_keys) {
        errors.push(format!("{label}: terminal keys do not match the schema"));
        return;
    }
    for (key, token_key) in TERMINAL_KEYS {
        check_color(
            label,
            &format!("terminal.{key}"),
            terminal.get(key),
            tokens.get(token_key),
            errors,
        );
    }
    for (group, prefix) in [("normal", "ansi_"), ("bright", "bright_")] {
        let group_value = terminal.get(group);
        let expected_colors: BTreeSet<&str> = ANSI_COLORS.into_iter().collect();
        let group_colors = group_value.and_then(object_keys);
        if group_colors.as_ref() != Some(&expected_colors) {
            errors.push(format!("{label}: terminal.{group} is missing ANSI colors"));
            continue;
        }
        let colors = group_value.unwrap();
        for color in ANSI_COLORS {
            check_color(
                label,
                &format!("terminal.{group}.{color}"),
                colors.get(color),
                tokens.get(&format!("{prefix}{color}")),
                errors,
            );
        }
    }
}

fn validate_palette_contrast(
    label: &str,
    variant: &str,
    tokens: &BTreeMap<String, String>,
    errors: &mut Vec<String>,
) {
    for (first, second) in CONTRAST_PAIRS {
        let (Some(first_value), Some(second_value)) = (tokens.get(first), tokens.get(second))
        else {
            errors.push(format!("{label}: missing contrast tokens {first}/{second}"));
            continue;
        };
        let ratio = contrast(first_value, second_value);
        if ratio < 4.5 {
            errors.push(format!(
                "{label}: {variant} {first}/{second} contrast {ratio:.2} is below 4.5"
            ));
        }
    }
    for key in ANSI_CONTRAST_KEYS {
        let Some(value) = tokens.get(key) else {
            errors.push(format!("{label}: missing contrast token {key}"));
            continue;
        };
        let Some(background) = tokens.get("term_background") else {
            continue;
        };
        let ratio = contrast(value, background);
        if ratio < 4.5 {
            errors.push(format!(
                "{label}: {variant} {key} on term_background contrast {ratio:.2} is below 4.5"
            ));
        }
    }
}

fn validate_generated_files(
    ctx: &Ctx,
    profile: &str,
    tokens_by_variant: &BTreeMap<String, BTreeMap<String, String>>,
    errors: &mut Vec<String>,
) {
    for resolved in VARIANTS {
        let render = RenderHome::new("theme-render");
        let mut command = Command::new(bin_path());
        command
            .args(["theme", "set", profile, resolved])
            .stdin(Stdio::null());
        ctx.configure(&mut command, &render.home, &render.runtime);
        let output = command.output().unwrap();
        if !output.status.success() {
            let stdout = String::from_utf8_lossy(&output.stdout);
            let stderr = String::from_utf8_lossy(&output.stderr);
            let source = if stderr.trim().is_empty() {
                stdout
            } else {
                stderr
            };
            let detail = source.trim().lines().last().unwrap_or("");
            errors.push(format!("render {profile} {resolved}: {detail}"));
            continue;
        }
        let tokens = tokens_by_variant.get(resolved).unwrap();
        validate_generated_dir(ctx, &render, profile, resolved, tokens, errors);
    }
}

fn fail(errors: &mut Vec<String>, label: &str, message: &str) {
    errors.push(format!("{label}: {message}"));
}

fn expect(errors: &mut Vec<String>, label: &str, text: &str, needle: &str) {
    if !text.contains(needle) {
        fail(errors, label, &format!("missing {needle:?}"));
    }
}

fn validate_generated_dir(
    ctx: &Ctx,
    render: &RenderHome,
    profile: &str,
    resolved: &str,
    tokens: &BTreeMap<String, String>,
    errors: &mut Vec<String>,
) {
    let theme_dir = render.home.join(".local/state/nocturne/theme");
    let state_path = theme_dir.join("state");
    let expected_state = format!("profile={profile}\nmode={resolved}\nresolved={resolved}\n");
    if !state_path.is_file() {
        fail(errors, "state", "missing");
    } else if fs::read_to_string(&state_path).ok().as_deref() != Some(expected_state.as_str()) {
        fail(errors, "state", "content does not match");
    }
    let mut contents: BTreeMap<String, String> = BTreeMap::new();
    for name in THEME_FILES {
        let path = theme_dir.join(name);
        let label = format!("generated {name}");
        if !path.is_file() {
            fail(errors, &label, "missing");
            continue;
        }
        let mode = fs::metadata(&path).unwrap().permissions().mode() & 0o777;
        if mode != 0o644 {
            fail(errors, &label, "mode must be 644");
        }
        let Ok(text) = fs::read_to_string(&path) else {
            fail(errors, &label, "cannot read file");
            continue;
        };
        if !text.contains(&format!(
            "Generated by Nocturne theme: {profile} ({resolved})."
        )) {
            fail(errors, &label, "missing generated header");
        }
        if text.contains("${") || text.contains("THEME_TOKENS") {
            fail(errors, &label, "unexpanded template marker");
        }
        contents.insert(name.to_string(), text);
    }
    if let Some(kitty_text) = contents.get("kitty-colors.conf") {
        check_kitty_values("generated kitty-colors.conf", kitty_text, tokens, errors);
        check_kitty_parse(ctx, &render.home, &render.runtime, errors);
    }
    check_generated_gtk(&contents, tokens, errors);
    if let Some(btop_text) = contents.get("nocturne.theme") {
        check_btop_theme("generated nocturne.theme", btop_text, tokens, errors);
    }
    if let Some(htop_text) = contents.get("htoprc") {
        check_htoprc("generated htoprc", htop_text, tokens, errors);
    }
    if let Some(niri_text) = contents.get("niri-colors.kdl") {
        expect(
            errors,
            "generated niri-colors.kdl",
            niri_text,
            &format!(r##"active-color "{}B3""##, token(tokens, "primary")),
        );
        expect(
            errors,
            "generated niri-colors.kdl",
            niri_text,
            &format!(r##"inactive-color "{}""##, token(tokens, "outline_variant")),
        );
        expect(
            errors,
            "generated niri-colors.kdl",
            niri_text,
            &format!(r##"urgent-color "{}""##, token(tokens, "error")),
        );
        let niri_file = theme_dir.join("niri-colors.kdl");
        let niri_arg = niri_file.to_string_lossy().into_owned();
        ctx.run_tool(
            "generated niri-colors.kdl",
            "niri",
            &["validate", "-c", &niri_arg],
            &render.home,
            &render.runtime,
            errors,
        );
    }
}

fn check_kitty_values(
    label: &str,
    text: &str,
    tokens: &BTreeMap<String, String>,
    errors: &mut Vec<String>,
) {
    let mut values = BTreeMap::new();
    for line in text.lines() {
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        let Some((key, value)) = line.split_once(' ') else {
            fail(
                errors,
                label,
                &format!("malformed kitty option line {line:?}"),
            );
            continue;
        };
        if !is_hex_color(value) {
            fail(
                errors,
                label,
                &format!("malformed kitty option line {line:?}"),
            );
            continue;
        }
        values.insert(key.to_string(), value.to_string());
    }
    let mut expected: BTreeMap<String, String> = BTreeMap::new();
    for (key, token_key) in [
        ("background", "term_background"),
        ("foreground", "term_foreground"),
        ("cursor", "term_cursor"),
        ("cursor_text_color", "term_cursor_text"),
        ("selection_background", "term_selection_bg"),
        ("selection_foreground", "term_selection_fg"),
        ("active_border_color", "primary"),
        ("inactive_border_color", "outline_variant"),
        ("url_color", "tertiary"),
        ("active_tab_background", "surface_container"),
        ("active_tab_foreground", "on_surface"),
        ("inactive_tab_background", "surface"),
        ("inactive_tab_foreground", "on_surface_variant"),
    ] {
        expected.insert(key.to_string(), token(tokens, token_key).to_string());
    }
    for (index, color) in ANSI_COLORS.iter().enumerate() {
        expected.insert(
            format!("color{index}"),
            token(tokens, &format!("ansi_{color}")).to_string(),
        );
        expected.insert(
            format!("color{}", index + 8),
            token(tokens, &format!("bright_{color}")).to_string(),
        );
    }
    if values != expected {
        fail(
            errors,
            label,
            "kitty color values do not match the theme tokens",
        );
    }
}

fn check_kitty_parse(ctx: &Ctx, home: &Path, runtime: &Path, errors: &mut Vec<String>) {
    let Some(kitty) = ctx.find("kitty") else {
        return;
    };
    let script = "import sys\nfrom kitty.config import load_config\nload_config(sys.argv[1])\n";
    let config = ctx
        .root
        .join("stow/kitty/.config/nocturne/kitty/kitty.conf");
    let mut command = Command::new(kitty);
    command
        .args(["+runpy", script, config.to_string_lossy().as_ref()])
        .stdin(Stdio::null());
    ctx.configure(&mut command, home, runtime);
    let Ok(output) = command.output() else {
        fail(
            errors,
            "generated kitty-colors.conf parse",
            "kitty failed to run",
        );
        return;
    };
    let stdout = String::from_utf8_lossy(&output.stdout);
    let stderr = String::from_utf8_lossy(&output.stderr);
    let combined = format!("{stdout}\n{stderr}");
    if !output.status.success() {
        let detail = combined.trim().lines().last().unwrap_or("");
        fail(
            errors,
            "generated kitty-colors.conf parse",
            &format!("kitty failed: {detail}"),
        );
    } else if combined.contains("Ignoring unknown config key") {
        fail(
            errors,
            "generated kitty-colors.conf parse",
            "kitty ignored unknown config keys",
        );
    }
}

fn check_generated_gtk(
    contents: &BTreeMap<String, String>,
    tokens: &BTreeMap<String, String>,
    errors: &mut Vec<String>,
) {
    if let Some(text) = contents.get("gtk.css") {
        expect(
            errors,
            "generated gtk.css",
            text,
            &format!("@define-color accent_color {};", token(tokens, "primary")),
        );
        expect(
            errors,
            "generated gtk.css",
            text,
            &format!(
                "@define-color window_bg_color {};",
                token(tokens, "surface")
            ),
        );
        expect(
            errors,
            "generated gtk.css",
            text,
            &format!(
                "@define-color window_fg_color {};",
                token(tokens, "on_surface")
            ),
        );
        expect(
            errors,
            "generated gtk.css",
            text,
            r#"@import "thunar.css";"#,
        );
    }
    if let Some(text) = contents.get("thunar.css") {
        expect(
            errors,
            "generated thunar.css",
            text,
            &format!("background-color: {};", token(tokens, "surface")),
        );
        expect(
            errors,
            "generated thunar.css",
            text,
            &format!("color: {};", token(tokens, "primary")),
        );
        expect(
            errors,
            "generated thunar.css",
            text,
            &format!(
                ".thunar .titlebar,\n.thunar headerbar {{\n    background-color: {};",
                token(tokens, "surface")
            ),
        );
        expect(
            errors,
            "generated thunar.css",
            text,
            &format!(
                ".thunar header.top {{\n    background-color: {};",
                token(tokens, "surface")
            ),
        );
        expect(
            errors,
            "generated thunar.css",
            text,
            ".thunar .frame.standard-view",
        );
    }
}

fn check_btop_theme(
    label: &str,
    text: &str,
    tokens: &BTreeMap<String, String>,
    errors: &mut Vec<String>,
) {
    let mut values = BTreeMap::new();
    for line in text.lines() {
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        let Some(rest) = line.strip_prefix("theme[") else {
            fail(errors, label, &format!("malformed line {line:?}"));
            continue;
        };
        let Some(pos) = rest.find("]=\"") else {
            fail(errors, label, &format!("malformed line {line:?}"));
            continue;
        };
        let key = &rest[..pos];
        let value_part = &rest[pos + 3..];
        let valid_key = !key.is_empty() && key.bytes().all(|b| b.is_ascii_lowercase() || b == b'_');
        if !valid_key || !value_part.ends_with('"') {
            fail(errors, label, &format!("malformed line {line:?}"));
            continue;
        }
        let value = &value_part[..value_part.len() - 1];
        if !is_hex_color(value) {
            fail(errors, label, &format!("malformed line {line:?}"));
            continue;
        }
        values.insert(key.to_string(), value.to_string());
    }
    let expected: BTreeMap<String, String> = BTOP_TOKENS
        .iter()
        .map(|(key, token_key)| ((*key).to_string(), token(tokens, token_key).to_string()))
        .collect();
    if values != expected {
        fail(errors, label, "btop colors do not match the theme tokens");
    }
}

fn check_htoprc(
    label: &str,
    text: &str,
    tokens: &BTreeMap<String, String>,
    errors: &mut Vec<String>,
) {
    let mut values = BTreeMap::new();
    for line in text.lines() {
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        let Some((key, value)) = line.split_once('=') else {
            fail(errors, label, &format!("malformed line {line:?}"));
            continue;
        };
        values.insert(key.to_string(), value.to_string());
    }
    if values.get("color_scheme").map(String::as_str) != Some("6") {
        fail(errors, label, "color_scheme must be 6");
    }
    for key in ["fields", "sort_key", "header_margin", "hide_kernel_threads"] {
        if !values.contains_key(key) {
            fail(errors, label, &format!("missing layout field {key}"));
        }
    }
    for (key, token_key) in HTOP_COLORS {
        match values.get(key) {
            Some(value) if is_hex_color(value) => {
                if value != token(tokens, token_key) {
                    fail(errors, label, &format!("{key} must match {token_key}"));
                }
            }
            _ => fail(errors, label, &format!("invalid color for {key}")),
        }
    }
}

fn strip_jsonc(text: &str) -> String {
    let chars: Vec<char> = text.chars().collect();
    let mut out = String::new();
    let mut index = 0;
    let mut in_string = false;
    let mut escaped = false;
    while index < chars.len() {
        let ch = chars[index];
        if in_string {
            out.push(ch);
            if escaped {
                escaped = false;
            } else if ch == '\\' {
                escaped = true;
            } else if ch == '"' {
                in_string = false;
            }
            index += 1;
            continue;
        }
        if ch == '"' {
            in_string = true;
            out.push(ch);
            index += 1;
            continue;
        }
        if ch == '/' && index + 1 < chars.len() && chars[index + 1] == '/' {
            index += 2;
            while index < chars.len() && chars[index] != '\n' {
                index += 1;
            }
            continue;
        }
        if ch == '/' && index + 1 < chars.len() && chars[index + 1] == '*' {
            index += 2;
            while index + 1 < chars.len() && !(chars[index] == '*' && chars[index + 1] == '/') {
                index += 1;
            }
            if index + 1 < chars.len() {
                index += 2;
            } else {
                index = chars.len();
            }
            continue;
        }
        out.push(ch);
        index += 1;
    }
    let chars: Vec<char> = out.chars().collect();
    let mut cleaned = String::new();
    let mut index = 0;
    while index < chars.len() {
        if chars[index] == ',' {
            let mut next = index + 1;
            while next < chars.len() && chars[next].is_whitespace() {
                next += 1;
            }
            if next < chars.len() && (chars[next] == '}' || chars[next] == ']') {
                index += 1;
                continue;
            }
        }
        cleaned.push(chars[index]);
        index += 1;
    }
    cleaned
}

fn load_json_docs(root: &Path, errors: &mut Vec<String>) -> BTreeMap<String, Json> {
    let mut docs = BTreeMap::new();
    for (name, relative, is_jsonc) in JSON_FILES {
        let path = root.join(relative);
        let text = match fs::read_to_string(&path) {
            Ok(text) => text,
            Err(error) => {
                errors.push(format!("{relative}: invalid JSON: {error}"));
                continue;
            }
        };
        let payload = if is_jsonc { strip_jsonc(&text) } else { text };
        match Json::parse(&payload) {
            Ok(value) => {
                docs.insert(name.to_string(), value);
            }
            Err(error) => errors.push(format!("{relative}: invalid JSON: {error}")),
        }
    }
    docs
}

fn check_hex_values(label: &str, value: &Json, errors: &mut Vec<String>) {
    match value {
        Json::String(text) => {
            if text.starts_with('#') && !is_hex_value(text) {
                errors.push(format!("{label}: invalid hex color {text:?}"));
            }
        }
        Json::Object(entries) => {
            for (_, item) in entries {
                check_hex_values(label, item, errors);
            }
        }
        Json::Array(items) => {
            for item in items {
                check_hex_values(label, item, errors);
            }
        }
        _ => {}
    }
}

fn json_object_matches_str(value: &Json, expected: &[(&str, &str)]) -> bool {
    let Json::Object(entries) = value else {
        return false;
    };
    if entries.len() != expected.len() {
        return false;
    }
    expected.iter().all(|(key, expected_value)| {
        entries
            .iter()
            .any(|(name, item)| name == key && item.as_str() == Some(*expected_value))
    })
}

fn validate_json_configs(ctx: &Ctx, dark: &BTreeMap<String, String>, errors: &mut Vec<String>) {
    let docs = load_json_docs(&ctx.root, errors);
    for (name, relative, _) in JSON_FILES {
        if let Some(doc) = docs.get(name) {
            check_hex_values(relative, doc, errors);
        }
    }
    if let Some(settings) = docs.get("zed_settings") {
        if matches!(settings, Json::Object(_)) {
            let ok = settings
                .get("theme")
                .map(|theme| {
                    json_object_matches_str(
                        theme,
                        &[
                            ("mode", "system"),
                            ("light", "Nocturne Crimson"),
                            ("dark", "Nocturne Crimson"),
                        ],
                    )
                })
                .unwrap_or(false);
            if !ok {
                errors.push("zed settings: theme must select Nocturne Crimson".into());
            }
        }
    }
    if let Some(theme) = docs.get("zed_theme") {
        if matches!(theme, Json::Object(_)) {
            let label = "stow/zed/.config/nocturne/zed/themes/nocturne-crimson.json";
            let themes = theme.get("themes");
            if theme.get("name").and_then(Json::as_str) != Some("Nocturne Crimson") {
                errors.push(format!("{label}: expected Nocturne Crimson theme object"));
            } else if !matches!(themes, Some(Json::Array(items)) if items.len() == 1) {
                errors.push(format!("{label}: expected one theme entry"));
            } else if let Some(Json::Array(items)) = themes {
                let entry = &items[0];
                if entry.get("appearance").and_then(Json::as_str) != Some("dark") {
                    errors.push(format!("{label}: theme entry must be a dark appearance"));
                } else if !matches!(entry.get("style"), Some(Json::Object(_))) {
                    errors.push(format!("{label}: theme entry is missing style colors"));
                }
            }
        }
    }
    if let Some(Json::Array(entries)) = docs.get("zed_keymap") {
        let mut has_toggle = false;
        for entry in entries {
            if let Some(Json::Object(bindings)) = entry.get("bindings") {
                if bindings
                    .iter()
                    .any(|(_, value)| value.as_str() == Some("theme_selector::Toggle"))
                {
                    has_toggle = true;
                }
            }
        }
        if !has_toggle {
            errors.push("zed keymap: missing theme_selector::Toggle binding".into());
        }
    }
    if let Some(config) = docs.get("fastfetch") {
        if matches!(config, Json::Object(_)) {
            let mut types = BTreeSet::new();
            if let Some(Json::Array(modules)) = config.get("modules") {
                for module in modules {
                    if let Some(kind) = module.get("type").and_then(Json::as_str) {
                        types.insert(kind.to_string());
                    }
                }
            }
            if !types.contains("title") || !types.contains("colors") {
                errors.push("fastfetch config: expected title and colors modules".into());
            }
            let key_color = config
                .get("display")
                .and_then(|display| display.get("color"))
                .and_then(|color| color.get("keys"))
                .and_then(Json::as_str);
            let primary = dark.get("primary").map(String::as_str).unwrap_or("");
            if key_color != Some(primary) {
                errors.push("fastfetch config: key color must match primary".into());
            }
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
enum TomlVal {
    Str(String),
    Int(i64),
    Float(f64),
    Bool(bool),
    Array(Vec<TomlVal>),
}

fn toml_str(value: &str) -> TomlVal {
    TomlVal::Str(value.to_string())
}

fn toml_str_array(values: &[&str]) -> TomlVal {
    TomlVal::Array(values.iter().map(|value| toml_str(value)).collect())
}

fn strip_toml_comment(line: &str) -> String {
    let mut out = String::new();
    let mut in_double = false;
    let mut in_single = false;
    let mut escaped = false;
    for ch in line.chars() {
        if in_double {
            out.push(ch);
            if escaped {
                escaped = false;
            } else if ch == '\\' {
                escaped = true;
            } else if ch == '"' {
                in_double = false;
            }
            continue;
        }
        if in_single {
            out.push(ch);
            if ch == '\'' {
                in_single = false;
            }
            continue;
        }
        match ch {
            '#' => break,
            '"' => {
                in_double = true;
                out.push(ch);
            }
            '\'' => {
                in_single = true;
                out.push(ch);
            }
            _ => out.push(ch),
        }
    }
    out
}

fn parse_key_path(input: &str) -> Result<String, String> {
    let mut segments = Vec::new();
    let mut buffer = String::new();
    let mut quoted = false;
    let mut chars = input.chars();
    while let Some(ch) = chars.next() {
        if quoted {
            match ch {
                '\\' => {
                    let Some(next) = chars.next() else {
                        return Err("unterminated escape in TOML key".into());
                    };
                    buffer.push(next);
                }
                '"' => quoted = false,
                _ => buffer.push(ch),
            }
            continue;
        }
        match ch {
            '"' => quoted = true,
            '.' => {
                let segment = buffer.trim().to_string();
                if segment.is_empty() {
                    return Err("empty TOML key segment".into());
                }
                segments.push(segment);
                buffer.clear();
            }
            _ => buffer.push(ch),
        }
    }
    if quoted {
        return Err("unterminated quoted TOML key".into());
    }
    let segment = buffer.trim().to_string();
    if segment.is_empty() {
        return Err("empty TOML key".into());
    }
    segments.push(segment);
    Ok(segments.join("."))
}

fn parse_toml_string(raw: &str) -> Result<String, String> {
    let mut chars = raw.chars();
    if chars.next() != Some('"') {
        return Err("expected double quoted string".into());
    }
    let mut out = String::new();
    while let Some(ch) = chars.next() {
        match ch {
            '"' => {
                if chars.next().is_some() {
                    return Err("trailing characters after TOML string".into());
                }
                return Ok(out);
            }
            '\\' => match chars.next() {
                Some('"') => out.push('"'),
                Some('\\') => out.push('\\'),
                Some('n') => out.push('\n'),
                Some('t') => out.push('\t'),
                Some('r') => out.push('\r'),
                Some(other) => return Err(format!("unsupported TOML escape \\{other}")),
                None => return Err("unterminated TOML escape".into()),
            },
            other => out.push(other),
        }
    }
    Err("unterminated TOML string".into())
}

fn parse_toml_literal_string(raw: &str) -> Result<String, String> {
    let trimmed = raw.strip_prefix('\'').unwrap_or("");
    let Some(end) = trimmed.find('\'') else {
        return Err("unterminated TOML literal string".into());
    };
    if end + 1 != trimmed.len() {
        return Err("trailing characters after TOML literal string".into());
    }
    Ok(trimmed[..end].to_string())
}

fn split_toml_array(inner: &str) -> Result<Vec<String>, String> {
    let mut items = Vec::new();
    let mut current = String::new();
    let mut in_double = false;
    let mut in_single = false;
    let mut escaped = false;
    for ch in inner.chars() {
        if in_double {
            current.push(ch);
            if escaped {
                escaped = false;
            } else if ch == '\\' {
                escaped = true;
            } else if ch == '"' {
                in_double = false;
            }
            continue;
        }
        if in_single {
            current.push(ch);
            if ch == '\'' {
                in_single = false;
            }
            continue;
        }
        match ch {
            '"' => {
                in_double = true;
                current.push(ch);
            }
            '\'' => {
                in_single = true;
                current.push(ch);
            }
            ',' => {
                let item = current.trim().to_string();
                if item.is_empty() {
                    return Err("empty TOML array item".into());
                }
                items.push(item);
                current.clear();
            }
            _ => current.push(ch),
        }
    }
    if in_double || in_single {
        return Err("unterminated string in TOML array".into());
    }
    let item = current.trim().to_string();
    if !item.is_empty() {
        items.push(item);
    } else if !items.is_empty() {
        return Err("trailing comma in TOML array".into());
    }
    Ok(items)
}

fn parse_toml_value(raw: &str) -> Result<TomlVal, String> {
    if raw.is_empty() {
        return Err("missing TOML value".into());
    }
    if raw.starts_with('"') {
        return parse_toml_string(raw).map(TomlVal::Str);
    }
    if raw.starts_with('\'') {
        return parse_toml_literal_string(raw).map(TomlVal::Str);
    }
    if raw.starts_with('[') {
        if !raw.ends_with(']') {
            return Err("unterminated TOML array".into());
        }
        let inner = raw[1..raw.len() - 1].trim();
        if inner.is_empty() {
            return Ok(TomlVal::Array(Vec::new()));
        }
        let mut values = Vec::new();
        for item in split_toml_array(inner)? {
            values.push(parse_toml_value(&item)?);
        }
        return Ok(TomlVal::Array(values));
    }
    if raw == "true" {
        return Ok(TomlVal::Bool(true));
    }
    if raw == "false" {
        return Ok(TomlVal::Bool(false));
    }
    if let Ok(value) = raw.parse::<i64>() {
        return Ok(TomlVal::Int(value));
    }
    if raw.contains('.') {
        if let Ok(value) = raw.parse::<f64>() {
            return Ok(TomlVal::Float(value));
        }
    }
    Err(format!("invalid TOML value {raw}"))
}

fn parse_toml(text: &str) -> Result<BTreeMap<String, TomlVal>, String> {
    let mut values = BTreeMap::new();
    let mut prefix = String::new();
    for (index, raw) in text.lines().enumerate() {
        let line = strip_toml_comment(raw);
        let line = line.trim();
        if line.is_empty() {
            continue;
        }
        if line.starts_with('[') {
            if !line.ends_with(']') || line.starts_with("[[") {
                return Err(format!("line {}: invalid TOML table header", index + 1));
            }
            prefix = parse_key_path(&line[1..line.len() - 1])?;
            continue;
        }
        let Some((key_raw, value_raw)) = line.split_once('=') else {
            return Err(format!("line {}: expected key = value", index + 1));
        };
        let key = parse_key_path(key_raw)?;
        let full = if prefix.is_empty() {
            key
        } else {
            format!("{prefix}.{key}")
        };
        if values.contains_key(&full) {
            return Err(format!("line {}: duplicate TOML key {full}", index + 1));
        }
        let value = parse_toml_value(value_raw.trim())?;
        values.insert(full, value);
    }
    Ok(values)
}

fn load_toml(root: &Path, relative: &str, errors: &mut Vec<String>) -> BTreeMap<String, TomlVal> {
    let text = match fs::read_to_string(root.join(relative)) {
        Ok(text) => text,
        Err(error) => {
            errors.push(format!("{relative}: invalid TOML: {error}"));
            return BTreeMap::new();
        }
    };
    match parse_toml(&text) {
        Ok(value) => value,
        Err(error) => {
            errors.push(format!("{relative}: invalid TOML: {error}"));
            BTreeMap::new()
        }
    }
}

fn toml_table_matches(
    values: &BTreeMap<String, TomlVal>,
    prefix: &str,
    expected: &[(&str, TomlVal)],
) -> bool {
    let prefix_dot = format!("{prefix}.");
    let mut matched = 0;
    for (key, value) in values {
        if let Some(short) = key.strip_prefix(&prefix_dot) {
            matched += 1;
            match expected.iter().find(|(name, _)| *name == short) {
                Some((_, expected_value)) if expected_value == value => {}
                _ => return false,
            }
        }
    }
    matched == expected.len()
}

fn toml_is_str(values: &BTreeMap<String, TomlVal>, key: &str, expected: &str) -> bool {
    matches!(values.get(key), Some(TomlVal::Str(value)) if value == expected)
}

fn toml_is_str_array(values: &BTreeMap<String, TomlVal>, key: &str, expected: &[&str]) -> bool {
    matches!(
        values.get(key),
        Some(TomlVal::Array(items)) if *items == match toml_str_array(expected) {
            TomlVal::Array(values) => values,
            _ => unreachable!(),
        }
    )
}

fn validate_toml_configs(ctx: &Ctx, _dark: &BTreeMap<String, String>, errors: &mut Vec<String>) {
    let noctalia = load_toml(
        &ctx.root,
        "stow/noctalia/.config/nocturne/noctalia/config.toml",
        errors,
    );
    let expected_theme = [
        ("mode", toml_str("dark")),
        ("shell_mode", toml_str("follow")),
        ("source", toml_str("custom")),
        ("custom_palette", toml_str("NocturneCrimson")),
        ("terminal_colors", toml_str("palette")),
        ("sync_color_scheme", TomlVal::Bool(true)),
    ];
    if !toml_table_matches(&noctalia, "theme", &expected_theme) {
        errors.push("Noctalia config theme table does not match the Nocturne default".into());
    }
    let expected_bar = [
        ("position", toml_str("top")),
        ("thickness", TomlVal::Int(28)),
        ("background_opacity", TomlVal::Float(0.38)),
        ("border", toml_str("outline_variant")),
        ("border_width", TomlVal::Int(0)),
        ("radius", TomlVal::Int(0)),
        ("radius_top_left", TomlVal::Int(0)),
        ("radius_top_right", TomlVal::Int(0)),
        ("radius_bottom_left", TomlVal::Int(0)),
        ("radius_bottom_right", TomlVal::Int(0)),
        ("concave_edge_corners", TomlVal::Bool(false)),
        ("margin_ends", TomlVal::Int(0)),
        ("margin_edge", TomlVal::Int(0)),
        ("padding", TomlVal::Int(16)),
        ("widget_spacing", TomlVal::Int(8)),
        ("font_family", toml_str("Inter")),
        ("font_scale", TomlVal::Float(0.95)),
        (
            "start",
            toml_str_array(&["control-center", "active_window", "workspaces"]),
        ),
        ("center", toml_str_array(&[])),
        (
            "end",
            toml_str_array(&[
                "tray",
                "notifications",
                "clipboard",
                "network",
                "bluetooth",
                "volume",
                "battery",
                "clock",
            ]),
        ),
    ];
    if !toml_table_matches(&noctalia, "bar.default", &expected_bar) {
        errors.push("Noctalia config bar defaults do not match the Nocturne top bar".into());
    }
    let expected_widgets = [
        (
            "control-center.custom_image",
            toml_str("~/.config/nocturne/noctalia/assets/shark.svg"),
        ),
        ("control-center.custom_image_colorize", TomlVal::Bool(true)),
        ("active_window.display", toml_str("icon_and_text")),
        ("active_window.icon_size", TomlVal::Int(16)),
        ("active_window.max_length", TomlVal::Int(200)),
        ("active_window.title_scroll", toml_str("on_hover")),
        ("workspaces.style", toml_str("minimal")),
        ("workspaces.labels_only_when_occupied", TomlVal::Bool(true)),
        ("clock.format", toml_str("{:%a %d %b %H:%M}")),
        ("clock.tooltip_format", toml_str("{:%A, %B %d, %Y}")),
        ("network.show_label", TomlVal::Bool(false)),
        ("bluetooth.show_label", TomlVal::Bool(false)),
        ("volume.peek", TomlVal::Bool(true)),
        ("battery.peek", TomlVal::Bool(true)),
        ("notifications.hide_when_no_unread", TomlVal::Bool(true)),
    ];
    if !toml_table_matches(&noctalia, "widget", &expected_widgets) {
        errors.push("Noctalia widget config does not match the Nocturne defaults".into());
    }
    let shark = ctx
        .root
        .join("stow/noctalia/.config/nocturne/noctalia/assets/shark.svg");
    if !shark.is_file() {
        errors.push("Noctalia shark logo asset is missing".into());
    }
    let expected_dock = [
        ("enabled", TomlVal::Bool(true)),
        ("background_opacity", TomlVal::Float(0.5)),
        ("radius", TomlVal::Int(20)),
        ("reserve_space", TomlVal::Bool(false)),
        ("auto_hide", TomlVal::Bool(false)),
        ("smart_auto_hide", TomlVal::Bool(true)),
        (
            "pinned",
            toml_str_array(&[
                "brave-origin",
                "kitty",
                "thunar",
                "obsidian",
                "dev.zed.Zed",
                "com.obsproject.Studio",
                "steam",
                "spotify",
            ]),
        ),
    ];
    if !toml_table_matches(&noctalia, "dock", &expected_dock) {
        errors.push("Noctalia dock config does not match the Nocturne default".into());
    }
    if !matches!(
        noctalia.get("shell.screen_corners.enabled"),
        Some(TomlVal::Bool(true))
    ) {
        errors.push("Noctalia config screen corners must be enabled".into());
    }
    let expected_lockscreen = [
        ("enabled", TomlVal::Bool(true)),
        ("lock_before_suspend", TomlVal::Bool(true)),
        ("grace_period_seconds", TomlVal::Int(0)),
        ("fingerprint", TomlVal::Bool(true)),
        ("allow_empty_password", TomlVal::Bool(false)),
        ("blurred_desktop", TomlVal::Bool(true)),
        ("transition", toml_str_array(&["pixel"])),
        ("transition_duration", TomlVal::Float(1000.0)),
        ("edge_smoothness", TomlVal::Float(0.3)),
        ("blur_intensity", TomlVal::Float(0.5)),
        ("tint_intensity", TomlVal::Float(0.3)),
        ("tint_color", toml_str("surface")),
    ];
    if !toml_table_matches(&noctalia, "lockscreen", &expected_lockscreen) {
        errors.push("Noctalia config lockscreen defaults must keep pixel transition and secure unlock settings".into());
    }
    let login_box = format!("lockscreen-login-box{}eDP-1", '@');
    let login_key = |suffix: &str| format!("lockscreen_widgets.widget.{login_box}.{suffix}");
    let expected_lockscreen_widgets: Vec<(String, TomlVal)> = vec![
        ("lockscreen_widgets.enabled".into(), TomlVal::Bool(true)),
        ("lockscreen_widgets.schema_version".into(), TomlVal::Int(2)),
        (
            "lockscreen_widgets.widget_order".into(),
            toml_str_array(&[&login_box, "clock_main", "welcome_main"]),
        ),
        (login_key("type"), toml_str("login_box")),
        (login_key("output"), toml_str("eDP-1")),
        (login_key("cx"), TomlVal::Float(960.0)),
        (login_key("cy"), TomlVal::Float(898.0)),
        (login_key("box_width"), TomlVal::Float(810.0)),
        (login_key("box_height"), TomlVal::Float(196.0)),
        (login_key("rotation"), TomlVal::Float(0.0)),
        (login_key("enabled"), TomlVal::Bool(true)),
        (login_key("settings.layout"), toml_str("regular")),
        (
            login_key("settings.show_session_buttons"),
            TomlVal::Bool(true),
        ),
        (login_key("settings.show_media"), TomlVal::Bool(true)),
        (
            login_key("settings.show_media_controls"),
            TomlVal::Bool(true),
        ),
        (login_key("settings.show_weather"), TomlVal::Bool(true)),
        (login_key("settings.show_login_button"), TomlVal::Bool(true)),
        (login_key("settings.show_caps_lock"), TomlVal::Bool(true)),
        (
            login_key("settings.show_keyboard_layout"),
            TomlVal::Bool(true),
        ),
        (
            login_key("settings.show_password_reveal"),
            TomlVal::Bool(true),
        ),
        (login_key("settings.show_unlock_hint"), TomlVal::Bool(true)),
        (
            login_key("settings.background_color"),
            toml_str("surface_container"),
        ),
        (
            login_key("settings.background_opacity"),
            TomlVal::Float(0.75),
        ),
        (
            login_key("settings.background_radius"),
            TomlVal::Float(16.0),
        ),
        (login_key("settings.input_opacity"), TomlVal::Float(0.9)),
        (login_key("settings.input_radius"), TomlVal::Float(8.0)),
        (
            login_key("settings.center_password_text"),
            TomlVal::Bool(false),
        ),
        (
            "lockscreen_widgets.widget.clock_main.type".into(),
            toml_str("clock"),
        ),
        (
            "lockscreen_widgets.widget.clock_main.cx".into(),
            TomlVal::Float(960.0),
        ),
        (
            "lockscreen_widgets.widget.clock_main.cy".into(),
            TomlVal::Float(230.0),
        ),
        (
            "lockscreen_widgets.widget.clock_main.enabled".into(),
            TomlVal::Bool(true),
        ),
        (
            "lockscreen_widgets.widget.clock_main.settings.clock_style".into(),
            toml_str("digital"),
        ),
        (
            "lockscreen_widgets.widget.clock_main.settings.format".into(),
            toml_str("{:%H:%M}"),
        ),
        (
            "lockscreen_widgets.widget.clock_main.settings.color".into(),
            toml_str("on_surface"),
        ),
        (
            "lockscreen_widgets.widget.clock_main.settings.center_text".into(),
            TomlVal::Bool(true),
        ),
        (
            "lockscreen_widgets.widget.welcome_main.type".into(),
            toml_str("welcome"),
        ),
        (
            "lockscreen_widgets.widget.welcome_main.cx".into(),
            TomlVal::Float(960.0),
        ),
        (
            "lockscreen_widgets.widget.welcome_main.cy".into(),
            TomlVal::Float(380.0),
        ),
        (
            "lockscreen_widgets.widget.welcome_main.enabled".into(),
            TomlVal::Bool(true),
        ),
        (
            "lockscreen_widgets.widget.welcome_main.settings.show_avatar".into(),
            TomlVal::Bool(true),
        ),
        (
            "lockscreen_widgets.widget.welcome_main.settings.avatar_size".into(),
            TomlVal::Int(96),
        ),
        (
            "lockscreen_widgets.widget.welcome_main.settings.avatar_shape".into(),
            toml_str("circular"),
        ),
        (
            "lockscreen_widgets.widget.welcome_main.settings.show_avatar_border".into(),
            TomlVal::Bool(false),
        ),
        (
            "lockscreen_widgets.widget.welcome_main.settings.show_name".into(),
            TomlVal::Bool(true),
        ),
        (
            "lockscreen_widgets.widget.welcome_main.settings.background".into(),
            TomlVal::Bool(false),
        ),
        (
            "lockscreen_widgets.widget.welcome_main.settings.color".into(),
            toml_str("on_surface"),
        ),
    ];
    for (key, expected) in &expected_lockscreen_widgets {
        if noctalia.get(key) != Some(expected) {
            errors.push(format!(
                "Noctalia config lockscreen widget entry must match {expected:?}: {key}"
            ));
        }
    }
    if !toml_is_str_array(&noctalia, "wallpaper.transition", &["pixel"])
        || !matches!(
            noctalia.get("wallpaper.transition_on_startup"),
            Some(TomlVal::Bool(true))
        )
    {
        errors.push("Noctalia config wallpaper transitions must use pixel on startup".into());
    }
    if !toml_is_str_array(&noctalia, "plugins.enabled", &["noctalia/mpvpaper"]) {
        errors.push("Noctalia config must enable noctalia/mpvpaper".into());
    }
    if !toml_is_str(
        &noctalia,
        "plugin_settings.noctalia/mpvpaper.video_directory",
        "~/Pictures/Wallpapers",
    ) {
        errors.push("Noctalia mpvpaper plugin video_directory mismatch".into());
    }
    if !toml_is_str(
        &noctalia,
        "plugin_settings.noctalia/mpvpaper.auto_pause",
        "off",
    ) {
        errors.push("Noctalia mpvpaper auto_pause must be off for focus control".into());
    }

    let starship = load_toml(
        &ctx.root,
        "stow/starship/.config/nocturne/starship/starship.toml",
        errors,
    );
    if !toml_is_str(&starship, "palette", "nocturne") {
        errors.push("starship config: palette must be nocturne".into());
    }
    let expected_palette: Vec<(&str, TomlVal)> = STARSHIP_PALETTE
        .iter()
        .map(|(key, value)| (*key, toml_str(value)))
        .collect();
    if !toml_table_matches(&starship, "palettes.nocturne", &expected_palette) {
        errors.push("starship palette: must use the expected ANSI color names".into());
    }
    let prefix = "palettes.nocturne.";
    for (key, value) in &starship {
        if let Some(short) = key.strip_prefix(prefix) {
            let valid = matches!(value, TomlVal::Str(name) if ANSI_NAMES.contains(&name.as_str()));
            if !valid {
                errors.push(format!(
                    "starship palette: {short} must be a named ANSI color"
                ));
            }
        }
    }
    if !starship.contains_key("directory.repo_root_style") {
        errors.push("starship config: directory.repo_root_style is required".into());
    }
}

fn validate_text_configs(ctx: &Ctx, errors: &mut Vec<String>) {
    for (relative, needles) in TEXT_CHECKS {
        let path = ctx.root.join(relative);
        if !path.is_file() {
            errors.push(format!("missing config file: {relative}"));
            continue;
        }
        let Ok(text) = fs::read_to_string(&path) else {
            errors.push(format!("{relative}: cannot read file"));
            continue;
        };
        for needle in needles {
            if !text.contains(needle) {
                errors.push(format!("{relative}: missing {needle:?}"));
            }
        }
    }
    for (relative, banned) in RETIRED_TEXT {
        let path = ctx.root.join(relative);
        let Ok(text) = fs::read_to_string(&path) else {
            continue;
        };
        let lowered = text.to_lowercase();
        for needle in banned {
            if lowered.contains(needle) {
                errors.push(format!(
                    "{relative}: unexpected retired reference {needle:?}"
                ));
            }
        }
    }
    let niri_relative = "stow/niri/.config/nocturne/niri/config.kdl";
    if let Ok(niri) = fs::read_to_string(ctx.root.join(niri_relative)) {
        if niri.contains("swaylock") || niri.contains("Super+Alt+L") {
            errors.push(format!(
                "{niri_relative}: retired swaylock lock bind must not be present"
            ));
        }
        if niri
            .lines()
            .any(|line| line.trim_start().starts_with("Mod+Shift+L "))
        {
            errors.push(format!(
                "{niri_relative}: Mod+Shift+L conflicts with Super+Shift+L lock bind"
            ));
        }
    }
    validate_btop_text(ctx, errors);
}

fn validate_btop_text(ctx: &Ctx, errors: &mut Vec<String>) {
    let relative = "stow/btop/.config/nocturne/btop/btop.conf";
    let Ok(btop) = fs::read_to_string(ctx.root.join(relative)) else {
        errors.push(format!("{relative}: cannot read file"));
        return;
    };
    for line in btop.lines() {
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        let valid = match line.split_once(" = ") {
            Some((key, value)) => {
                !key.is_empty()
                    && key.bytes().all(|b| b.is_ascii_lowercase() || b == b'_')
                    && !value.is_empty()
            }
            None => false,
        };
        if !valid {
            errors.push(format!("btop config: malformed line {line:?}"));
        }
    }
    for needle in [
        r#"color_theme = "nocturne""#,
        "theme_background = false",
        r#"shown_boxes = "cpu mem net proc gpu0""#,
        "save_config_on_exit = false",
    ] {
        if !btop.contains(needle) {
            errors.push(format!("btop config: missing {needle:?}"));
        }
    }
}

fn validate_syntax(ctx: &Ctx, errors: &mut Vec<String>) {
    let Some(fish) = ctx.find("fish") else {
        return;
    };
    let relative = "stow/fish/.config/nocturne/fish/config.fish";
    let path = ctx.root.join(relative);
    let render = RenderHome::new("theme-fish");
    let mut command = Command::new(fish);
    command
        .args(["-n", path.to_string_lossy().as_ref()])
        .stdin(Stdio::null());
    ctx.configure(&mut command, &render.home, &render.runtime);
    let Ok(output) = command.output() else {
        errors.push(format!("{relative}: fish -n failed to run"));
        return;
    };
    if !output.status.success() {
        let stdout = String::from_utf8_lossy(&output.stdout);
        let stderr = String::from_utf8_lossy(&output.stderr);
        let source = if stderr.is_empty() { stdout } else { stderr };
        let detail = source.trim().lines().next().unwrap_or("");
        errors.push(format!("{relative}: fish -n failed: {detail}"));
    }
}

fn validate_sddm_and_uwsm(ctx: &Ctx, dark: &BTreeMap<String, String>, errors: &mut Vec<String>) {
    let sddm_dir = ctx.root.join("data/sddm/nocturne");
    let metadata_path = sddm_dir.join("metadata.desktop");
    let main_path = sddm_dir.join("Main.qml");
    let config_path = sddm_dir.join("theme.conf");
    let poster_path = ctx.root.join("data/wallpapers/Ellen.png");
    for path in [&metadata_path, &main_path, &config_path, &poster_path] {
        if !path.is_file() {
            let relative = path.strip_prefix(&ctx.root).unwrap_or(path);
            errors.push(format!("SDDM theme: missing {}", relative.display()));
            return;
        }
    }
    let metadata_text = fs::read_to_string(&metadata_path).unwrap();
    let metadata = parse_sddm_metadata(&metadata_text, errors);
    for (key, expected) in SDDM_METADATA {
        let actual = metadata.get(key).map(String::as_str);
        if actual != Some(expected) {
            errors.push(format!(
                "SDDM metadata: {key} expected {expected:?}, got {actual:?}"
            ));
        }
    }
    let config = fs::read_to_string(&config_path).unwrap();
    if !config.contains("Background=Ellen.png") {
        errors.push("SDDM theme.conf: Background must be Ellen.png".into());
    }
    let qml = fs::read_to_string(&main_path).unwrap();
    for (token, label) in [
        ("Ellen.png", "poster source"),
        ("sddm.login(", "login call"),
        ("userModel.lastUser", "last user"),
        ("sessionModel", "session model"),
        ("sddm.powerOff()", "power off action"),
        ("sddm.reboot()", "reboot action"),
        ("sddm.suspend()", "suspend action"),
        ("sddm.hibernate()", "hibernate action"),
        ("ListModel", "power model"),
        ("required property string glyph", "power glyph role"),
        ("required property string label", "power label role"),
        ("required property string action", "power action role"),
    ] {
        if !qml.contains(token) {
            errors.push(format!("SDDM Main.qml: missing {label} ({token})"));
        }
    }
    if qml.contains("modelData") {
        errors.push(
            "SDDM Main.qml: delegates must use required model roles instead of modelData".into(),
        );
    }
    for (label, key) in [
        ("surface", "surface"),
        ("surface container", "surface_container"),
        ("on surface", "on_surface"),
        ("on surface variant", "on_surface_variant"),
        ("outline variant", "outline_variant"),
        ("primary", "primary"),
        ("on primary", "on_primary"),
        ("hover", "hover"),
        ("error", "error"),
    ] {
        let color = token(dark, key);
        if !qml.contains(color) {
            errors.push(format!(
                "SDDM Main.qml: missing Nocturne Crimson {label} {color}"
            ));
        }
    }
    let lowered = qml.to_lowercase();
    for forbidden in [
        "keyitdev",
        "sddm-astronaut",
        "numberanimation",
        "rotationanimation",
        "propertyanimation",
        "behavior on",
    ] {
        if lowered.contains(forbidden) {
            errors.push(format!(
                "SDDM Main.qml: forbidden animation or credit token {forbidden}"
            ));
        }
    }
    let links = fs::read_to_string(ctx.root.join("data/integration/links.tsv")).unwrap_or_default();
    if !links.contains("niri\t.config/uwsm/env-niri.d/nocturne\tdata/integration/uwsm-niri-env.sh")
    {
        errors.push("UWSM integration: missing env-niri.d/nocturne link".into());
    }
    let env_path = ctx.root.join("data/integration/uwsm-niri-env.sh");
    match fs::read_to_string(&env_path) {
        Err(_) => errors.push("UWSM integration: missing uwsm-niri-env.sh".into()),
        Ok(env_text) => {
            for (needle, message) in [
                (
                    r#"export NIRI_CONFIG="${HOME}/.config/nocturne/niri/config.kdl""#,
                    "UWSM integration: NIRI_CONFIG export missing",
                ),
                (
                    r#"export NOCTALIA_CONFIG_HOME="${HOME}/.config/nocturne""#,
                    "UWSM integration: NOCTALIA_CONFIG_HOME export missing",
                ),
                (
                    r#"export KITTY_CONFIG_DIRECTORY="${HOME}/.config/nocturne/kitty""#,
                    "UWSM integration: KITTY_CONFIG_DIRECTORY export missing",
                ),
                (
                    r#"export TERMINAL="kitty""#,
                    "UWSM integration: TERMINAL export missing",
                ),
            ] {
                if !env_text.contains(needle) {
                    errors.push(message.into());
                }
            }
        }
    }
    let service_path = ctx.root.join("data/integration/niri.service.conf");
    match fs::read_to_string(&service_path) {
        Err(_) => errors.push("Niri integration: missing niri.service.conf".into()),
        Ok(service_text) => {
            for needle in [
                r#"Environment="NOCTALIA_CONFIG_HOME=%h/.config/nocturne""#,
                r#"Environment="KITTY_CONFIG_DIRECTORY=%h/.config/nocturne/kitty""#,
                r#"Environment="TERMINAL=kitty""#,
            ] {
                if !service_text.contains(needle) {
                    errors.push(format!("Niri integration: missing {needle}"));
                }
            }
        }
    }
    if !links.contains("kitty\t.local/bin/kitty\tdata/integration/wrapper.sh") {
        errors.push("Integration: missing kitty wrapper link".into());
    }
}

fn parse_sddm_metadata(text: &str, errors: &mut Vec<String>) -> BTreeMap<String, String> {
    let mut values = BTreeMap::new();
    for raw in text.lines() {
        let line = raw.trim();
        if line.is_empty()
            || line.starts_with('#')
            || line.starts_with(';')
            || line.starts_with('[')
            || !line.contains('=')
        {
            continue;
        }
        let Some((key, value)) = line.split_once('=') else {
            continue;
        };
        values.insert(key.trim().to_string(), value.trim().to_string());
    }
    if !text.trim_start().starts_with("[SddmGreeterTheme]") {
        errors.push("SDDM metadata: missing [SddmGreeterTheme] section".into());
    }
    values
}

fn validate_static_configs(ctx: &Ctx, dark: &BTreeMap<String, String>, errors: &mut Vec<String>) {
    validate_json_configs(ctx, dark, errors);
    validate_toml_configs(ctx, dark, errors);
    validate_text_configs(ctx, errors);
    validate_syntax(ctx, errors);
    validate_sddm_and_uwsm(ctx, dark, errors);
}

fn has_any_file(dir: &Path) -> bool {
    let Ok(entries) = fs::read_dir(dir) else {
        return false;
    };
    for entry in entries.flatten() {
        let path = entry.path();
        if path.is_file() {
            return true;
        }
        if path.is_dir() && has_any_file(&path) {
            return true;
        }
    }
    false
}

fn validate_components(root: &Path, errors: &mut Vec<String>) {
    for component in CORE_COMPONENTS {
        let tree = root.join("stow").join(component);
        if !tree.is_dir() {
            errors.push(format!(
                "component {component}: missing directory stow/{component}"
            ));
        } else if !has_any_file(&tree) {
            errors.push(format!(
                "component {component}: empty directory stow/{component}"
            ));
        }
    }
}

fn collect_files(dir: &Path, out: &mut Vec<PathBuf>) {
    let Ok(entries) = fs::read_dir(dir) else {
        return;
    };
    let mut entries: Vec<_> = entries.flatten().collect();
    entries.sort_by_key(|entry| entry.file_name());
    for entry in entries {
        let name = entry.file_name();
        if name == ".git" || name == "target" {
            continue;
        }
        let path = entry.path();
        let Ok(meta) = fs::symlink_metadata(&path) else {
            continue;
        };
        if meta.is_dir() {
            collect_files(&path, out);
        } else if path.is_file() {
            out.push(path);
        }
    }
}

fn scan_repo(root: &Path, errors: &mut Vec<String>) {
    let mut files = Vec::new();
    collect_files(root, &mut files);
    for path in files {
        let Ok(text) = fs::read_to_string(&path) else {
            continue;
        };
        let relative = path.strip_prefix(root).unwrap_or(&path);
        let label = relative.display().to_string();
        if text.contains('\u{2014}') {
            errors.push(format!("{label}: contains an em dash"));
        }
        if text.chars().any(|ch| ch as u32 > 0x1F000) {
            errors.push(format!("{label}: contains an emoji"));
        }
        if contains_private_home_path(&text) {
            errors.push(format!("{label}: contains a real home path"));
        }
        if contains_windows_home_path(&text) {
            errors.push(format!("{label}: contains a user home path"));
        }
        for email in find_emails(&text) {
            let lowered = email.to_lowercase();
            let allowed = lowered == "contact@evreniel.com"
                || lowered == "git@github.com"
                || lowered.ends_with("@example.com")
                || lowered.ends_with("@example.org");
            if !allowed {
                errors.push(format!("{label}: unexpected email {email}"));
            }
        }
        for (description, detected) in [
            ("private key", has_private_key(&text)),
            ("GitHub token", has_github_token(&text)),
            ("GitHub PAT", has_github_pat(&text)),
            ("AWS key", has_aws_key(&text)),
            ("Slack token", has_slack_token(&text)),
            ("API secret key", has_api_secret_key(&text)),
        ] {
            if detected {
                errors.push(format!("{label}: contains {description}"));
            }
        }
    }
}

fn contains_private_home_path(text: &str) -> bool {
    let mut start = 0;
    while let Some(offset) = text[start..].find("/home/") {
        let index = start + offset;
        let after = index + "/home/".len();
        let rest = &text[after..];
        let tester_allowed = if let Some(tail) = rest.strip_prefix("tester") {
            tail.chars()
                .next()
                .map(|ch| !(ch.is_alphanumeric() || ch == '_'))
                .unwrap_or(true)
        } else {
            false
        };
        if !tester_allowed {
            let mut length = 0;
            for ch in rest.chars() {
                if ch.is_ascii_alphanumeric() || matches!(ch, '.' | '_' | '-') {
                    length += ch.len_utf8();
                } else {
                    break;
                }
            }
            if length > 0 && rest[length..].starts_with('/') {
                return true;
            }
        }
        start = index + 1;
    }
    false
}

fn contains_windows_home_path(text: &str) -> bool {
    let bytes = text.as_bytes();
    let mut index = 0;
    while index + 8 < bytes.len() {
        if &bytes[index..index + 2] == b"C:" {
            let mut cursor = index + 2;
            let slashes_start = cursor;
            while cursor < bytes.len() && bytes[cursor] == b'\\' {
                cursor += 1;
            }
            if cursor > slashes_start
                && bytes[cursor..].starts_with(b"Users")
                && cursor + 5 < bytes.len()
            {
                cursor += 5;
                let second_start = cursor;
                while cursor < bytes.len() && bytes[cursor] == b'\\' {
                    cursor += 1;
                }
                if cursor > second_start {
                    return true;
                }
            }
        }
        index += 1;
    }
    false
}

fn find_emails(text: &str) -> Vec<String> {
    fn is_local(ch: char) -> bool {
        ch.is_ascii_alphanumeric() || matches!(ch, '.' | '_' | '%' | '+' | '-')
    }
    fn is_domain(ch: char) -> bool {
        ch.is_ascii_alphanumeric() || matches!(ch, '.' | '-')
    }
    let chars: Vec<char> = text.chars().collect();
    let mut emails = Vec::new();
    let mut pos = 0;
    while pos < chars.len() {
        let Some(at_offset) = chars[pos..].iter().position(|ch| *ch == '@') else {
            break;
        };
        let at = pos + at_offset;
        let mut local_start = at;
        while local_start > pos && is_local(chars[local_start - 1]) {
            local_start -= 1;
        }
        if local_start == at {
            pos = at + 1;
            continue;
        }
        let domain_start = at + 1;
        if domain_start >= chars.len() || !is_domain(chars[domain_start]) {
            pos = at + 1;
            continue;
        }
        let mut domain_end = domain_start;
        while domain_end < chars.len() && is_domain(chars[domain_end]) {
            domain_end += 1;
        }
        let mut matched = None;
        let mut dot = domain_end;
        while dot > domain_start + 1 {
            dot -= 1;
            if chars[dot] != '.' {
                continue;
            }
            let mut letters_end = dot + 1;
            while letters_end < domain_end && chars[letters_end].is_ascii_alphabetic() {
                letters_end += 1;
            }
            if letters_end >= dot + 3 {
                matched = Some(letters_end);
                break;
            }
        }
        if let Some(end) = matched {
            let email: String = chars[local_start..end].iter().collect();
            emails.push(email);
            pos = end;
        } else {
            pos = at + 1;
        }
    }
    emails
}

fn has_private_key(text: &str) -> bool {
    let prefix = "-----BEGIN ";
    let suffix = "PRIVATE KEY-----";
    let mut from = 0;
    while let Some(offset) = text[from..].find(prefix) {
        let mut index = from + offset + prefix.len();
        while let Some(ch) = text[index..].chars().next() {
            if !(ch.is_ascii_uppercase() || ch == ' ') {
                break;
            }
            if text[index..].starts_with(suffix) {
                return true;
            }
            index += ch.len_utf8();
        }
        from = from + offset + 1;
    }
    false
}

fn count_while(text: &str, mut index: usize, predicate: impl Fn(u8) -> bool) -> usize {
    let bytes = text.as_bytes();
    let mut count = 0;
    while index < bytes.len() && predicate(bytes[index]) {
        index += 1;
        count += 1;
    }
    count
}

fn has_github_token(text: &str) -> bool {
    for prefix in ["ghp_", "gho_", "ghu_", "ghs_", "ghr_"] {
        let mut from = 0;
        while let Some(offset) = text[from..].find(prefix) {
            let start = from + offset + prefix.len();
            if count_while(text, start, |b| b.is_ascii_alphanumeric()) >= 20 {
                return true;
            }
            from = from + offset + 1;
        }
    }
    false
}

fn has_github_pat(text: &str) -> bool {
    let prefix = "github_pat_";
    let mut from = 0;
    while let Some(offset) = text[from..].find(prefix) {
        let start = from + offset + prefix.len();
        if count_while(text, start, |b| b.is_ascii_alphanumeric() || b == b'_') >= 20 {
            return true;
        }
        from = from + offset + 1;
    }
    false
}

fn has_aws_key(text: &str) -> bool {
    let mut from = 0;
    while let Some(offset) = text[from..].find("AKIA") {
        let start = from + offset + 4;
        if count_while(text, start, |b| {
            b.is_ascii_digit() || b.is_ascii_uppercase()
        }) >= 16
        {
            return true;
        }
        from = from + offset + 1;
    }
    false
}

fn has_slack_token(text: &str) -> bool {
    let bytes = text.as_bytes();
    let mut index = 0;
    while index + 4 < bytes.len() {
        if &bytes[index..index + 3] == b"xox"
            && matches!(bytes[index + 3], b'a' | b'b' | b'p' | b'r' | b's')
            && bytes[index + 4] == b'-'
        {
            let count = count_while(text, index + 5, |b| b.is_ascii_alphanumeric() || b == b'-');
            if count >= 10 {
                return true;
            }
        }
        index += 1;
    }
    false
}

fn has_api_secret_key(text: &str) -> bool {
    let prefix = "sk-";
    let mut from = 0;
    while let Some(offset) = text[from..].find(prefix) {
        let index = from + offset;
        let boundary = if index == 0 {
            true
        } else {
            let previous = text[..index].chars().next_back().unwrap_or(' ');
            !(previous.is_alphanumeric() || previous == '_')
        };
        if boundary && count_while(text, index + prefix.len(), |b| b.is_ascii_alphanumeric()) >= 20
        {
            return true;
        }
        from = index + 1;
    }
    false
}

fn validate_btop_defaults(ctx: &Ctx, errors: &mut Vec<String>) {
    let Some(btop) = ctx.find("btop") else {
        return;
    };
    let temp = TempDir::new("theme-btop");
    let binary = temp.path.join("btop");
    if fs::copy(&btop, &binary).is_err() {
        errors.push("btop defaults: could not copy btop binary".into());
        return;
    }
    set_mode(&binary, 0o755);
    let home = temp.path.join("home");
    let runtime = temp.path.join("runtime");
    let _ = fs::create_dir_all(&home);
    let _ = fs::create_dir_all(&runtime);
    let mut command = Command::new(&binary);
    command.arg("--default-config").stdin(Stdio::null());
    ctx.configure(&mut command, &home, &runtime);
    let Ok(output) = command.output() else {
        errors.push("btop defaults: btop --default-config failed".into());
        return;
    };
    if !output.status.success() {
        errors.push("btop defaults: btop --default-config failed".into());
        return;
    }
    let default_text = String::from_utf8_lossy(&output.stdout);
    let default_keys = btop_config_keys(&default_text);
    let ours = fs::read_to_string(ctx.root.join("stow/btop/.config/nocturne/btop/btop.conf"))
        .unwrap_or_default();
    let our_keys = btop_config_keys(&ours);
    let unknown: Vec<String> = our_keys.difference(&default_keys).cloned().collect();
    if !unknown.is_empty() {
        errors.push(format!("btop config: unknown keys {unknown:?}"));
    }
}

fn btop_config_keys(text: &str) -> BTreeSet<String> {
    let mut keys = BTreeSet::new();
    for line in text.lines() {
        let bytes = line.as_bytes();
        let mut index = 0;
        while index < bytes.len() && (bytes[index].is_ascii_lowercase() || bytes[index] == b'_') {
            index += 1;
        }
        if index == 0 {
            continue;
        }
        let mut next = index;
        while next < bytes.len() && bytes[next].is_ascii_whitespace() {
            next += 1;
        }
        if next < bytes.len() && bytes[next] == b'=' {
            keys.insert(line[..index].to_string());
        }
    }
    keys
}

#[test]
fn theme_asset_scanner_detectors() {
    assert!(has_private_key(concat!(
        "-----BEGIN ",
        "PRIVATE KEY-----\nabc"
    )));
    assert!(has_private_key(concat!(
        "-----BEGIN ",
        "RSA ",
        "PRIVATE KEY-----"
    )));
    assert!(has_private_key(concat!(
        "-----BEGIN ",
        "OPENSSH ",
        "PRIVATE KEY-----"
    )));
    assert!(!has_private_key(concat!("-----BEGIN ", "PUBLIC KEY-----")));
    assert!(!has_private_key(concat!("-----BEGIN ", "CERTIFICATE-----")));

    assert!(contains_private_home_path(concat!("/home/", "alice/notes")));
    assert!(!contains_private_home_path(concat!(
        "/home/",
        "tester/notes"
    )));
    assert!(!contains_private_home_path(concat!("/home/", "tester")));
    assert!(contains_windows_home_path(concat!(
        r"C:\",
        "Users\\alice\\file.txt"
    )));
    assert!(!contains_windows_home_path(concat!(
        r"C:\",
        "Program Files\\app"
    )));

    let emails = find_emails("contact@evreniel.com, dev@example.org, a@b.c");
    assert_eq!(
        emails,
        vec![
            "contact@evreniel.com".to_string(),
            "dev@example.org".to_string()
        ]
    );

    let github_token = format!("ghp_{}", "A".repeat(20));
    assert!(has_github_token(&github_token));
    assert!(!has_github_token("ghp_short"));
    let secret_key = format!("sk-{}", "a".repeat(20));
    assert!(has_api_secret_key(&secret_key));
    assert!(!has_api_secret_key(&format!("task-{}", "a".repeat(20))));
}
