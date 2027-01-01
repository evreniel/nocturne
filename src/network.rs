use crate::output::{info, ok, section, warn};
use crate::packages::package_satisfied;
use crate::paths::{dry_run, skip_packages};
use crate::process::{
    capture_stdout_lossy, command_exists, dry_run_command, privilege_command, run_inherit,
};

pub const SERVICE: &str = "NetworkManager.service";
pub const CONFLICTS: [&str; 5] = [
    "systemd-networkd.service",
    "iwd.service",
    "dhcpcd.service",
    "wpa_supplicant.service",
    "connman.service",
];

pub struct NetworkStatus {
    pub enabled: bool,
    pub conflicts: Vec<String>,
}

pub fn unit_enabled(unit: &str) -> bool {
    if !command_exists("systemctl") {
        return false;
    }
    let Some((_, stdout, _)) = capture_stdout_lossy("systemctl", &["is-enabled", unit]) else {
        return false;
    };
    stdout
        .lines()
        .any(|line| matches!(line.trim(), "enabled" | "enabled-runtime"))
}

pub fn status() -> NetworkStatus {
    NetworkStatus {
        enabled: unit_enabled(SERVICE),
        conflicts: CONFLICTS
            .iter()
            .filter(|unit| unit_enabled(unit))
            .map(|unit| (*unit).to_string())
            .collect(),
    }
}

pub fn status_line(status: &NetworkStatus) -> String {
    let state = if status.enabled {
        "enabled"
    } else {
        "not enabled"
    };
    if status.conflicts.is_empty() {
        format!("{state} ({SERVICE})")
    } else {
        format!(
            "{state} ({SERVICE}); conflicting enabled units: {}",
            status.conflicts.join(" ")
        )
    }
}

fn print_manual_switch(conflicts: &[String]) {
    for unit in conflicts {
        info(&format!("  sudo systemctl disable --now {unit}"));
    }
    info(&format!("  sudo systemctl enable --now {SERVICE}"));
}

pub fn setup_networkmanager() {
    section("NetworkManager");
    let status = status();
    if !status.conflicts.is_empty() {
        warn(&format!(
            "NetworkManager was not enabled because another network manager is enabled: {}.",
            status.conflicts.join(" ")
        ));
        info("Switch manually after stopping the conflicting service:");
        print_manual_switch(&status.conflicts);
        return;
    }
    if status.enabled {
        ok("NetworkManager service is already enabled.");
        return;
    }
    if skip_packages() && !package_satisfied("networkmanager") {
        info("NetworkManager is not installed; skipping service enable.");
        return;
    }
    if !command_exists("systemctl") {
        warn("systemctl not found; enable NetworkManager manually.");
        return;
    }
    let Some(priv_cmd) = privilege_command() else {
        warn("Neither sudo nor doas is available; enable NetworkManager manually.");
        return;
    };
    let args = vec![
        "systemctl".to_string(),
        "enable".to_string(),
        SERVICE.to_string(),
    ];
    if dry_run() {
        dry_run_command(priv_cmd, &args);
        return;
    }
    if run_inherit(priv_cmd, &args) {
        ok("NetworkManager service enabled.");
    } else {
        warn(&format!(
            "Could not enable NetworkManager service. Enable it manually with: sudo systemctl enable {SERVICE}"
        ));
    }
}
