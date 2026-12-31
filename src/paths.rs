use crate::output::die;
use std::env;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering};
use std::sync::OnceLock;

pub struct Runtime {
    pub root: PathBuf,
    pub home: PathBuf,
    pub state_dir: PathBuf,
    pub backup_root: PathBuf,
    dry_run: AtomicBool,
    skip_packages: AtomicBool,
    retention: AtomicU32,
}

static RUNTIME: OnceLock<Runtime> = OnceLock::new();

pub fn validate_xdg_state_home(value: &str) {
    if !value.starts_with('/') {
        die(&format!("XDG_STATE_HOME must be an absolute path: {value}"));
    }
    if value.contains(['\t', '\n', '\r']) {
        die("XDG_STATE_HOME contains control characters.");
    }
    let with_slash = format!("{value}/");
    if with_slash.contains("/../") || with_slash.contains("/./") {
        die(&format!(
            "XDG_STATE_HOME must not contain dot path segments: {value}"
        ));
    }
}

fn home_dir() -> PathBuf {
    match env::var_os("HOME") {
        Some(home) if !home.is_empty() => PathBuf::from(home),
        _ => die("HOME is not set."),
    }
}

fn state_dir_for(home: &Path) -> PathBuf {
    match env::var("XDG_STATE_HOME") {
        Ok(value) if !value.is_empty() => {
            validate_xdg_state_home(&value);
            PathBuf::from(value).join("nocturne")
        }
        _ => home.join(".local/state/nocturne"),
    }
}

fn looks_like_repo(root: &Path) -> bool {
    root.join("install.sh").is_file() && root.join("stow").is_dir()
}

fn root_from_state(state_dir: &Path) -> Option<PathBuf> {
    let file = state_dir.join("root");
    let metadata = fs::symlink_metadata(&file).ok()?;
    if !metadata.is_file() {
        return None;
    }
    let content = fs::read_to_string(file).ok()?;
    let first = content.lines().next().unwrap_or_default().trim();
    if first.is_empty() {
        return None;
    }
    let candidate = PathBuf::from(first);
    looks_like_repo(&candidate).then_some(candidate)
}

fn root_from_exe() -> Option<PathBuf> {
    let exe = env::current_exe().ok()?;
    let mut current = exe.parent()?.to_path_buf();
    for _ in 0..6 {
        if looks_like_repo(&current) {
            return Some(current);
        }
        current = current.parent()?.to_path_buf();
    }
    None
}

pub fn resolve_root(state_dir: &Path) -> PathBuf {
    if let Ok(value) = env::var("NOCTURNE_ROOT") {
        if !value.is_empty() {
            let root = PathBuf::from(&value);
            if looks_like_repo(&root) {
                return root;
            }
            die(&format!(
                "NOCTURNE_ROOT is not a Nocturne checkout: {value}"
            ));
        }
    }
    if let Some(root) = root_from_exe() {
        return root;
    }
    if let Some(root) = root_from_state(state_dir) {
        return root;
    }
    die("install root not found; run setup from the Nocturne repository");
}

pub fn init_runtime(dry_run: bool, skip_packages: bool, retention: u32) {
    let home = home_dir();
    let state_dir = state_dir_for(&home);
    let root = resolve_root(&state_dir);
    let backup_root = state_dir.join("backups");
    let runtime = Runtime {
        root,
        home,
        state_dir,
        backup_root,
        dry_run: AtomicBool::new(dry_run),
        skip_packages: AtomicBool::new(skip_packages),
        retention: AtomicU32::new(retention),
    };
    let _ = RUNTIME.set(runtime);
}

pub fn rt() -> &'static Runtime {
    RUNTIME.get().expect("runtime initialized")
}

pub fn root() -> &'static Path {
    &rt().root
}

pub fn home() -> &'static Path {
    &rt().home
}

pub fn state_dir() -> &'static Path {
    &rt().state_dir
}

pub fn backup_root() -> &'static Path {
    &rt().backup_root
}

pub fn dry_run() -> bool {
    rt().dry_run.load(Ordering::SeqCst)
}

pub fn skip_packages() -> bool {
    rt().skip_packages.load(Ordering::SeqCst)
}

pub fn retention() -> u32 {
    rt().retention.load(Ordering::SeqCst)
}

pub fn set_retention(value: u32) {
    rt().retention.store(value, Ordering::SeqCst);
}

pub fn check_xdg_config_home() {
    if let Ok(value) = env::var("XDG_CONFIG_HOME") {
        if !value.is_empty() {
            let trimmed = value.strip_suffix('/').unwrap_or(&value);
            let expected = format!("{}/.config", home().display());
            if trimmed != expected {
                die(&format!(
                    "XDG_CONFIG_HOME is set to {trimmed}. Nocturne supports the default {expected} only. Unset XDG_CONFIG_HOME or manage the configs manually."
                ));
            }
        }
    }
}

pub fn home_join(rel: &Path) -> PathBuf {
    home().join(rel)
}

pub fn valid_retention(value: &str) -> bool {
    if value.is_empty()
        || value.len() > 6
        || !value.as_bytes()[0].is_ascii_digit()
        || value.as_bytes()[0] == b'0'
    {
        return false;
    }
    value.bytes().all(|byte| byte.is_ascii_digit())
}

pub fn retention_apply_defaults() {
    set_retention(10);
    if let Ok(value) = env::var("NOCTURNE_BACKUP_RETENTION") {
        if !value.is_empty() {
            if !valid_retention(&value) {
                die(&format!(
                    "Backup retention must be a positive integer: {value}"
                ));
            }
            set_retention(value.parse().unwrap());
        }
    }
}

pub fn retention_set(value: &str) {
    if !valid_retention(value) {
        die(&format!(
            "Backup retention must be a positive integer: {value}"
        ));
    }
    set_retention(value.parse().unwrap());
}

pub fn valid_name_token(value: &str) -> bool {
    let mut chars = value.chars();
    let Some(first) = chars.next() else {
        return false;
    };
    if !first.is_ascii_alphanumeric() {
        return false;
    }
    chars.all(|ch| ch.is_ascii_alphanumeric() || matches!(ch, '@' | '.' | '_' | '+' | '-'))
}

pub fn valid_name_or_dash(value: &str) -> bool {
    value == "-" || valid_name_token(value)
}

pub fn validate_rel_path(value: &str) -> bool {
    if value.is_empty()
        || value.starts_with('/')
        || value.ends_with('/')
        || value.contains(['\t', '\n', '\r'])
    {
        return false;
    }
    value
        .split('/')
        .all(|part| !part.is_empty() && part != "." && part != "..")
}

pub fn valid_tab_fields(line: &str, count: usize) -> bool {
    line.matches('\t').count() == count - 1
}
