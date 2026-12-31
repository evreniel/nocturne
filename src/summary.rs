use crate::backup::snapshot_dir;
use crate::harness::skills_all;
use crate::managed::DOTFILES_PACKAGES;
use crate::output::{info, section, warnings};
use crate::packages::{aur_helper_installed, aur_resolve_helper, PackageSet};
use crate::paths::{backup_root, home, retention};
use crate::shell::{default_shell_current, default_shell_target};
use crate::spicetify::noframe_lib;
use crate::theme::read_state;
use crate::wallpaper::{wallpaper_focus_bin, wallpaper_path, wallpaper_video_path};

pub fn print_setup_summary() {
    section("Summary");
    let set = PackageSet::load();
    info(&format!(
        "Official packages: {} required",
        set.official().len()
    ));
    info(&format!("AUR packages: {}", set.aur().join(" ")));
    let helper = aur_resolve_helper();
    let helper_state = if aur_helper_installed(&helper) {
        "installed"
    } else {
        "not installed; installed automatically when needed"
    };
    info(&format!("AUR helper: {helper} ({helper_state})"));
    info(&format!(
        "Dotfile components: {}",
        DOTFILES_PACKAGES.join(" ")
    ));
    if let Some(snapshot) = snapshot_dir() {
        info(&format!("Backup path: {}", snapshot.display()));
    } else {
        info(&format!(
            "Backup path: no new snapshot this run ({})",
            backup_root().display()
        ));
    }
    info(&format!("Backup retention: {} snapshot(s)", retention()));
    let read = read_state();
    let mut theme_summary = format!(
        "{} ({}, resolved {})",
        read.state.profile, read.state.mode, read.state.resolved
    );
    if read.code == 1 {
        theme_summary.push_str(" [default]");
    }
    info(&format!("Theme: {theme_summary}"));
    info(&format!("Wallpaper: {}", wallpaper_path().display()));
    info(&format!(
        "Animated wallpaper: {}",
        wallpaper_video_path().display()
    ));
    info(&format!(
        "Wallpaper focus daemon: {}",
        wallpaper_focus_bin().display()
    ));
    let current_shell = default_shell_current().unwrap_or_else(|| "unknown".into());
    let target_shell = default_shell_target()
        .map(|value| value.to_string_lossy().into_owned())
        .unwrap_or_else(|| "missing".into());
    info(&format!(
        "Login shell: {current_shell} (fish: {target_shell})"
    ));
    info("Harness: OpenCode, Caveman, RTK, Ponytail");
    info(&format!("Harness skills: {} required", skills_all().len()));
    info("Spicetify extensions: adblock.js spicy-lyrics.mjs");
    info("Spicetify theme: Nocturne");
    info(&format!(
        "Spotify no-titlebar shim: {}",
        noframe_lib().display()
    ));
    info(&format!(
        "CLI wrapper: {}/.local/bin/nocturne",
        home().display()
    ));
    let count = warnings();
    if count > 0 {
        info(&format!("Warnings: {count} (see messages above)"));
    } else {
        info("Warnings: none");
    }
    info("Next steps:");
    info("  Start a new Fish session to pick up ~/.local/bin.");
    info("  Run: nocturne doctor");
    info("  Switch theme later with: nocturne theme set <profile> <mode>");
}
