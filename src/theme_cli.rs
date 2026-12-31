use crate::output::{die, info, section, warn};
use crate::paths::root;
use crate::process::{capture_stdout, command_exists, current_uid};
use crate::theme::*;
use std::collections::HashMap;

const USAGE: &str = r#"Usage: ./install.sh theme [command]

Commands:
  show                         Show the saved theme and generated files (default)
  list                         List available profiles and modes
  preview [profile] [mode]     Print 24-bit swatches for a profile and mode
  set <profile> [mode]         Apply a profile and optional mode (default: current or dark)
  mode <dark|light|auto>       Change the mode of the current profile
  help                         Show this help

Profiles:
  nocturne-crimson             Ink, ivory, cool grey, crimson, and shark teal (default)
  nocturne-monochrome          Neutral greys with no chromatic accent

Examples:
  ./install.sh theme
  ./install.sh theme list
  ./install.sh theme preview nocturne-crimson dark
  ./install.sh theme set nocturne-crimson light
  ./install.sh theme set nocturne-crimson auto
  ./install.sh theme set nocturne-monochrome dark
  ./install.sh theme mode dark
"#;

pub fn usage() {
    print!("{USAGE}");
}

const INTERFACE_KEYS: [&str; 16] = [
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

const TERMINAL_KEYS: [&str; 22] = [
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

fn print_swatch(key: &str, tokens: &HashMap<String, String>) {
    let label = key.replace('_', " ");
    let value = tokens.get(key).cloned().unwrap_or_default();
    let no_color = std::env::var("NO_COLOR")
        .map(|value| !value.is_empty())
        .unwrap_or(false);
    if no_color {
        println!("  {:<22} {}", label, value);
        return;
    }
    let hex = value.trim_start_matches('#');
    let r = u8::from_str_radix(&hex[0..2], 16).unwrap_or(0);
    let g = u8::from_str_radix(&hex[2..4], 16).unwrap_or(0);
    let b = u8::from_str_radix(&hex[4..6], 16).unwrap_or(0);
    println!(
        "  {:<22} {}  \x1b[48;2;{};{};{}m      \x1b[0m",
        label, value, r, g, b
    );
}

fn preview_section(title: &str, keys: &[&str], tokens: &HashMap<String, String>) {
    info(title);
    for key in keys {
        print_swatch(key, tokens);
    }
}

pub fn theme_show() {
    section("Theme");
    let read = read_state();
    let state = &read.state;
    let palette = palette_name(&state.profile).unwrap_or("unknown");
    if read.code == 1 {
        info(&format!(
            "No saved theme state. Defaults: {} ({}).",
            state.profile, state.mode
        ));
    } else if read.code == 2 {
        warn(&format!(
            "Theme state is invalid: {}. Defaults would be used.",
            theme_state_file().display()
        ));
    }
    info(&format!(
        "Profile: {} ({})",
        state.profile,
        profile_label(&state.profile).unwrap_or("unknown")
    ));
    if state.mode == "auto" {
        info(&format!("Mode: auto (resolved {})", state.resolved));
    } else {
        info(&format!("Mode: {}", state.mode));
    }
    info(&format!("Noctalia palette: {palette}"));
    let state_file = theme_state_file();
    if crate::fsutil::is_file_nolink(&state_file) {
        info(&format!("State: {}", state_file.display()));
    } else {
        info(&format!("State: not generated ({})", state_file.display()));
    }
    let entries = [
        ("Niri colors", theme_niri_file()),
        ("Kitty colors", theme_kitty_file()),
        ("GTK styles", theme_gtk_file()),
        ("Thunar styles", theme_thunar_file()),
        ("btop theme", theme_btop_file()),
        ("htop config", theme_htop_file()),
    ];
    for (label, file) in entries {
        if crate::fsutil::is_file_nolink(&file) {
            info(&format!("{label}: {}", file.display()));
        } else {
            info(&format!("{label}: not generated ({})", file.display()));
        }
    }
    if command_exists("noctalia") {
        if let Some(scheme) = capture_stdout("noctalia", &["msg", "color-scheme-get"]) {
            let trimmed = scheme.trim_end_matches(['\n', '\r']);
            if trimmed.is_empty() {
                info("Noctalia runtime: reachable");
            } else {
                info(&format!("Noctalia runtime: {trimmed}"));
            }
        } else {
            info("Noctalia runtime: not reachable");
        }
    } else {
        info("Noctalia runtime: noctalia command not found");
    }
}

pub fn theme_list() {
    section("Theme Profiles");
    info("nocturne-crimson     Ink, ivory, cool grey, crimson, and shark teal (default)");
    info("nocturne-monochrome  Neutral greys with no chromatic accent");
    info("Modes: dark, light, auto");
}

pub fn theme_preview(args: &[String]) -> bool {
    let profile_arg = args.first().map(String::as_str).unwrap_or("");
    let mode_arg = args.get(1).map(String::as_str).unwrap_or("");
    if !profile_arg.is_empty() && !is_profile(profile_arg) {
        die(&format!(
            "Unknown theme profile: {profile_arg}. Available: {}",
            THEME_PROFILES.join(" ")
        ));
    }
    if !mode_arg.is_empty() && !is_mode(mode_arg) {
        die(&format!(
            "Unknown theme mode: {mode_arg}. Use dark, light, or auto."
        ));
    }
    let read = read_state();
    let profile = if profile_arg.is_empty() {
        read.state.profile.clone()
    } else {
        profile_arg.to_string()
    };
    let mode = if mode_arg.is_empty() {
        read.state.mode.clone()
    } else {
        mode_arg.to_string()
    };
    let resolved = if mode == "auto" {
        if read.code == 0 && read.state.mode == "auto" {
            read.state.resolved.clone()
        } else {
            time_fallback()
        }
    } else {
        mode
    };
    let token_file = root().join(format!("data/themes/{profile}/{resolved}.theme"));
    let Some(tokens) = load_tokens(&token_file) else {
        return false;
    };
    section("Theme Preview");
    info(&format!(
        "{} ({profile}, resolved {resolved})",
        profile_label(&profile).unwrap_or("unknown")
    ));
    preview_section("Interface", &INTERFACE_KEYS, &tokens);
    preview_section("Terminal", &TERMINAL_KEYS, &tokens);
    true
}

fn theme_command_set(args: &[String]) {
    let profile = &args[0];
    let mode_arg = args.get(1).map(String::as_str);
    if !is_profile(profile) {
        die(&format!(
            "Unknown theme profile: {profile}. Available: {}",
            THEME_PROFILES.join(" ")
        ));
    }
    if let Some(mode) = mode_arg {
        if !is_mode(mode) {
            die(&format!(
                "Unknown theme mode: {mode}. Use dark, light, or auto."
            ));
        }
    }
    if current_uid() == 0 {
        die("Do not run theme changes as root. Run as your user.");
    }
    let read = read_state();
    let mode = match mode_arg {
        Some(value) => value.to_string(),
        None if read.code == 0 => read.state.mode,
        None => THEME_DEFAULT_MODE.to_string(),
    };
    if !theme_apply(profile, &mode) {
        std::process::exit(1);
    }
}

fn theme_command_mode(mode: &str) {
    if !is_mode(mode) {
        die(&format!(
            "Unknown theme mode: {mode}. Use dark, light, or auto."
        ));
    }
    if current_uid() == 0 {
        die("Do not run theme changes as root. Run as your user.");
    }
    let read = read_state();
    let profile = read.state.profile;
    if read.code == 2 {
        warn(&format!(
            "Ignoring invalid theme state; using default profile {profile}."
        ));
    }
    if !theme_apply(&profile, mode) {
        std::process::exit(1);
    }
}

pub fn theme_command(args: &[String]) {
    let sub = args.first().map(String::as_str).unwrap_or("show");
    let rest = if args.is_empty() { args } else { &args[1..] };
    match sub {
        "show" => {
            if !rest.is_empty() {
                die("theme show takes no arguments.");
            }
            theme_show();
        }
        "list" => {
            if !rest.is_empty() {
                die("theme list takes no arguments.");
            }
            theme_list();
        }
        "preview" => {
            if rest.len() > 2 {
                die("Usage: ./install.sh theme preview [profile] [mode]");
            }
            if !theme_preview(rest) {
                std::process::exit(1);
            }
        }
        "set" => {
            if rest.is_empty() || rest.len() > 2 {
                die("Usage: ./install.sh theme set <profile> [mode]");
            }
            theme_command_set(rest);
        }
        "mode" => {
            if rest.len() != 1 {
                die("Usage: ./install.sh theme mode <dark|light|auto>");
            }
            theme_command_mode(&rest[0]);
        }
        "help" | "-h" | "--help" => usage(),
        other => die(&format!(
            "Unknown theme command: {other}. Run ./install.sh theme help."
        )),
    }
}
