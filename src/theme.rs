use crate::fsutil::{
    chmod, create_temp_dir, first_line, is_dir_nolink, is_file_nolink, lexists, remove_path,
};
use crate::output::{err, info, ok, section, warn};
use crate::paths::{dry_run, home, root};
use crate::process::{capture, command_exists};
use std::collections::HashMap;
use std::fs;
use std::path::{Path, PathBuf};

pub const THEME_PROFILES: [&str; 2] = ["nocturne-crimson", "nocturne-monochrome"];
pub const THEME_MODES: [&str; 3] = ["dark", "light", "auto"];
pub const THEME_DEFAULT_PROFILE: &str = "nocturne-crimson";
pub const THEME_DEFAULT_MODE: &str = "dark";

const REQUIRED_TOKEN_LIST: [&str; 38] = [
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
    "term_background",
    "term_foreground",
    "term_cursor",
    "term_cursor_text",
    "term_selection_bg",
    "term_selection_fg",
    "ansi_black",
    "ansi_red",
    "ansi_green",
    "ansi_yellow",
    "ansi_blue",
    "ansi_magenta",
    "ansi_cyan",
    "ansi_white",
    "bright_black",
    "bright_red",
    "bright_green",
    "bright_yellow",
    "bright_blue",
    "bright_magenta",
    "bright_cyan",
    "bright_white",
];

pub fn theme_state_dir() -> PathBuf {
    home().join(".local/state/nocturne/theme")
}

pub fn theme_state_file() -> PathBuf {
    theme_state_dir().join("state")
}

pub fn theme_niri_file() -> PathBuf {
    theme_state_dir().join("niri-colors.kdl")
}

pub fn theme_kitty_file() -> PathBuf {
    theme_state_dir().join("kitty-colors.conf")
}

pub fn theme_gtk_file() -> PathBuf {
    theme_state_dir().join("gtk.css")
}

pub fn theme_thunar_file() -> PathBuf {
    theme_state_dir().join("thunar.css")
}

pub fn theme_btop_file() -> PathBuf {
    theme_state_dir().join("nocturne.theme")
}

pub fn theme_htop_file() -> PathBuf {
    theme_state_dir().join("htoprc")
}

#[derive(Debug, Clone)]
pub struct ThemeState {
    pub profile: String,
    pub mode: String,
    pub resolved: String,
}

impl Default for ThemeState {
    fn default() -> Self {
        Self {
            profile: THEME_DEFAULT_PROFILE.to_string(),
            mode: THEME_DEFAULT_MODE.to_string(),
            resolved: "dark".to_string(),
        }
    }
}

pub fn is_profile(value: &str) -> bool {
    THEME_PROFILES.contains(&value)
}

pub fn is_mode(value: &str) -> bool {
    THEME_MODES.contains(&value)
}

pub fn profile_label(profile: &str) -> Option<&'static str> {
    match profile {
        "nocturne-crimson" => Some("Nocturne Crimson"),
        "nocturne-monochrome" => Some("Nocturne Monochrome"),
        _ => None,
    }
}

pub fn palette_name(profile: &str) -> Option<&'static str> {
    match profile {
        "nocturne-crimson" => Some("NocturneCrimson"),
        "nocturne-monochrome" => Some("NocturneMonochrome"),
        _ => None,
    }
}

pub fn selection_valid(profile: &str, mode: &str, resolved: &str) -> bool {
    is_profile(profile)
        && is_mode(mode)
        && matches!(resolved, "dark" | "light")
        && (mode == "auto" || resolved == mode)
}

pub fn theme_state_dir_safe() -> bool {
    let mut dir = home().to_path_buf();
    for part in [".local", "state", "nocturne", "theme"] {
        dir.push(part);
        if crate::fsutil::symlink_target(&dir).is_some() {
            err(&format!(
                "Theme state path contains a symlink: {}",
                dir.display()
            ));
            return false;
        }
        if lexists(&dir) && !is_dir_nolink(&dir) {
            err(&format!(
                "Theme state path is not a directory: {}",
                dir.display()
            ));
            return false;
        }
    }
    true
}

pub fn time_fallback() -> String {
    let hour = capture("date", &["+%H"])
        .and_then(|(success, stdout, _)| {
            if success {
                String::from_utf8_lossy(&stdout).trim().parse::<u32>().ok()
            } else {
                None
            }
        })
        .unwrap_or(0);
    if (7..19).contains(&hour) {
        "light".to_string()
    } else {
        "dark".to_string()
    }
}

pub struct ThemeRead {
    pub code: i32,
    pub state: ThemeState,
}

pub fn read_state() -> ThemeRead {
    let default = ThemeState::default();
    let file = theme_state_file();
    if !lexists(&file) {
        return ThemeRead {
            code: 1,
            state: default,
        };
    }
    let metadata = fs::symlink_metadata(&file);
    let ok = metadata
        .map(|meta| meta.file_type().is_file())
        .unwrap_or(false)
        && crate::fsutil::is_readable(&file);
    if !ok {
        return ThemeRead {
            code: 2,
            state: default,
        };
    }
    let content = match fs::read_to_string(&file) {
        Ok(content) => content,
        Err(_) => {
            return ThemeRead {
                code: 2,
                state: default,
            }
        }
    };
    let mut profile: Option<String> = None;
    let mut mode: Option<String> = None;
    let mut resolved: Option<String> = None;
    for raw in content.lines() {
        let line = raw.trim_end_matches('\r');
        let (key, value) = match line.split_once('=') {
            Some((key, value)) => (key.trim_end_matches('\r'), value.trim_end_matches('\r')),
            None => (line, ""),
        };
        if key.is_empty() || key.starts_with('#') {
            continue;
        }
        match key {
            "profile" => {
                if profile.is_some() {
                    return ThemeRead {
                        code: 2,
                        state: default,
                    };
                }
                profile = Some(value.to_string());
            }
            "mode" => {
                if mode.is_some() {
                    return ThemeRead {
                        code: 2,
                        state: default,
                    };
                }
                mode = Some(value.to_string());
            }
            "resolved" => {
                if resolved.is_some() {
                    return ThemeRead {
                        code: 2,
                        state: default,
                    };
                }
                resolved = Some(value.to_string());
            }
            _ => {
                return ThemeRead {
                    code: 2,
                    state: default,
                }
            }
        }
    }
    let (Some(profile), Some(mode)) = (profile, mode) else {
        return ThemeRead {
            code: 2,
            state: default,
        };
    };
    if !is_profile(&profile) || !is_mode(&mode) {
        return ThemeRead {
            code: 2,
            state: default,
        };
    }
    let resolved = match resolved.filter(|value| !value.is_empty()) {
        Some(value) => value,
        None if mode == "auto" => time_fallback(),
        None => mode.clone(),
    };
    if !matches!(resolved.as_str(), "dark" | "light") {
        return ThemeRead {
            code: 2,
            state: default,
        };
    }
    if mode != "auto" && resolved != mode {
        return ThemeRead {
            code: 2,
            state: default,
        };
    }
    ThemeRead {
        code: 0,
        state: ThemeState {
            profile,
            mode,
            resolved,
        },
    }
}

fn valid_token_name(name: &str) -> bool {
    let mut bytes = name.bytes();
    match bytes.next() {
        Some(first) if first.is_ascii_lowercase() => {}
        _ => return false,
    }
    bytes.all(|byte| byte.is_ascii_lowercase() || byte.is_ascii_digit() || byte == b'_')
}

fn valid_color(value: &str) -> bool {
    let Some(hex) = value.strip_prefix('#') else {
        return false;
    };
    hex.len() == 6 && hex.bytes().all(|byte| byte.is_ascii_hexdigit())
}

pub fn load_tokens(file: &Path) -> Option<HashMap<String, String>> {
    if !is_file_nolink(file) || !crate::fsutil::is_readable(file) {
        err(&format!("Theme tokens not found: {}", file.display()));
        return None;
    }
    let content = fs::read_to_string(file).ok()?;
    let mut tokens: HashMap<String, String> = HashMap::new();
    for raw in content.lines() {
        let line = raw.trim_end_matches('\r');
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        let Some((key, value)) = line.split_once('=') else {
            err(&format!(
                "Invalid theme token name in {}: {line}",
                file.display()
            ));
            return None;
        };
        let key = key.trim_end_matches('\r');
        let value = value.trim_end_matches('\r');
        if !valid_token_name(key) {
            err(&format!(
                "Invalid theme token name in {}: {key}",
                file.display()
            ));
            return None;
        }
        if !valid_color(value) {
            err(&format!(
                "Invalid color for theme token {key} in {}: {value}",
                file.display()
            ));
            return None;
        }
        if tokens.contains_key(key) {
            err(&format!(
                "Duplicate theme token {key} in {}",
                file.display()
            ));
            return None;
        }
        tokens.insert(key.to_string(), value.to_ascii_uppercase());
    }
    for token in REQUIRED_TOKEN_LIST {
        if !tokens.contains_key(token) {
            err(&format!(
                "Missing theme token {token} in {}",
                file.display()
            ));
            return None;
        }
    }
    Some(tokens)
}

const NIRI_TEMPLATE: &str = r#"// Generated by Nocturne theme: @profile@ (@resolved@).
// Do not edit. Change the theme with ./install.sh theme.
layout {
    focus-ring {
        active-color "@primary@B3"
        inactive-color "@outline_variant@"
        urgent-color "@error@"
    }

    border {
        active-color "@primary@B3"
        inactive-color "@outline_variant@"
        urgent-color "@error@"
    }
}
"#;

const KITTY_TEMPLATE: &str = r#"# Generated by Nocturne theme: @profile@ (@resolved@).
# Do not edit. Change the theme with ./install.sh theme.
background @term_background@
foreground @term_foreground@
cursor @term_cursor@
cursor_text_color @term_cursor_text@
selection_background @term_selection_bg@
selection_foreground @term_selection_fg@
active_border_color @primary@
inactive_border_color @outline_variant@
url_color @tertiary@
active_tab_background @surface_container@
active_tab_foreground @on_surface@
inactive_tab_background @surface@
inactive_tab_foreground @on_surface_variant@
color0 @ansi_black@
color1 @ansi_red@
color2 @ansi_green@
color3 @ansi_yellow@
color4 @ansi_blue@
color5 @ansi_magenta@
color6 @ansi_cyan@
color7 @ansi_white@
color8 @bright_black@
color9 @bright_red@
color10 @bright_green@
color11 @bright_yellow@
color12 @bright_blue@
color13 @bright_magenta@
color14 @bright_cyan@
color15 @bright_white@
"#;

const GTK_TEMPLATE: &str = r#"/* Generated by Nocturne theme: @profile@ (@resolved@). */
/* Do not edit. Change the theme with ./install.sh theme. */
@define-color accent_color @primary@;
@define-color accent_fg_color @on_primary@;
@define-color accent_bg_color @primary@;
@define-color window_bg_color @surface@;
@define-color window_fg_color @on_surface@;
@define-color headerbar_bg_color @surface@;
@define-color headerbar_fg_color @on_surface@;
@define-color popover_bg_color @surface_container@;
@define-color popover_fg_color @on_surface@;
@define-color view_bg_color @surface@;
@define-color view_fg_color @on_surface@;
@define-color card_bg_color @surface_container@;
@define-color card_fg_color @on_surface@;
@define-color sidebar_bg_color @surface@;
@define-color sidebar_fg_color @on_surface@;
@define-color sidebar_border_color @outline_variant@;
@define-color sidebar_backdrop_color @surface@;
@define-color theme_selected_bg_color alpha(@accent_color, 0.18);
@define-color theme_selected_fg_color @on_surface@;
@define-color error_color @error@;
@define-color warning_color @ansi_yellow@;
@define-color success_color @ansi_green@;

@import "thunar.css";
"#;

const THUNAR_TEMPLATE: &str = r#"/* Generated by Nocturne theme: @profile@ (@resolved@). */
/* Do not edit. Change the theme with ./install.sh theme. */
.thunar.background {
    background-color: @surface@;
    color: @on_surface@;
}
.thunar .titlebar,
.thunar headerbar {
    background-color: @surface@;
    color: @on_surface@;
    border: none;
    box-shadow: none;
}
.thunar paned > separator {
    min-width: 2px;
    background: transparent;
    background-image: none;
    box-shadow: none;
}
.thunar .sidebar {
    background-color: @surface@;
    color: @on_surface@;
    border-right: 1px solid @outline_variant@;
}
.thunar .sidebar .view {
    background: transparent;
    color: @on_surface@;
    border-radius: 8px;
    padding: 6px 8px;
}
.thunar .sidebar .view:hover {
    background-color: @hover@;
    color: @on_hover@;
}
.thunar .sidebar .view:selected {
    background-color: alpha(@primary@, 0.18);
    color: @primary@;
}
.thunar .frame.standard-view {
    margin: 8px 12px 0 0;
    padding: 8px;
    border-radius: 12px;
    background-color: @surface_container@;
    border: 1px solid @outline_variant@;
}
.thunar .frame.standard-view .view,
.thunar .frame.standard-view .view * {
    background-color: transparent;
    color: @on_surface@;
}
.thunar .frame.standard-view .view *:selected {
    background-color: alpha(@primary@, 0.18);
    color: @primary@;
}
.thunar .frame.standard-view .view:hover {
    background-color: @hover@;
}
.thunar .rubberband {
    background-color: alpha(@primary@, 0.15);
    border: 1px solid @primary@;
}
.thunar header.top {
    background-color: @surface@;
    padding: 0 8px 0 0;
    margin: 2px 0 -2px -2px;
}
.thunar header.top tabs .reorderable-page {
    background: transparent;
    color: @on_surface_variant@;
}
.thunar header.top tabs .reorderable-page:hover {
    background-color: @hover@;
    color: @on_hover@;
}
.thunar header.top tabs .reorderable-page:checked {
    background-color: alpha(@primary@, 0.16);
    color: @primary@;
}
.thunar .location-button,
.thunar .path-bar-button {
    background-color: @surface_container@;
    color: @on_surface@;
    border: none;
    box-shadow: none;
    margin: 0;
    padding: 6px 8px;
}
.thunar .location-button:hover,
.thunar .path-bar-button:hover {
    background-color: @hover@;
    color: @on_hover@;
}
.thunar .location-button.toggle:checked,
.thunar .path-bar-button.toggle:checked {
    background-color: alpha(@primary@, 0.18);
    color: @primary@;
}
.thunar button.toggle:checked {
    color: @primary@;
}
.thunar .image-button {
    padding: 6px;
    margin: 0 0 0 6px;
}
.thunar button {
    background-image: none;
    box-shadow: none;
    border-radius: 8px;
    background-color: @surface_container@;
    color: @on_surface@;
}
.thunar button:hover {
    background-color: @hover@;
    color: @on_hover@;
}
.thunar entry {
    background-color: @surface_container@;
    color: @on_surface@;
    border: 1px solid @outline_variant@;
    border-radius: 8px;
}
.thunar entry:focus {
    border-color: @primary@;
}
.thunar statusbar {
    background-color: @surface_container@;
    color: @on_surface_variant@;
    border-radius: 10px;
    padding: 8px 10px;
    margin: 10px 5px 10px -8px;
}
.thunar box.vertical .image {
    margin: 12px;
}
"#;

const BTOP_TEMPLATE: &str = r#"# Generated by Nocturne theme: @profile@ (@resolved@).
# Do not edit. Change the theme with ./install.sh theme.
theme[main_bg]="@surface@"
theme[main_fg]="@on_surface@"
theme[title]="@on_surface@"
theme[hi_fg]="@primary@"
theme[selected_bg]="@term_selection_bg@"
theme[selected_fg]="@term_selection_fg@"
theme[inactive_fg]="@ansi_white@"
theme[graph_text]="@on_surface@"
theme[meter_bg]="@surface_container@"
theme[proc_misc]="@ansi_white@"
theme[cpu_box]="@primary@"
theme[mem_box]="@primary@"
theme[net_box]="@primary@"
theme[proc_box]="@primary@"
theme[div_line]="@outline_variant@"
theme[temp_start]="@ansi_green@"
theme[temp_mid]="@ansi_yellow@"
theme[temp_end]="@error@"
theme[cpu_start]="@ansi_red@"
theme[cpu_mid]="@primary@"
theme[cpu_end]="@bright_red@"
theme[free_start]="@ansi_green@"
theme[free_mid]="@bright_green@"
theme[free_end]="@bright_green@"
theme[cached_start]="@ansi_magenta@"
theme[cached_mid]="@bright_magenta@"
theme[cached_end]="@ansi_yellow@"
theme[available_start]="@ansi_yellow@"
theme[available_mid]="@bright_yellow@"
theme[available_end]="@on_surface@"
theme[used_start]="@primary@"
theme[used_mid]="@ansi_red@"
theme[used_end]="@bright_red@"
theme[download_start]="@ansi_green@"
theme[download_mid]="@bright_green@"
theme[download_end]="@ansi_yellow@"
theme[upload_start]="@ansi_magenta@"
theme[upload_mid]="@bright_magenta@"
theme[upload_end]="@primary@"
theme[process_start]="@ansi_yellow@"
theme[process_mid]="@primary@"
theme[process_end]="@ansi_red@"
theme[proc_pause_bg]="@term_selection_bg@"
theme[proc_follow_bg]="@hover@"
theme[proc_banner_bg]="@surface_container@"
theme[proc_banner_fg]="@on_surface@"
theme[followed_bg]="@hover@"
theme[followed_fg]="@on_hover@"
"#;

const HTOP_TEMPLATE: &str = r#"# Generated by Nocturne theme: @profile@ (@resolved@).
# Do not edit. Change the theme with ./install.sh theme.
@layout@
color_scheme=6
color_background=@surface@
color_text=@on_surface@
color_highlight=@primary@
color_selected=@term_selection_bg@
color_cpu_low=@ansi_green@
color_cpu_med=@ansi_yellow@
color_cpu_high=@ansi_red@
color_mem_used=@primary@
color_mem_buffers=@ansi_magenta@
color_mem_cache=@ansi_yellow@
color_mem_available=@ansi_green@
color_process_normal=@on_surface@
color_process_running=@primary@
color_process_sleeping=@ansi_white@
color_process_zombie=@error@
color_process_stopped=@ansi_yellow@
color_header=@ansi_white@
color_border=@outline_variant@
color_separator=@surface_container@
color_function_key=@primary@
color_function_desc=@on_surface@
color_tree_line=@outline_variant@
color_tree_collapsed=@primary@
color_tree_expanded=@ansi_yellow@
color_load_low=@ansi_green@
color_load_med=@ansi_yellow@
color_load_high=@error@
color_priority_high=@error@
color_priority_normal=@on_surface@
color_priority_low=@ansi_white@
color_swap_used=@ansi_magenta@
color_swap_cache=@ansi_yellow@
color_temp_cool=@ansi_green@
color_temp_warm=@ansi_yellow@
color_temp_hot=@error@
"#;

fn substitute(
    template: &str,
    tokens: &HashMap<String, String>,
    profile: &str,
    resolved: &str,
) -> String {
    let mut out = template
        .replace("@profile@", profile)
        .replace("@resolved@", resolved);
    for key in REQUIRED_TOKEN_LIST {
        if let Some(value) = tokens.get(key) {
            out = out.replace(&format!("@{key}@"), value);
        }
    }
    out
}

fn layout_lines(path: &Path) -> Vec<String> {
    if is_file_nolink(path) {
        if let Ok(content) = fs::read_to_string(path) {
            let lines: Vec<String> = content
                .lines()
                .filter(|line| {
                    line.bytes()
                        .next()
                        .map(|byte| byte.is_ascii_lowercase())
                        .unwrap_or(false)
                        && line.contains('=')
                        && line
                            .bytes()
                            .take_while(|byte| {
                                byte.is_ascii_lowercase() || byte.is_ascii_digit() || *byte == b'_'
                            })
                            .count()
                            > 0
                        && !line.starts_with("color_")
                })
                .map(|line| line.to_string())
                .collect();
            if !lines.is_empty() {
                return lines;
            }
        }
    }
    let source = root().join("data/integration/htoprc.layout");
    fs::read_to_string(source)
        .map(|content| {
            content
                .lines()
                .filter(|line| {
                    !line.starts_with("color_")
                        && line
                            .bytes()
                            .next()
                            .map(|byte| byte.is_ascii_lowercase())
                            .unwrap_or(false)
                        && line.contains('=')
                })
                .map(|line| line.to_string())
                .collect()
        })
        .unwrap_or_default()
}

fn render_all(
    dir: &Path,
    profile: &str,
    resolved: &str,
    tokens: &HashMap<String, String>,
) -> std::io::Result<()> {
    let write = |name: &str, content: String| fs::write(dir.join(name), content);
    write(
        "niri-colors.kdl",
        substitute(NIRI_TEMPLATE, tokens, profile, resolved),
    )?;
    write(
        "kitty-colors.conf",
        substitute(KITTY_TEMPLATE, tokens, profile, resolved),
    )?;
    write(
        "gtk.css",
        substitute(GTK_TEMPLATE, tokens, profile, resolved),
    )?;
    write(
        "thunar.css",
        substitute(THUNAR_TEMPLATE, tokens, profile, resolved),
    )?;
    write(
        "nocturne.theme",
        substitute(BTOP_TEMPLATE, tokens, profile, resolved),
    )?;
    let layout = layout_lines(&theme_htop_file()).join("\n");
    let mut htop = substitute(HTOP_TEMPLATE, tokens, profile, resolved);
    htop = htop.replace("@layout@", &layout);
    write("htoprc", htop)?;
    Ok(())
}

fn remove_retired_files() -> bool {
    for file in ["nvim.lua", "vim.vim"] {
        let target = theme_state_dir().join(file);
        if !is_file_nolink(&target) {
            continue;
        }
        let header = first_line(&target).unwrap_or_default();
        if !header.contains("Generated by Nocturne theme:") {
            continue;
        }
        if dry_run() {
            info(&format!(
                "[dry-run] remove retired theme file: {}",
                target.display()
            ));
        } else if fs::remove_file(&target).is_err() {
            err(&format!(
                "Could not remove retired theme file: {}",
                target.display()
            ));
            return false;
        }
    }
    true
}

const THEME_FILES: [&str; 6] = [
    "niri-colors.kdl",
    "kitty-colors.conf",
    "gtk.css",
    "thunar.css",
    "nocturne.theme",
    "htoprc",
];

pub fn write_state_files(profile: &str, mode: &str, resolved: &str) -> bool {
    if !selection_valid(profile, mode, resolved) {
        err(&format!(
            "Invalid theme selection: profile={profile} mode={mode} resolved={resolved}"
        ));
        return false;
    }
    let state_file = theme_state_file();
    let dir = theme_state_dir();
    if dry_run() {
        info(&format!(
            "[dry-run] write {} ({profile}, mode {mode}, resolved {resolved})",
            state_file.display()
        ));
        info(&format!(
            "[dry-run] generate {} theme files under {}",
            THEME_FILES.len(),
            dir.display()
        ));
        let _ = remove_retired_files();
        return true;
    }
    let tokens_path = root().join(format!("data/themes/{profile}/{resolved}.theme"));
    let Some(tokens) = load_tokens(&tokens_path) else {
        return false;
    };
    if !theme_state_dir_safe() {
        return false;
    }
    if fs::create_dir_all(&dir).is_err() || !is_dir_nolink(&dir) {
        return false;
    }
    for file in THEME_FILES.iter().chain(["state"].iter()) {
        if is_dir_nolink(&dir.join(file)) {
            err(&format!(
                "Theme output path is a directory: {}",
                dir.join(file).display()
            ));
            return false;
        }
    }
    let Ok(tmp) = create_temp_dir(&dir, ".render.") else {
        return false;
    };
    let state_content = format!("profile={profile}\nmode={mode}\nresolved={resolved}\n");
    let rendered = render_all(&tmp, profile, resolved, &tokens).is_ok()
        && fs::write(tmp.join("state"), state_content).is_ok();
    if !rendered {
        let _ = remove_path(&tmp);
        return false;
    }
    if command_exists("niri") {
        let validation = capture(
            "niri",
            &[
                "validate".to_string(),
                "-c".to_string(),
                tmp.join("niri-colors.kdl").to_string_lossy().into_owned(),
            ],
        );
        match validation {
            Some((true, _, _)) => {}
            Some((false, stdout, stderr)) => {
                err("Generated Niri colors failed validation:");
                eprint!(
                    "{}{}",
                    String::from_utf8_lossy(&stdout),
                    String::from_utf8_lossy(&stderr)
                );
                let _ = remove_path(&tmp);
                return false;
            }
            None => {
                err("Generated Niri colors failed validation:");
                let _ = remove_path(&tmp);
                return false;
            }
        }
    }
    for file in THEME_FILES.iter().chain(["state"].iter()) {
        if chmod(&tmp.join(file), 0o644).is_err() {
            let _ = remove_path(&tmp);
            return false;
        }
    }
    for file in THEME_FILES {
        if fs::rename(tmp.join(file), dir.join(file)).is_err() {
            let _ = remove_path(&tmp);
            return false;
        }
    }
    if fs::rename(tmp.join("state"), &state_file).is_err() {
        let _ = remove_path(&tmp);
        return false;
    }
    let _ = remove_path(&tmp);
    remove_retired_files()
}

fn noctalia_msg(args: &[String]) -> Option<String> {
    let mut command_args = Vec::with_capacity(args.len() + 1);
    command_args.push("msg".to_string());
    command_args.extend(args.iter().cloned());
    let (success, stdout, stderr) = capture("noctalia", &command_args)?;
    if !success {
        return None;
    }
    let combined = format!(
        "{}{}",
        String::from_utf8_lossy(&stdout),
        String::from_utf8_lossy(&stderr)
    );
    if combined.lines().any(|line| line.starts_with("error:")) {
        return None;
    }
    Some(combined)
}

pub fn noctalia_reachable() -> bool {
    command_exists("noctalia")
        && capture(
            "noctalia",
            &["msg".to_string(), "color-scheme-get".to_string()],
        )
        .map(|(success, _, _)| success)
        .unwrap_or(false)
}

fn noctalia_apply(profile: &str, mode: &str) -> Result<Option<String>, ()> {
    let Some(palette) = palette_name(profile) else {
        return Err(());
    };
    noctalia_msg(&["color-scheme-set".into(), "custom".into(), palette.into()]).ok_or(())?;
    noctalia_msg(&["theme-mode-set".into(), mode.into()]).ok_or(())?;
    if mode == "auto" {
        let output = noctalia_msg(&["theme-mode-get".into()]).ok_or(())?;
        let cleaned: String = output
            .chars()
            .filter(|ch| *ch != '\n' && *ch != '\r')
            .collect();
        if cleaned == "dark" || cleaned == "light" {
            return Ok(Some(cleaned));
        }
    }
    Ok(None)
}

pub fn theme_apply(profile: &str, mode: &str) -> bool {
    let mut noctalia_reachable_flag = false;
    let mut noctalia_synced = false;

    let resolved = if mode == "auto" {
        if dry_run() {
            let read = read_state();
            if read.code == 0 && read.state.mode == "auto" && read.state.profile == profile {
                read.state.resolved
            } else {
                time_fallback()
            }
        } else if noctalia_reachable() {
            noctalia_reachable_flag = true;
            match noctalia_apply(profile, "auto") {
                Ok(Some(value)) => {
                    noctalia_synced = true;
                    value
                }
                _ => {
                    let fallback = time_fallback();
                    warn(&format!(
                        "Noctalia did not resolve auto mode; using the local fallback ({fallback}) for generated theme files."
                    ));
                    fallback
                }
            }
        } else {
            let fallback = time_fallback();
            warn(&format!(
                "Noctalia is not running; auto uses the local fallback ({fallback}) for generated theme files."
            ));
            fallback
        }
    } else {
        mode.to_string()
    };

    if !write_state_files(profile, mode, &resolved) {
        err(&format!(
            "Could not write theme files under {}.",
            theme_state_dir().display()
        ));
        return false;
    }
    if !crate::gtk::gtk_theme_install(&theme_gtk_file(), &theme_thunar_file()) {
        err("Could not install GTK and Thunar theme files.");
        return false;
    }

    if dry_run() {
        let palette = palette_name(profile).unwrap_or("unknown");
        info(&format!(
            "[dry-run] apply palette {palette} and mode {mode} to Noctalia if running"
        ));
        info(&format!(
            "[dry-run] theme would be set to {profile} ({mode}, resolved {resolved})"
        ));
        return true;
    }

    if mode != "auto" && noctalia_reachable() {
        noctalia_reachable_flag = true;
        if noctalia_apply(profile, mode).is_ok() {
            noctalia_synced = true;
        } else {
            warn("Could not update the Noctalia runtime palette. Check that the palette files are installed and rerun.");
        }
    }

    ok(&format!(
        "Theme set to {profile} ({mode}, resolved {resolved})."
    ));
    if noctalia_synced {
        ok(&format!(
            "Noctalia palette updated: {}, mode {mode}.",
            palette_name(profile).unwrap_or("unknown")
        ));
    } else if noctalia_reachable_flag {
        warn("Noctalia runtime was not updated; generated theme files are ready.");
    } else {
        warn("Noctalia is not running; only generated theme files were updated. Rerun this command inside the session to update Noctalia.");
    }
    if mode == "auto" {
        info(&format!(
            "Auto mode: Noctalia follows its day/night schedule. Generated theme files use the resolved {resolved} palette; rerun ./install.sh theme mode auto after a schedule change to refresh them."
        ));
    }
    true
}

pub fn theme_prepare_for_setup() -> bool {
    section("Theme");
    info(&format!(
        "Resetting theme to default {THEME_DEFAULT_PROFILE} ({THEME_DEFAULT_MODE})."
    ));
    if !write_state_files(THEME_DEFAULT_PROFILE, THEME_DEFAULT_MODE, "dark") {
        err(&format!(
            "Could not write theme files under {}.",
            theme_state_dir().display()
        ));
        return false;
    }
    if !crate::gtk::gtk_theme_install(&theme_gtk_file(), &theme_thunar_file()) {
        err("Could not install GTK and Thunar theme files.");
        return false;
    }
    if dry_run() {
        return true;
    }
    ok(&format!(
        "Theme files ready: {THEME_DEFAULT_PROFILE} ({THEME_DEFAULT_MODE}, resolved dark)."
    ));
    true
}

pub fn theme_sync_noctalia_after_setup() {
    if dry_run() {
        return;
    }
    let read = read_state();
    if read.code != 0 {
        return;
    }
    let ThemeState {
        profile,
        mode,
        resolved,
    } = read.state;
    if !noctalia_reachable() {
        if profile != THEME_DEFAULT_PROFILE || mode != THEME_DEFAULT_MODE {
            warn(&format!(
                "Noctalia is not running; saved theme {profile} ({mode}) could not be applied to it. Rerun ./install.sh theme set {profile} {mode} inside the session."
            ));
        }
        return;
    }
    let applied = match noctalia_apply(&profile, &mode) {
        Ok(value) => value,
        Err(()) => {
            warn(&format!(
                "Noctalia runtime theme could not be updated. Check that the palette files are installed, then rerun ./install.sh theme set {profile} {mode}."
            ));
            return;
        }
    };
    if mode == "auto" {
        if let Some(new_resolved) = applied.filter(|value| *value != resolved) {
            if write_state_files(&profile, &mode, &new_resolved) {
                if crate::gtk::gtk_theme_install(&theme_gtk_file(), &theme_thunar_file()) {
                    ok(&format!(
                        "Auto mode resolved to {new_resolved}; generated colors refreshed."
                    ));
                } else {
                    warn(&format!(
                        "Could not refresh GTK and Thunar theme files for resolved auto mode {new_resolved}."
                    ));
                }
            } else {
                warn(&format!(
                    "Could not refresh generated colors for resolved auto mode {new_resolved}."
                ));
            }
        }
    }
    ok(&format!(
        "Noctalia theme applied: {}, mode {mode}.",
        palette_name(&profile).unwrap_or("unknown")
    ));
}

pub fn gtk_theme_remove() {
    crate::gtk::gtk_theme_remove();
}
