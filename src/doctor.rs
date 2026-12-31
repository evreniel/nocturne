use crate::backup::snapshots_sorted;
use crate::fsutil::{files_equal, is_file_nolink, lexists};
use crate::managed::{
    managed_paths, managed_source_for, print_conflict_summary, scan_setup_conflicts,
};
use crate::output::{info, ok, section, warn};
use crate::packages::{
    aur_helper_installed, collect_missing, fonts_available, is_arch, package_satisfied, PackageSet,
};
use crate::paths::{home, retention};
use crate::process::{capture, command_exists, current_uid, privilege_command};
use crate::shell::{default_shell_current, default_shell_report, default_shell_target};
use crate::theme::read_state;
use std::env;
use std::os::unix::fs::FileTypeExt;
use std::path::PathBuf;

const PACKAGE_COMMANDS: [&str; 11] = [
    "niri",
    "noctalia",
    "fastfetch",
    "kitty",
    "fish",
    "starship",
    "swaylock",
    "uwsm",
    "xwayland-satellite",
    "playerctl",
    "wpctl",
];

fn doctor_package_counts() {
    let set = PackageSet::load();
    let mut installed = 0usize;
    let mut total = 0usize;
    for pkg in set.official().into_iter().chain(set.aur()) {
        total += 1;
        if package_satisfied(&pkg) {
            installed += 1;
        }
    }
    info(&format!(
        "Required packages satisfied: {installed} of {total}"
    ));
    for helper in ["paru", "yay"] {
        if aur_helper_installed(helper) {
            ok(&format!("AUR helper: {helper}"));
        } else {
            info(&format!("AUR helper: {helper} not installed"));
        }
    }
}

fn doctor_packages() {
    section("Packages");
    let set = PackageSet::load();
    if is_arch() {
        for pkg in set.core() {
            if package_satisfied(&pkg) {
                ok(&format!("package {pkg}"));
            } else {
                info(&format!("missing package {pkg}"));
            }
        }
        if fonts_available() || package_satisfied("noto-fonts") {
            ok("fonts available");
        } else {
            info("missing package noto-fonts (no fonts detected)");
        }
        let missing = collect_missing(&set);
        if missing.all.is_empty() {
            ok("All required packages are installed.");
        } else {
            info(&format!("setup would install: {}", missing.all.join(" ")));
            if privilege_command().is_none() {
                warn("Neither sudo nor doas is available.");
            }
        }
        doctor_package_counts();
    } else {
        info("pacman not found; automatic package installation is disabled on this distribution.");
        for command in PACKAGE_COMMANDS {
            if command_exists(command) {
                ok(&format!("command {command}"));
            } else {
                info(&format!("missing command {command}"));
            }
        }
        if !fonts_available() {
            info("no fonts detected; install a font package such as noto-fonts");
        }
        doctor_package_counts();
    }
}

fn doctor_services() {
    section("Audio Services");
    let runtime = env::var("XDG_RUNTIME_DIR")
        .ok()
        .filter(|value| !value.is_empty())
        .unwrap_or_else(|| format!("/run/user/{}", current_uid()));
    let socket = PathBuf::from(&runtime).join("pipewire-0");
    match std::fs::metadata(&socket) {
        Ok(meta) if meta.file_type().is_socket() => {
            ok(&format!("PipeWire socket: {}", socket.display()));
        }
        _ => info(&format!("PipeWire socket not found: {}", socket.display())),
    }
    if command_exists("pgrep") {
        for proc in ["pipewire", "pipewire-pulse", "wireplumber"] {
            let running = capture("pgrep", &["-x", proc])
                .map(|(success, _, _)| success)
                .unwrap_or(false);
            if running {
                ok(&format!("{proc} running"));
            } else {
                info(&format!("{proc} not running"));
            }
        }
    } else {
        info("pgrep not available; cannot inspect audio processes.");
    }
}

fn doctor_dotfiles() {
    section("Dotfiles");
    if let Ok(xdg) = env::var("XDG_CONFIG_HOME") {
        if !xdg.is_empty() {
            let trimmed = xdg.strip_suffix('/').unwrap_or(&xdg);
            let expected = format!("{}/.config", home().display());
            if trimmed != expected {
                warn(&format!(
                    "XDG_CONFIG_HOME is set to {trimmed}; Nocturne supports {expected} only."
                ));
                return;
            }
        }
    }
    scan_setup_conflicts();
    let paths = managed_paths();
    for rel in &paths.rels {
        let target = home().join(rel);
        let Some(source) = managed_source_for(rel) else {
            continue;
        };
        if is_file_nolink(&target) && files_equal(&target, source) {
            ok(&format!("installed {rel}"));
        } else if lexists(&target) {
            info(&format!("not installed by this checkout: {rel}"));
        } else {
            info(&format!("not installed: {rel}"));
        }
    }
    if crate::backup::pending_count() > 0 {
        info("Conflicts found (setup would back them up):");
        print_conflict_summary();
    } else {
        ok("No conflicting paths.");
    }
    let snapshots = snapshots_sorted();
    if let Some(latest) = snapshots.last() {
        info(&format!(
            "Backups: {} snapshot(s), latest {}",
            snapshots.len(),
            latest.display()
        ));
    } else {
        info("No backups yet.");
    }
    info(&format!("Backup retention: {} snapshot(s)", retention()));
}

fn doctor_theme_show() {
    crate::theme_cli::theme_show();
}

pub fn doctor_command() {
    doctor_packages();
    doctor_dotfiles();
    doctor_services();
    doctor_theme_show();
    default_shell_report();
    let _ = (read_state, default_shell_current, default_shell_target);
}
