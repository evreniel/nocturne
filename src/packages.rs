use crate::fsutil::{
    atomic_write, create_temp_file, is_file_nolink, lexists, next_temp_path, remove_path,
};
use crate::output::{die, info, ok, section, warn};
use crate::paths::{dry_run, home, rt, skip_packages};
use crate::process::{
    capture, command_exists, dry_run_command, privilege_command, quote_command, run_inherit,
    run_quiet,
};
use std::collections::HashSet;
use std::env;
use std::fs;
use std::path::{Path, PathBuf};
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

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum MultilibState {
    Active,
    Commented,
    Missing,
}

pub fn pacman_conf_path() -> PathBuf {
    env::var("NOCTURNE_PACMAN_CONF")
        .ok()
        .filter(|value| !value.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/etc/pacman.conf"))
}

pub fn multilib_backup_path() -> PathBuf {
    home().join(".local/state/nocturne/system-backups/pacman.conf")
}

fn multilib_header_state(line: &str) -> Option<(MultilibState, bool)> {
    let body = line.trim_end_matches(['\r', '\n']);
    let trimmed = body.trim();
    if trimmed == "[multilib]" {
        return Some((MultilibState::Active, true));
    }
    if let Some(rest) = trimmed.strip_prefix('#') {
        if rest.trim() == "[multilib]" {
            return Some((MultilibState::Commented, true));
        }
    }
    None
}

pub fn multilib_state_in(content: &str) -> MultilibState {
    let mut found = MultilibState::Missing;
    for line in content.lines() {
        if let Some((state, _)) = multilib_header_state(line) {
            if state == MultilibState::Active {
                return MultilibState::Active;
            }
            found = MultilibState::Commented;
        }
    }
    found
}

pub fn multilib_state() -> MultilibState {
    match fs::read_to_string(pacman_conf_path()) {
        Ok(content) => multilib_state_in(&content),
        Err(_) => MultilibState::Missing,
    }
}

fn uncomment_option_line(line: &str) -> Option<String> {
    let (body, ending) = match line.strip_suffix("\r\n") {
        Some(body) => (body, "\r\n"),
        None => match line.strip_suffix('\n') {
            Some(body) => (body, "\n"),
            None => (line, ""),
        },
    };
    let leading_len = body.len() - body.trim_start().len();
    let leading = &body[..leading_len];
    let rest = body[leading_len..].strip_prefix('#')?;
    let after_hash = rest.strip_prefix(' ').unwrap_or(rest);
    if ["Include", "Server", "SigLevel"]
        .iter()
        .any(|key| after_hash.starts_with(key))
    {
        Some(format!("{leading}{after_hash}{ending}"))
    } else {
        None
    }
}

pub fn multilib_enabled_content(content: &str) -> String {
    if multilib_state_in(content) == MultilibState::Active {
        return content.to_string();
    }
    let mut lines: Vec<String> = content.split_inclusive('\n').map(String::from).collect();
    if !content.is_empty() && !content.ends_with('\n') {
        if let Some(last) = lines.last_mut() {
            last.push('\n');
        }
    }
    let mut changed = false;
    let mut index = 0;
    while index < lines.len() {
        let line = &lines[index];
        let body = line.trim_end_matches(['\r', '\n']);
        let trimmed = body.trim();
        if let Some(rest) = trimmed.strip_prefix('#') {
            if rest.trim() == "[multilib]" {
                let leading_len = body.len() - body.trim_start().len();
                let leading = &body[..leading_len];
                let ending = &line[body.len()..];
                lines[index] = format!("{leading}[multilib]{ending}");
                changed = true;
                let mut follow = index + 1;
                while follow < lines.len() {
                    let Some(uncommented) = uncomment_option_line(&lines[follow]) else {
                        break;
                    };
                    lines[follow] = uncommented;
                    follow += 1;
                }
                break;
            }
        }
        index += 1;
    }
    let mut result: String = lines.concat();
    if !changed {
        if !result.is_empty() && !result.ends_with('\n') {
            result.push('\n');
        }
        if !result.is_empty() {
            result.push('\n');
        }
        result.push_str("[multilib]\nInclude = /etc/pacman.d/mirrorlist\n");
    }
    result
}

fn write_multilib_config(content: &str) -> bool {
    let target = pacman_conf_path();
    let parent = target.parent().unwrap_or(Path::new("/"));
    let Some(priv_cmd) = privilege_command() else {
        warn("Neither sudo nor doas is available; cannot update pacman.conf.");
        return false;
    };
    let backup = multilib_backup_path();
    if lexists(&backup) && !is_file_nolink(&backup) {
        warn(&format!(
            "Backup path is not a regular file: {}.",
            backup.display()
        ));
        return false;
    }
    let original = match fs::read(&target) {
        Ok(bytes) => Some(bytes),
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => None,
        Err(_) => {
            warn(&format!("Could not read {}.", target.display()));
            return false;
        }
    };
    if let Some(bytes) = &original {
        if !lexists(&backup) && atomic_write(&backup, bytes, 0o600).is_err() {
            warn(&format!(
                "Could not back up {} to {}.",
                target.display(),
                backup.display()
            ));
            return false;
        }
    }
    let Some(backup_parent) = backup.parent() else {
        return false;
    };
    if fs::create_dir_all(backup_parent).is_err() {
        return false;
    }
    let Ok((local_temp, mut file)) = create_temp_file(backup_parent, ".pacman.conf.") else {
        warn("Could not create a local pacman.conf replacement file.");
        return false;
    };
    use std::io::Write;
    let prepared = file
        .write_all(content.as_bytes())
        .and_then(|_| file.flush())
        .is_ok();
    drop(file);
    if !prepared {
        let _ = remove_path(&local_temp);
        warn("Could not write a local pacman.conf replacement file.");
        return false;
    }
    let staged = next_temp_path(parent, ".pacman.conf.nocturne.");
    let install_args = vec![
        "install".to_string(),
        "-o".into(),
        "root".into(),
        "-g".into(),
        "root".into(),
        "-m".into(),
        "644".into(),
        local_temp.to_string_lossy().into_owned(),
        staged.to_string_lossy().into_owned(),
    ];
    let mv_args = vec![
        "mv".into(),
        "-f".into(),
        staged.to_string_lossy().into_owned(),
        target.to_string_lossy().into_owned(),
    ];
    let installed = run_inherit(priv_cmd, &install_args);
    if !installed {
        let _ = remove_path(&local_temp);
        let _ = run_quiet(
            priv_cmd,
            &[
                "rm".to_string(),
                "-f".into(),
                staged.to_string_lossy().into_owned(),
            ],
        );
        warn("Could not install the new pacman.conf temporary file.");
        return false;
    }
    let moved = run_inherit(priv_cmd, &mv_args);
    if !moved {
        let _ = run_quiet(
            priv_cmd,
            &[
                "rm".to_string(),
                "-f".into(),
                staged.to_string_lossy().into_owned(),
            ],
        );
        let _ = remove_path(&local_temp);
        warn("Could not replace pacman.conf.");
        return false;
    }
    let _ = remove_path(&local_temp);
    true
}

pub fn ensure_multilib() -> bool {
    section("Multilib");
    if !is_arch() {
        info("pacman not found; skipping multilib configuration.");
        return true;
    }
    let path = pacman_conf_path();
    let content = match fs::read_to_string(&path) {
        Ok(content) => content,
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => String::new(),
        Err(_) => {
            warn(&format!("Could not read {}.", path.display()));
            return false;
        }
    };
    let state = multilib_state_in(&content);
    if state == MultilibState::Active {
        ok("Multilib repository is enabled.");
        return true;
    }
    let replacement = multilib_enabled_content(&content);
    if dry_run() {
        if privilege_command().is_none() {
            warn("Neither sudo nor doas is available; setup would fail to update pacman.conf.");
            return false;
        }
        if path.exists() {
            info(&format!(
                "[dry-run] back up {} to {}",
                path.display(),
                multilib_backup_path().display()
            ));
        }
        if let Some(priv_cmd) = privilege_command() {
            let staged = path
                .parent()
                .unwrap_or(Path::new("/"))
                .join(".pacman.conf.nocturne.<temporary>");
            info(&format!(
                "[dry-run] {}",
                quote_command(
                    priv_cmd,
                    &[
                        "install".to_string(),
                        "-o".into(),
                        "root".into(),
                        "-g".into(),
                        "root".into(),
                        "-m".into(),
                        "644".into(),
                        "<temporary-file>".into(),
                        staged.to_string_lossy().into_owned(),
                    ]
                )
            ));
            info(&format!(
                "[dry-run] {}",
                quote_command(
                    priv_cmd,
                    &[
                        "mv".into(),
                        "-f".into(),
                        staged.to_string_lossy().into_owned(),
                        path.to_string_lossy().into_owned(),
                    ]
                )
            ));
        }
        return true;
    }
    if privilege_command().is_none() {
        warn("Neither sudo nor doas is available; cannot enable the multilib repository.");
        return false;
    }
    info("Enabling the multilib repository in pacman.conf.");
    if !write_multilib_config(&replacement) {
        return false;
    }
    ok("Multilib repository enabled.");
    true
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

pub fn package_installed(pkg: &str) -> bool {
    is_arch() && installed_pacman_contains(pkg)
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

    let hardware = crate::hardware::plan();
    crate::hardware::print_plan_warnings(&hardware);
    let mut missing = collect_missing(&set);
    for pkg in &hardware.official_packages {
        if !package_satisfied(pkg) {
            push_unique(&mut missing.all, pkg.clone());
        }
    }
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
    let mut remaining_all = remaining.all;
    for pkg in &hardware.official_packages {
        if !package_satisfied(pkg) {
            push_unique(&mut remaining_all, pkg.clone());
        }
    }
    if !remaining_all.is_empty() {
        die(&format!(
            "Packages still missing after installation: {}",
            remaining_all.join(" ")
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

pub fn aur_bootstrap_helper(helper: &str) -> bool {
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
