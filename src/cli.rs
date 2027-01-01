use crate::output::{die, info, section, warn};
use crate::packages::{ensure_multilib, setup_aur, setup_packages};
use crate::paths::{
    check_xdg_config_home, init_runtime, retention, retention_apply_defaults, retention_set,
    skip_packages,
};
use crate::process::{command_exists, current_uid};
use crate::profiles::{profile_command, profile_load, profile_save};
use crate::theme::{theme_prepare_for_setup, theme_sync_noctalia_after_setup};
use crate::theme_cli::theme_command;
use crate::wallpaper::{
    noctalia_clear_state_overrides, wallpaper_focus_setup, wallpaper_install,
    wallpaper_mpvpaper_assign, wallpaper_sync_noctalia_after_setup, wallpaper_video_install,
};
use std::env;
use std::process::exit;

pub const USAGE: &str = r#"Usage: ./install.sh [command] [options]
       nocturne [command] [options]

Commands:
  setup              Install fixed packages, copy configs, generate theme, install CLI (default)
  doctor             Report package, config, theme, service, and backup status
  restore [snapshot] Restore a backup snapshot (default: latest)
  uninstall          Remove Nocturne managed files and legacy links
  theme [command]    Show, preview, or switch the Nocturne theme
  update             Pull fast-forward updates and reapply configs idempotently
  profile [command]  List, show, or delete saved install profiles
  prune [keep]       Rotate backup snapshots, keeping the latest N (default 10)
  help               Show this help

Setup options:
  --dry-run                 Print planned changes without applying them
  --skip-packages           Only set up dotfiles, CLI, and theme
  --profile <name>          Load backup retention from ~/.config/nocturne/install.conf
  --save-profile <name>     Save backup retention as an install profile
  --backup-retention <n>    Keep the latest n backup snapshots (default: 10)
  -h, --help                Show this help

Theme commands:
  ./install.sh theme [show]
  ./install.sh theme list
  ./install.sh theme preview [profile] [mode]
  ./install.sh theme set <profile> [mode]
  ./install.sh theme mode <dark|light|auto>

Examples:
  ./install.sh
  ./install.sh --dry-run
  ./install.sh --backup-retention 20
  ./install.sh --profile workstation
  ./install.sh update
  ./install.sh restore
  ./install.sh theme set nocturne-crimson light
"#;

pub fn usage() {
    print!("{USAGE}");
}

#[derive(Debug, Default)]
struct Parsed {
    command: String,
    args: Vec<String>,
    profile: Option<String>,
    save_profile: Option<String>,
    retention: Option<String>,
    dry_run: bool,
    skip_packages: bool,
}

fn env_flag(name: &str) -> bool {
    match env::var(name) {
        Ok(value) if !value.is_empty() => match value.as_str() {
            "0" => false,
            "1" => true,
            other => die(&format!("{name} must be 0 or 1: {other}")),
        },
        _ => false,
    }
}

fn parse_args(args: &[String]) -> Parsed {
    let mut parsed = Parsed {
        command: String::new(),
        args: Vec::new(),
        ..Default::default()
    };
    let mut positional: Vec<String> = Vec::new();
    let mut index = 0;
    while index < args.len() {
        let arg = &args[index];
        match arg.as_str() {
            "-h" | "--help" => {
                usage();
                exit(0);
            }
            "--dry-run" => {
                parsed.dry_run = true;
                index += 1;
            }
            "--skip-packages" => {
                parsed.skip_packages = true;
                index += 1;
            }
            "--profile" | "--save-profile" | "--backup-retention" => {
                if index + 1 >= args.len() {
                    die(&format!("{arg} requires a value."));
                }
                let value = args[index + 1].clone();
                match arg.as_str() {
                    "--profile" => parsed.profile = Some(value),
                    "--save-profile" => parsed.save_profile = Some(value),
                    "--backup-retention" => parsed.retention = Some(value),
                    _ => {}
                }
                index += 2;
            }
            "--" => {
                positional.extend(args[index + 1..].iter().cloned());
                break;
            }
            other if other.starts_with('-') => die(&format!("unknown option: {other}")),
            _ => {
                positional.push(arg.clone());
                index += 1;
            }
        }
    }
    if let Some((first, rest)) = positional.split_first() {
        parsed.command = first.clone();
        parsed.args = rest.to_vec();
    } else {
        parsed.command = "setup".into();
    }
    parsed
}

fn require_no_args(args: &[String]) {
    if let Some(first) = args.first() {
        die(&format!("unexpected argument: {first}"));
    }
}

fn setup_apply_options(parsed: &Parsed) {
    if let Some(profile) = &parsed.profile {
        profile_load(profile);
    }
    if let Some(value) = &parsed.retention {
        retention_set(value);
    }
    if let Some(name) = &parsed.save_profile {
        if !profile_save(name) {
            die(&format!("Could not save install profile {name}."));
        }
    }
}

fn cmd_setup(parsed: &Parsed) {
    if current_uid() == 0 {
        die("Do not run setup as root. Run it as your user; sudo is used only for packages.");
    }
    check_xdg_config_home();
    retention_apply_defaults();
    if !ensure_multilib() {
        die("Multilib configuration failed. No dotfiles or user configuration were changed.");
    }
    setup_apply_options(parsed);

    setup_packages();
    if !skip_packages() && !setup_aur() {
        exit(1);
    }
    crate::hardware::setup_legacy_nvidia_aur();
    crate::managed::setup_dotfiles();
    if !wallpaper_focus_setup() {
        die(&format!(
            "Wallpaper focus daemon build failed. Dotfiles are installed, but {} could not be built.",
            crate::wallpaper::wallpaper_focus_bin().display()
        ));
    }
    if !crate::harness::setup_harness() {
        die("Harness setup failed. Dotfiles are installed, but OpenCode, Caveman, RTK, Ponytail, or mandatory skills could not be configured.");
    }
    if !crate::spicetify::setup_spicetify() {
        die("Spicetify setup failed. Dotfiles and harness are installed, but extensions, the Nocturne theme, or Spotify titlebar removal could not be configured.");
    }
    if !theme_prepare_for_setup() {
        die("Theme setup failed. Dotfiles are installed, but generated theme files could not be written.");
    }
    theme_sync_noctalia_after_setup();
    if !wallpaper_install() {
        die(&format!(
            "Default wallpaper installation failed. Dotfiles and theme are installed, but {} could not be written.",
            crate::wallpaper::wallpaper_path().display()
        ));
    }
    if !wallpaper_video_install() {
        die(&format!(
            "Animated wallpaper installation failed. Dotfiles and theme are installed, but {} could not be written.",
            crate::wallpaper::wallpaper_video_path().display()
        ));
    }
    wallpaper_sync_noctalia_after_setup();
    if !noctalia_clear_state_overrides() {
        warn("Saved Noctalia overrides could not be cleared; shipped config still applies to fresh sessions.");
    }
    if !wallpaper_mpvpaper_assign() {
        die(&format!(
            "Animated wallpaper assignment failed. Wallpapers are installed, but {}/assignments.json could not be written.",
            crate::wallpaper::wallpaper_mpvpaper_state().display()
        ));
    }
    if command_exists("sddm") {
        if !crate::sddm::sddm_setup() {
            die("SDDM setup failed. Dotfiles, theme, and wallpaper are installed, but the SDDM theme or service could not be applied.");
        }
    } else {
        section("Display Manager");
        info("SDDM not installed; skipping SDDM theme setup.");
    }
    crate::shell::default_shell_apply();
    crate::network::setup_networkmanager();
    crate::summary::print_setup_summary();
    let _ = retention();
}

fn dispatch(parsed: &Parsed) {
    let command = parsed.command.as_str();
    let args = &parsed.args;
    if command == "help" {
        require_no_args(args);
        usage();
        return;
    }
    if command != "setup" && skip_packages() {
        die("--skip-packages only applies to setup");
    }
    match command {
        "setup" => {
            require_no_args(args);
            cmd_setup(parsed);
        }
        "doctor" => {
            require_no_args(args);
            retention_apply_defaults();
            crate::doctor::doctor_command();
        }
        "restore" => {
            if args.len() > 1 {
                die("restore takes at most one snapshot.");
            }
            if current_uid() == 0 {
                die("Do not run restore as root. Run it as your user.");
            }
            retention_apply_defaults();
            if !crate::restore::restore_dotfiles(args.first().map(String::as_str)) {
                exit(1);
            }
        }
        "uninstall" => {
            require_no_args(args);
            if current_uid() == 0 {
                die("Do not run uninstall as root. Run it as your user.");
            }
            crate::managed::uninstall_dotfiles();
        }
        "theme" => theme_command(args),
        "update" => {
            require_no_args(args);
            crate::update::update_command();
        }
        "profile" => {
            if !profile_command(args) {
                exit(1);
            }
        }
        "prune" => {
            retention_apply_defaults();
            if args.len() > 1 {
                die("Usage: ./install.sh prune [keep]");
            }
            if !crate::backup::prune_command(args.first().map(String::as_str)) {
                exit(1);
            }
        }
        other => die(&format!("unknown command: {other}")),
    }
}

pub fn run() {
    let dry_run = env_flag("DRY_RUN");
    let skip_packages_flag = env_flag("SKIP_PACKAGES");
    let args: Vec<String> = env::args().skip(1).collect();
    let parsed = parse_args(&args);
    init_runtime(
        dry_run || parsed.dry_run,
        skip_packages_flag || parsed.skip_packages,
        10,
    );
    dispatch(&parsed);
}
