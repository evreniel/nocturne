use crate::output::{die, info, ok, section, warn};
use crate::paths::{dry_run, rt, skip_packages};
use crate::process::{
    capture, command_exists, dry_run_command, privilege_command, run_inherit, run_quiet,
};
use std::collections::HashSet;
use std::env;
use std::fs;
use std::path::Path;
use std::sync::OnceLock;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PackageGroup {
    Core,
    Desktop,
    Dev,
    Security,
    Aur,
}

#[derive(Debug, Clone)]
pub struct Package {
    pub name: String,
    pub group: PackageGroup,
}

#[derive(Debug, Default)]
pub struct PackageSet {
    pub packages: Vec<Package>,
}

impl PackageSet {
    pub fn load() -> Self {
        let path = rt().root.join("data/packages.tsv");
        let content = fs::read_to_string(&path)
            .unwrap_or_else(|_| die(&format!("Package list not found: {}", path.display())));
        let mut packages = Vec::new();
        for raw in content.lines() {
            let line = raw.trim_end_matches('\r');
            if line.is_empty() || line.starts_with('#') {
                continue;
            }
            let mut fields = line.split('\t');
            let (Some(name), Some(group), None) = (fields.next(), fields.next(), fields.next())
            else {
                die(&format!("Malformed package row: {line}"));
            };
            let group = match group {
                "core" => PackageGroup::Core,
                "desktop" => PackageGroup::Desktop,
                "dev" => PackageGroup::Dev,
                "security" => PackageGroup::Security,
                "aur" => PackageGroup::Aur,
                _ => die(&format!("Invalid package group: {group}")),
            };
            packages.push(Package {
                name: name.to_string(),
                group,
            });
        }
        if packages.is_empty() {
            die("Package list is empty.");
        }
        Self { packages }
    }

    pub fn names(&self, group: PackageGroup) -> Vec<String> {
        self.packages
            .iter()
            .filter(|item| item.group == group)
            .map(|item| item.name.clone())
            .collect()
    }

    pub fn core(&self) -> Vec<String> {
        self.names(PackageGroup::Core)
    }

    pub fn official(&self) -> Vec<String> {
        self.packages
            .iter()
            .filter(|item| {
                matches!(
                    item.group,
                    PackageGroup::Desktop | PackageGroup::Dev | PackageGroup::Security
                )
            })
            .map(|item| item.name.clone())
            .collect()
    }

    pub fn aur(&self) -> Vec<String> {
        self.names(PackageGroup::Aur)
    }
}

pub fn is_arch() -> bool {
    command_exists("pacman")
}

pub fn package_command(pkg: &str) -> String {
    match pkg {
        "wireplumber" => "wpctl".to_string(),
        "zed" => "zeditor".to_string(),
        "openssh" => "ssh".to_string(),
        "bind" => "dig".to_string(),
        _ => pkg.to_string(),
    }
}

pub fn rust_toolchain_usable() -> bool {
    command_works("rustc") && command_works("cargo")
}

fn command_works(program: &str) -> bool {
    command_exists(program)
        && std::process::Command::new(program)
            .arg("--version")
            .stdout(std::process::Stdio::null())
            .stderr(std::process::Stdio::null())
            .status()
            .map(|status| status.success())
            .unwrap_or(false)
}

static PACMAN_CACHE: OnceLock<std::sync::Mutex<Option<HashSet<String>>>> = OnceLock::new();

fn installed_pacman_contains(pkg: &str) -> bool {
    let cell = PACMAN_CACHE.get_or_init(|| std::sync::Mutex::new(None));
    let mut guard = cell.lock().unwrap();
    if guard.is_none() {
        let mut set = HashSet::new();
        if command_exists("pacman") {
            if let Some(output) = crate::process::capture_stdout("pacman", &["-Qq"]) {
                for line in output.lines() {
                    let name = line.trim();
                    if !name.is_empty() {
                        set.insert(name.to_string());
                    }
                }
            }
        }
        *guard = Some(set);
    }
    guard.as_ref().unwrap().contains(pkg)
}

pub fn reset_pacman_cache() {
    if let Some(cell) = PACMAN_CACHE.get() {
        *cell.lock().unwrap() = None;
    }
}

pub fn fonts_available() -> bool {
    command_exists("fc-list")
        && capture("fc-list", &[":", "family"])
            .map(|(success, stdout, _)| success && !stdout.is_empty())
            .unwrap_or(false)
}

pub fn package_satisfied(pkg: &str) -> bool {
    if pkg == "rustup" && rust_toolchain_usable() {
        return true;
    }
    let command = package_command(pkg);
    if command_exists(&command) {
        return true;
    }
    is_arch() && installed_pacman_contains(pkg)
}

#[derive(Debug, Default)]
pub struct MissingPackages {
    pub all: Vec<String>,
    pub core: Vec<String>,
    pub mandatory: Vec<String>,
}

fn push_unique(list: &mut Vec<String>, item: String) {
    if !list.contains(&item) {
        list.push(item);
    }
}

pub fn collect_missing(set: &PackageSet) -> MissingPackages {
    let mut result = MissingPackages::default();
    for pkg in set.core() {
        if !package_satisfied(&pkg) {
            result.core.push(pkg.clone());
            push_unique(&mut result.all, pkg);
        }
    }
    if !fonts_available() && !package_satisfied("noto-fonts") {
        result.core.push("noto-fonts".into());
        push_unique(&mut result.all, "noto-fonts".into());
    }
    for pkg in set.official() {
        if !package_satisfied(&pkg) {
            result.mandatory.push(pkg.clone());
            push_unique(&mut result.all, pkg);
        }
    }
    result
}

fn warn_missing_runtime() {
    for command in ["niri", "noctalia"] {
        if !command_exists(command) {
            warn(&format!(
                "{command} is not installed; the Nocturne session will not start until it is."
            ));
        }
    }
    for command in [
        "kitty",
        "fish",
        "fastfetch",
        "starship",
        "swaylock",
        "uwsm",
        "xwayland-satellite",
        "playerctl",
        "wpctl",
    ] {
        if !command_exists(command) {
            warn(&format!(
                "{command} is not installed; some keybinds or session helpers may not work."
            ));
        }
    }
}

fn activate_audio_services() {
    if dry_run() {
        info("[dry-run] systemctl --user enable --now pipewire.socket pipewire-pulse.socket wireplumber.service");
        return;
    }
    if !command_exists("systemctl") {
        warn("systemctl not found; enable PipeWire user services manually.");
        return;
    }
    let mut failed = false;
    for unit in [
        "pipewire.socket",
        "pipewire-pulse.socket",
        "wireplumber.service",
    ] {
        if !run_quiet("systemctl", &["--user", "enable", "--now", unit]) {
            failed = true;
        }
    }
    if failed {
        warn("Could not enable PipeWire user services. Enable pipewire.socket, pipewire-pulse.socket, and wireplumber.service after login.");
    } else {
        ok("PipeWire user services enabled.");
    }
}

fn check_gpu_hint() {
    if !Path::new("/dev/dri").exists() {
        warn("No /dev/dri device found. If Niri fails to start, install the GPU driver for this machine.");
    }
}

pub fn setup_packages() {
    let set = PackageSet::load();
    section("Packages");
    if skip_packages() {
        info("Skipping package installation (--skip-packages).");
        warn_missing_runtime();
        return;
    }

    if !is_arch() {
        info("pacman not found; automatic package installation is disabled on this distribution.");
        let mut missing_core = Vec::new();
        for command in ["niri", "noctalia", "kitty", "fish", "fastfetch", "starship"] {
            if !command_exists(command) {
                missing_core.push(command);
            }
        }
        if !missing_core.is_empty() {
            die(&format!(
                "Missing required commands: {}. Install them with your package manager, then rerun ./install.sh.",
                missing_core.join(" ")
            ));
        }
        for pkg in set.official() {
            if !package_satisfied(&pkg) {
                warn(&format!(
                    "Package {pkg} is not installed; install it with your package manager."
                ));
            }
        }
        warn_missing_runtime();
        check_gpu_hint();
        return;
    }

    let missing = collect_missing(&set);
    if missing.all.is_empty() {
        ok("All required packages are installed.");
        activate_audio_services();
        check_gpu_hint();
        return;
    }

    info(&format!("Missing packages: {}", missing.all.join(" ")));
    let Some(priv_cmd) = privilege_command() else {
        die("Neither sudo nor doas is available. Install one, or rerun with --skip-packages to set up dotfiles only.");
    };
    let mut args: Vec<String> = vec![
        "pacman".into(),
        "-Syu".into(),
        "--needed".into(),
        "--noconfirm".into(),
    ];
    args.extend(missing.all.iter().cloned());
    if dry_run() {
        dry_run_command(priv_cmd, &args);
        activate_audio_services();
        return;
    }

    info("Installing packages with pacman. This runs a full system upgrade, as Arch requires for installing packages.");
    if !run_inherit(priv_cmd, &args) {
        die("Package installation failed. Fix the pacman error, then rerun ./install.sh. Configs were not touched.");
    }
    reset_pacman_cache();
    let remaining = collect_missing(&set);
    if !remaining.all.is_empty() {
        die(&format!(
            "Packages still missing after installation: {}",
            remaining.all.join(" ")
        ));
    }
    activate_audio_services();
    ok("Packages ready.");
    check_gpu_hint();
}

pub fn aur_helper_supported(helper: &str) -> bool {
    helper == "paru" || helper == "yay"
}

pub fn aur_helper_installed(helper: &str) -> bool {
    aur_helper_supported(helper) && command_exists(helper)
}

pub fn aur_resolve_helper() -> String {
    if aur_helper_installed("paru") {
        "paru".to_string()
    } else if aur_helper_installed("yay") {
        "yay".to_string()
    } else {
        "paru".to_string()
    }
}

pub fn aur_missing(set: &PackageSet) -> Vec<String> {
    set.aur()
        .into_iter()
        .filter(|pkg| !package_satisfied(pkg))
        .collect()
}

fn aur_bootstrap_helper(helper: &str) -> bool {
    if !aur_helper_supported(helper) {
        die(&format!(
            "Unsupported AUR helper: {helper}. Use paru or yay."
        ));
    }
    if crate::process::current_uid() == 0 {
        die("Do not bootstrap an AUR helper as root. Run as your user.");
    }
    if !is_arch() {
        die("AUR helper bootstrap requires pacman and an Arch-based system.");
    }
    let mut missing = Vec::new();
    for command in ["git", "make", "gcc", "fakeroot"] {
        if !command_exists(command) {
            missing.push(command);
        }
    }
    if !missing.is_empty() {
        if dry_run() {
            warn(&format!(
                "Bootstrapping {helper} would require git and base-devel; missing: {}.",
                missing.join(" ")
            ));
            info(&format!("[dry-run] git clone --depth 1 https://aur.archlinux.org/{helper}.git <temporary-directory>/{helper}"));
            info(&format!(
                "[dry-run] cd <temporary-directory>/{helper} && makepkg -si --noconfirm"
            ));
            return true;
        }
        die(&format!(
            "Bootstrapping {helper} requires git and base-devel; missing: {}. Install them, then rerun.",
            missing.join(" ")
        ));
    }
    info(&format!("Bootstrapping AUR helper {helper}."));
    warn(&format!(
        "Building {helper} from the AUR compiles and installs {helper} as your user using makepkg."
    ));
    if dry_run() {
        info(&format!("[dry-run] git clone --depth 1 https://aur.archlinux.org/{helper}.git <temporary-directory>/{helper}"));
        info(&format!(
            "[dry-run] cd <temporary-directory>/{helper} && makepkg -si --noconfirm"
        ));
        return true;
    }
    let tmp_base = env::var("TMPDIR").unwrap_or_else(|_| "/tmp".into());
    let dir = match crate::fsutil::create_temp_dir(Path::new(&tmp_base), "nocturne-aur.") {
        Ok(value) => value,
        Err(_) => return false,
    };
    let clone_dir = dir.join(helper);
    let clone_ok = run_quiet(
        "git",
        &[
            "clone".to_string(),
            "--depth".to_string(),
            "1".to_string(),
            format!("https://aur.archlinux.org/{helper}.git"),
            clone_dir.to_string_lossy().into_owned(),
        ],
    );
    if !clone_ok {
        let _ = crate::fsutil::remove_path(&dir);
        die(&format!("Could not clone the {helper} AUR repository."));
    }
    let build_ok = std::process::Command::new("makepkg")
        .args(["-si", "--noconfirm"])
        .current_dir(&clone_dir)
        .status()
        .map(|status| status.success())
        .unwrap_or(false);
    let _ = crate::fsutil::remove_path(&dir);
    if !build_ok {
        die(&format!("Failed to build and install AUR helper {helper}."));
    }
    if !aur_helper_installed(helper) {
        die(&format!(
            "AUR helper {helper} is still not available after bootstrap."
        ));
    }
    ok(&format!("AUR helper installed: {helper}"));
    true
}

pub fn setup_aur() -> bool {
    let set = PackageSet::load();
    section("AUR");
    let aur = set.aur();
    if aur.is_empty() {
        info("No AUR packages configured.");
        return true;
    }
    if !is_arch() {
        for pkg in aur {
            warn(&format!(
                "Skipping AUR package {pkg}: pacman is not available on this distribution."
            ));
        }
        return true;
    }
    let missing = aur_missing(&set);
    if missing.is_empty() {
        ok("All required AUR packages are installed.");
        return true;
    }
    info(&format!("Missing AUR packages: {}", missing.join(" ")));
    let helper = aur_resolve_helper();
    if !aur_helper_installed(&helper) && !aur_bootstrap_helper(&helper) {
        return false;
    }
    reset_pacman_cache();
    let mut args: Vec<String> = vec!["-S".into(), "--needed".into(), "--noconfirm".into()];
    args.extend(missing.iter().cloned());
    if dry_run() {
        dry_run_command(&helper, &args);
        return true;
    }
    info(&format!(
        "Installing AUR packages with {helper}: {}",
        missing.join(" ")
    ));
    if !run_inherit(&helper, &args) {
        die(&format!(
            "AUR package installation failed. Fix the {helper} error, then rerun ./install.sh. Configs were not touched."
        ));
    }
    reset_pacman_cache();
    let remaining = aur_missing(&set);
    if !remaining.is_empty() {
        die(&format!(
            "AUR packages still missing after installation: {}",
            remaining.join(" ")
        ));
    }
    ok("AUR packages ready.");
    true
}

pub fn missing_all_for_plan() -> Vec<String> {
    let set = PackageSet::load();
    collect_missing(&set).all
}
