use crate::fsutil::{is_dir_nolink, is_file_nolink};
use crate::output::{info, ok, warn};
use crate::packages::{
    aur_bootstrap_helper, aur_helper_installed, aur_resolve_helper, is_arch, package_installed,
    package_satisfied, reset_pacman_cache,
};
use crate::paths::{dry_run, root, skip_packages};
use crate::process::{capture_stdout, dry_run_command, run_inherit};
use std::collections::HashMap;
use std::env;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::{Mutex, OnceLock};

const INTEL_PACKAGES: [&str; 5] = [
    "mesa",
    "vulkan-intel",
    "lib32-mesa",
    "lib32-vulkan-intel",
    "linux-firmware-intel",
];
const AMD_PACKAGES: [&str; 6] = [
    "mesa",
    "vulkan-radeon",
    "lib32-mesa",
    "lib32-vulkan-radeon",
    "linux-firmware-amdgpu",
    "linux-firmware-radeon",
];
const NVIDIA_MODERN_PACKAGES: [&str; 3] = [
    "nvidia-utils",
    "lib32-nvidia-utils",
    "linux-firmware-nvidia",
];
const KNOWN_NVIDIA_MODULES: [&str; 10] = [
    "nvidia-open",
    "nvidia-open-lts",
    "nvidia-open-dkms",
    "nvidia",
    "nvidia-lts",
    "nvidia-dkms",
    "nvidia-580xx-dkms",
    "nvidia-470xx-dkms",
    "nvidia-390xx-dkms",
    "nvidia-340xx-dkms",
];

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum NvidiaFamily {
    Modern,
    Legacy580,
    Legacy470,
    Legacy390,
    Legacy340,
}

impl NvidiaFamily {
    fn parse(value: &str) -> Option<Self> {
        match value {
            "modern" => Some(Self::Modern),
            "580xx" => Some(Self::Legacy580),
            "470xx" => Some(Self::Legacy470),
            "390xx" => Some(Self::Legacy390),
            "340xx" => Some(Self::Legacy340),
            _ => None,
        }
    }

    pub fn branch(self) -> Option<&'static str> {
        match self {
            Self::Modern => None,
            Self::Legacy580 => Some("580xx"),
            Self::Legacy470 => Some("470xx"),
            Self::Legacy390 => Some("390xx"),
            Self::Legacy340 => Some("340xx"),
        }
    }

    fn label(self) -> &'static str {
        match self {
            Self::Modern => "modern (nvidia-open)",
            Self::Legacy580 => "580xx (Maxwell/Pascal/Volta)",
            Self::Legacy470 => "470xx (Kepler)",
            Self::Legacy390 => "390xx (Fermi)",
            Self::Legacy340 => "340xx (Tesla and older)",
        }
    }
}

#[derive(Debug, Clone)]
pub enum GpuKind {
    Intel,
    Amd,
    Nvidia(NvidiaFamily, String),
    UnknownNvidia(String),
    Virtual(String),
    Unknown(String),
}

#[derive(Debug, Clone)]
pub struct GpuDevice {
    pub bdf: String,
    pub vendor: String,
    pub device: String,
    pub kind: GpuKind,
}

impl GpuDevice {
    pub fn description(&self) -> String {
        match &self.kind {
            GpuKind::Intel => format!("Intel GPU {}", self.bdf),
            GpuKind::Amd => format!("AMD GPU {}", self.bdf),
            GpuKind::Nvidia(family, name) => {
                format!("NVIDIA {name} {} [{}]", self.bdf, family.label())
            }
            GpuKind::UnknownNvidia(id) => {
                format!("NVIDIA unknown device {id} {}", self.bdf)
            }
            GpuKind::Virtual(name) => format!("{name} virtual GPU {}", self.bdf),
            GpuKind::Unknown(vendor) => {
                format!("unknown GPU vendor {vendor} {}", self.bdf)
            }
        }
    }
}

#[derive(Debug, Clone)]
pub struct LegacyPlan {
    pub family: String,
    pub packages: Vec<String>,
    pub module_package: String,
}

#[derive(Debug, Clone)]
pub struct HardwarePlan {
    pub devices: Vec<GpuDevice>,
    pub official_packages: Vec<String>,
    pub legacy: Option<LegacyPlan>,
    pub warnings: Vec<String>,
    pub skip_reason: Option<String>,
}

fn pci_root() -> PathBuf {
    env::var("NOCTURNE_PCI_SYSFS")
        .ok()
        .filter(|value| !value.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/sys/bus/pci/devices"))
}

fn modules_root() -> PathBuf {
    env::var("NOCTURNE_MODULES_DIR")
        .ok()
        .filter(|value| !value.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/usr/lib/modules"))
}

fn kernel_release() -> String {
    if let Ok(value) = env::var("NOCTURNE_KERNEL_RELEASE") {
        if !value.is_empty() {
            return value;
        }
    }
    capture_stdout("uname", &["-r"])
        .map(|value| value.trim().to_string())
        .unwrap_or_default()
}

fn kernel_pkgbase(release: &str) -> Option<String> {
    let module_dir = modules_root().join(release);
    if is_dir_nolink(&module_dir) {
        let pkgbase = module_dir.join("pkgbase");
        if is_file_nolink(&pkgbase) {
            if let Ok(value) = fs::read_to_string(&pkgbase) {
                let value = value.trim();
                if !value.is_empty() {
                    return Some(value.to_string());
                }
            }
        }
    }
    if release.ends_with("-lts") {
        return Some("linux-lts".into());
    }
    if release.contains("-zen") {
        return Some("linux-zen".into());
    }
    if release.contains("-hardened") {
        return Some("linux-hardened".into());
    }
    if release.contains("-rt") {
        return Some("linux-rt".into());
    }
    if release.contains("-arch") {
        return Some("linux".into());
    }
    None
}

fn headers_for_pkgbase(pkgbase: &str) -> Option<&'static str> {
    match pkgbase {
        "linux" => Some("linux-headers"),
        "linux-lts" => Some("linux-lts-headers"),
        "linux-zen" => Some("linux-zen-headers"),
        "linux-hardened" => Some("linux-hardened-headers"),
        "linux-rt" => Some("linux-rt-headers"),
        _ => None,
    }
}

fn kernel_support() -> (String, Option<String>, Option<String>) {
    let release = kernel_release();
    let pkgbase = kernel_pkgbase(&release);
    let headers = pkgbase.as_deref().and_then(headers_for_pkgbase);
    let resolved_headers = if pkgbase.as_deref() == Some("linux") {
        Some("linux-headers".to_string())
    } else if pkgbase.as_deref() == Some("linux-lts") {
        Some("linux-lts-headers".to_string())
    } else {
        headers.map(str::to_string)
    };
    (release, pkgbase, resolved_headers)
}

fn load_nvidia_table() -> &'static HashMap<String, NvidiaFamily> {
    static TABLE: OnceLock<HashMap<String, NvidiaFamily>> = OnceLock::new();
    TABLE.get_or_init(|| {
        let mut table = HashMap::new();
        let path = root().join("data/nvidia-gpus.tsv");
        let Ok(content) = fs::read_to_string(&path) else {
            return table;
        };
        for raw in content.lines() {
            let line = raw.trim_end_matches('\r');
            if line.is_empty() || line.starts_with('#') {
                continue;
            }
            let fields: Vec<&str> = line.split('\t').collect();
            if fields.len() < 2 || fields[0].len() != 4 {
                continue;
            }
            if let Some(family) = NvidiaFamily::parse(fields[1]) {
                table.insert(fields[0].to_ascii_lowercase(), family);
            }
        }
        table
    })
}

fn read_hex_file(path: &Path) -> Option<String> {
    let content = fs::read_to_string(path).ok()?;
    let value = content.trim().to_ascii_lowercase();
    let raw = value.strip_prefix("0x").unwrap_or(&value);
    if raw.is_empty() || !raw.bytes().all(|byte| byte.is_ascii_hexdigit()) {
        return None;
    }
    Some(format!("{raw:0>4}"))
}

fn detect_devices() -> Vec<GpuDevice> {
    let mut dirs: Vec<PathBuf> = fs::read_dir(pci_root())
        .map(|entries| {
            entries
                .filter_map(Result::ok)
                .map(|entry| entry.path())
                .collect()
        })
        .unwrap_or_default();
    dirs.sort();
    let table = load_nvidia_table();
    let mut devices = Vec::new();
    for dir in dirs {
        let Some(bdf) = dir
            .file_name()
            .map(|name| name.to_string_lossy().into_owned())
        else {
            continue;
        };
        let Some(class) = read_hex_file(&dir.join("class")) else {
            continue;
        };
        if !class.starts_with("03") {
            continue;
        }
        let Some(vendor) = read_hex_file(&dir.join("vendor")) else {
            continue;
        };
        let device = read_hex_file(&dir.join("device")).unwrap_or_else(|| "0000".into());
        let kind = match vendor.as_str() {
            "8086" => GpuKind::Intel,
            "1002" => GpuKind::Amd,
            "10de" => match table.get(&device) {
                Some(family) => GpuKind::Nvidia(*family, format!("10de:{device}")),
                None => GpuKind::UnknownNvidia(format!("10de:{device}")),
            },
            "1af4" => GpuKind::Virtual("virtio".into()),
            "1234" => GpuKind::Virtual("QEMU".into()),
            "15ad" => GpuKind::Virtual("VMware".into()),
            "1414" => GpuKind::Virtual("Microsoft".into()),
            "80ee" => GpuKind::Virtual("VirtualBox".into()),
            other => GpuKind::Unknown(format!("{other}:{device}")),
        };
        devices.push(GpuDevice {
            bdf,
            vendor,
            device,
            kind,
        });
    }
    devices
}

fn push_unique(list: &mut Vec<String>, pkg: &str) {
    if !list.iter().any(|item| item == pkg) {
        list.push(pkg.to_string());
    }
}

fn existing_module_package() -> Option<String> {
    for pkg in KNOWN_NVIDIA_MODULES {
        if package_installed(pkg) {
            return Some(pkg.to_string());
        }
    }
    None
}

fn legacy_packages(family: NvidiaFamily, include_module: bool) -> Option<(String, Vec<String>)> {
    let branch = family.branch()?;
    let module = format!("nvidia-{branch}-dkms");
    let mut packages = Vec::new();
    if include_module {
        packages.push(module.clone());
    }
    packages.push(format!("nvidia-{branch}-utils"));
    packages.push(format!("lib32-nvidia-{branch}-utils"));
    Some((module, packages))
}

fn family_rank(family: NvidiaFamily) -> u8 {
    match family {
        NvidiaFamily::Modern => 0,
        NvidiaFamily::Legacy580 => 1,
        NvidiaFamily::Legacy470 => 2,
        NvidiaFamily::Legacy390 => 3,
        NvidiaFamily::Legacy340 => 4,
    }
}

fn build_plan(devices: Vec<GpuDevice>) -> HardwarePlan {
    let mut official_packages = Vec::new();
    let mut legacy: Option<LegacyPlan> = None;
    let mut warnings = Vec::new();
    let mut skip_reason: Option<String> = None;
    let mut saw_intel = false;
    let mut saw_amd = false;
    let mut nvidia_families: Vec<(NvidiaFamily, String)> = Vec::new();
    let existing_module = existing_module_package();
    let (release, pkgbase, headers) = kernel_support();

    for device in &devices {
        match &device.kind {
            GpuKind::Intel => saw_intel = true,
            GpuKind::Amd => saw_amd = true,
            GpuKind::Nvidia(family, id) => {
                if !nvidia_families.iter().any(|(known, _)| known == family) {
                    nvidia_families.push((*family, id.clone()));
                }
            }
            GpuKind::UnknownNvidia(id) => {
                warnings.push(format!(
                    "Unknown NVIDIA GPU PCI ID {id}; install the NVIDIA driver manually."
                ));
            }
            GpuKind::Virtual(name) => {
                warnings.push(format!(
                    "Virtual GPU detected ({name}); no hardware driver packages were selected. Install guest drivers manually if needed."
                ));
            }
            GpuKind::Unknown(vendor) => {
                warnings.push(format!(
                    "Unknown GPU vendor {vendor}; install the graphics driver manually."
                ));
            }
        }
    }
    nvidia_families.sort_by_key(|(family, _)| family_rank(*family));

    if saw_intel {
        for pkg in INTEL_PACKAGES {
            push_unique(&mut official_packages, pkg);
        }
    }
    if saw_amd {
        for pkg in AMD_PACKAGES {
            push_unique(&mut official_packages, pkg);
        }
    }

    let modern = nvidia_families
        .iter()
        .any(|(family, _)| *family == NvidiaFamily::Modern);
    let legacy_family = nvidia_families
        .iter()
        .find(|(family, _)| family.branch().is_some())
        .map(|(family, _)| *family);
    if nvidia_families
        .iter()
        .filter(|(family, _)| family.branch().is_some())
        .count()
        > 1
    {
        warnings.push(
            "Multiple legacy NVIDIA GPU generations detected; using the newest legacy stack."
                .into(),
        );
    }

    if modern {
        if let Some(module) = &existing_module {
            for pkg in NVIDIA_MODERN_PACKAGES {
                push_unique(&mut official_packages, pkg);
            }
            info(&format!(
                "Keeping installed NVIDIA kernel module package: {module}"
            ));
        } else if headers.is_some() {
            for pkg in NVIDIA_MODERN_PACKAGES {
                push_unique(&mut official_packages, pkg);
            }
            match pkgbase.as_deref() {
                Some("linux") => push_unique(&mut official_packages, "nvidia-open"),
                Some("linux-lts") => push_unique(&mut official_packages, "nvidia-open-lts"),
                Some("linux-zen" | "linux-hardened" | "linux-rt") => {
                    push_unique(&mut official_packages, "nvidia-open-dkms");
                    push_unique(&mut official_packages, "dkms");
                    if let Some(header_pkg) = &headers {
                        push_unique(&mut official_packages, header_pkg);
                    }
                }
                _ => {
                    let reason = format!(
                        "Cannot determine kernel headers for kernel {release}; NVIDIA driver skipped."
                    );
                    warnings.push(reason.clone());
                    skip_reason = Some(reason);
                }
            }
        } else {
            let reason = format!(
                "Cannot determine kernel headers for kernel {release}; NVIDIA driver skipped."
            );
            warnings.push(reason.clone());
            skip_reason = Some(reason);
        }
    }

    if let Some(family) = legacy_family {
        let branch = family.branch().unwrap_or("580xx");
        let include_module = existing_module.is_none();
        if include_module && headers.is_none() {
            let reason = format!(
                "Cannot determine kernel headers for kernel {release}; NVIDIA {branch} driver skipped."
            );
            warnings.push(reason.clone());
            skip_reason = Some(reason);
        } else if let Some((module_package, packages)) = legacy_packages(family, include_module) {
            if include_module {
                push_unique(&mut official_packages, "dkms");
                if let Some(header_pkg) = &headers {
                    push_unique(&mut official_packages, header_pkg);
                }
            } else if let Some(module) = &existing_module {
                info(&format!(
                    "Keeping installed NVIDIA kernel module package: {module}"
                ));
            }
            legacy = Some(LegacyPlan {
                family: branch.to_string(),
                packages,
                module_package,
            });
        }
    }

    HardwarePlan {
        devices,
        official_packages,
        legacy,
        warnings,
        skip_reason,
    }
}

fn plan_cell() -> &'static Mutex<Option<HardwarePlan>> {
    static PLAN: OnceLock<Mutex<Option<HardwarePlan>>> = OnceLock::new();
    PLAN.get_or_init(|| Mutex::new(None))
}

pub fn detect_plan() -> HardwarePlan {
    let devices = detect_devices();
    build_plan(devices)
}

pub fn plan() -> HardwarePlan {
    let mut guard = plan_cell().lock().unwrap();
    if let Some(existing) = guard.as_ref() {
        return existing.clone();
    }
    let detected = detect_plan();
    *guard = Some(detected.clone());
    detected
}

pub fn reset_plan() {
    *plan_cell().lock().unwrap() = None;
}

fn legacy_pending_cell() -> &'static Mutex<Option<String>> {
    static PENDING: OnceLock<Mutex<Option<String>>> = OnceLock::new();
    PENDING.get_or_init(|| Mutex::new(None))
}

fn set_legacy_pending(reason: Option<String>) {
    *legacy_pending_cell().lock().unwrap() = reason;
}

pub fn legacy_pending() -> Option<String> {
    legacy_pending_cell().lock().unwrap().clone()
}

pub fn print_plan_warnings(hardware: &HardwarePlan) {
    for warning in &hardware.warnings {
        warn(warning);
    }
}

pub fn hardware_summary() -> (String, Vec<String>, Option<String>) {
    let hardware = plan();
    if hardware.devices.is_empty() {
        return ("none detected".into(), hardware.official_packages, None);
    }
    let description = hardware
        .devices
        .iter()
        .map(GpuDevice::description)
        .collect::<Vec<_>>()
        .join(", ");
    let pending = hardware.skip_reason.clone().or_else(legacy_pending);
    (description, hardware.official_packages, pending)
}

pub fn setup_legacy_nvidia_aur() {
    let hardware = plan();
    let Some(legacy) = hardware.legacy.clone() else {
        return;
    };
    if skip_packages() || !is_arch() {
        return;
    }
    let missing: Vec<String> = legacy
        .packages
        .iter()
        .filter(|pkg| !package_satisfied(pkg))
        .cloned()
        .collect();
    if missing.is_empty() {
        crate::output::section("Legacy NVIDIA");
        ok(&format!("Legacy NVIDIA {0} packages ready.", legacy.family));
        return;
    }
    crate::output::section("Legacy NVIDIA");
    info(&format!(
        "Missing legacy NVIDIA AUR packages: {}",
        missing.join(" ")
    ));
    let helper = aur_resolve_helper();
    if !aur_helper_installed(&helper) && !aur_bootstrap_helper(&helper) {
        let reason = format!(
            "Legacy NVIDIA {0} AUR packages could not be installed: AUR helper unavailable.",
            legacy.family
        );
        warn(&reason);
        set_legacy_pending(Some(reason));
        return;
    }
    let mut args: Vec<String> = vec!["-S".into(), "--needed".into(), "--noconfirm".into()];
    args.extend(missing.iter().cloned());
    if dry_run() {
        dry_run_command(&helper, &args);
        return;
    }
    if !run_inherit(&helper, &args) {
        let reason = format!(
            "Legacy NVIDIA {} AUR packages failed to install; install them manually with {} -S {}.",
            legacy.family,
            helper,
            legacy.packages.join(" ")
        );
        warn(&reason);
        set_legacy_pending(Some(reason));
        return;
    }
    reset_pacman_cache();
    let remaining: Vec<&String> = legacy
        .packages
        .iter()
        .filter(|pkg| !package_satisfied(pkg))
        .collect();
    if !remaining.is_empty() {
        let reason = format!(
            "Legacy NVIDIA {} packages still missing after installation: {}.",
            legacy.family,
            remaining
                .iter()
                .map(|item| item.as_str())
                .collect::<Vec<_>>()
                .join(" ")
        );
        warn(&reason);
        set_legacy_pending(Some(reason));
        return;
    }
    ok(&format!(
        "Legacy NVIDIA {} packages ready: {}",
        legacy.family,
        legacy.packages.join(" ")
    ));
}
