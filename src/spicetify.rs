use crate::fsutil::{
    atomic_copy, atomic_write, chmod, copy_tree, create_temp_dir, create_temp_file,
    file_contains_line, file_mode, is_dir_nolink, is_file_nolink, is_writable, lexists,
    remove_path, sorted_entries,
};
use crate::output::{err, info, ok, section, warn};
use crate::paths::{dry_run, home, root, state_dir};
use crate::process::{
    capture_stdout, capture_stdout_lossy, command_exists, current_gid, current_uid,
    privilege_command, run_inherit, run_quiet,
};
use std::env;
use std::fs;
use std::path::{Path, PathBuf};

const EXTENSIONS: [&str; 2] = ["adblock.js", "spicy-lyrics.mjs"];
const EXTENSION_URLS: [&str; 2] = [
    "https://raw.githubusercontent.com/rxri/spicetify-extensions/main/adblock/adblock.js",
    "https://raw.githubusercontent.com/Spikerko/spicy-lyrics/main/builds/spicy-lyrics.mjs",
];
const THEME_NAME: &str = "Nocturne";
const THEME_SCHEME: &str = "Nocturne";

pub fn spicetify_dir() -> PathBuf {
    env::var("SPICETIFY_CONFIG")
        .ok()
        .filter(|value| !value.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| home().join(".config/spicetify"))
}

fn spicetify_state_dir() -> PathBuf {
    env::var("SPICETIFY_STATE")
        .ok()
        .filter(|value| !value.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| {
            env::var("XDG_STATE_HOME")
                .ok()
                .filter(|value| !value.is_empty())
                .map(PathBuf::from)
                .unwrap_or_else(|| home().join(".local/state"))
                .join("spicetify")
        })
}

fn backup_dir() -> PathBuf {
    spicetify_state_dir().join("Backup")
}

fn backup_has_spa() -> bool {
    let dir = backup_dir();
    sorted_entries(&dir).iter().any(|path| {
        is_file_nolink(path)
            && path
                .file_name()
                .and_then(|name| name.to_str())
                .map(|name| name.ends_with(".spa"))
                .unwrap_or(false)
    })
}

fn spotify_dir() -> PathBuf {
    env::var("NOCTURNE_SPOTIFY_DIR")
        .ok()
        .filter(|value| !value.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/opt/spotify"))
}

fn spotify_apps_dir() -> PathBuf {
    spotify_dir().join("Apps")
}

fn spotify_prefs_path() -> PathBuf {
    let base = env::var("XDG_CONFIG_HOME")
        .ok()
        .filter(|item| !item.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| home().join(".config"));
    base.join("spotify/prefs")
}

fn package_version(pkg: &str) -> Option<String> {
    let output = capture_stdout("pacman", &["-Q", pkg])?;
    let rest = output.trim().strip_prefix(pkg)?.trim();
    if rest.is_empty() {
        return None;
    }
    let no_epoch = rest.split_once(':').map(|(_, value)| value).unwrap_or(rest);
    let no_pkgrel = no_epoch
        .rsplit_once('-')
        .map(|(value, _)| value)
        .unwrap_or(no_epoch);
    if no_pkgrel.is_empty() {
        None
    } else {
        Some(no_pkgrel.to_string())
    }
}

fn parse_spotify_version(output: &str) -> Option<String> {
    for line in output.lines() {
        let Some(index) = line.find("Spotify version ") else {
            continue;
        };
        let rest = &line[index + "Spotify version ".len()..];
        let token = rest
            .split(|ch: char| ch == ',' || ch.is_whitespace())
            .next()
            .unwrap_or("");
        if !token.is_empty() {
            return Some(token.to_string());
        }
    }
    None
}

fn spotify_version() -> Option<String> {
    let binary = spotify_dir().join("spotify");
    if is_file_nolink(&binary) {
        let path = binary.to_string_lossy().into_owned();
        if let Some((_, stdout, _)) = capture_stdout_lossy(&path, &["--version"]) {
            if let Some(version) = parse_spotify_version(&stdout) {
                return Some(version);
            }
        }
    }
    package_version("spotify")
}

fn spicetify_version() -> Option<String> {
    if let Some(output) = capture_stdout("spicetify", &["-n", "--version"]) {
        if let Some(line) = output.lines().map(str::trim).find(|line| !line.is_empty()) {
            return Some(line.to_string());
        }
    }
    package_version("spicetify-cli")
}

fn config_ini_path() -> PathBuf {
    spicetify_dir().join("config-xpui.ini")
}

fn config_values(section: Option<&str>) -> Vec<(String, String)> {
    let Ok(content) = fs::read_to_string(config_ini_path()) else {
        return Vec::new();
    };
    let mut current: Option<String> = None;
    let mut values = Vec::new();
    for raw in content.lines() {
        let line = raw.trim();
        if line.is_empty() || line.starts_with(';') || line.starts_with('#') {
            continue;
        }
        if line.starts_with('[') && line.ends_with(']') {
            current = Some(line[1..line.len() - 1].trim().to_string());
            continue;
        }
        let Some((key, value)) = line.split_once('=') else {
            continue;
        };
        let key = key.trim();
        let value = value.trim();
        if section.is_none() || current.as_deref() == section {
            values.push((key.to_string(), value.to_string()));
        }
    }
    values
}

fn config_value(section: Option<&str>, key: &str) -> Option<String> {
    config_values(section)
        .into_iter()
        .find(|(name, _)| name == key)
        .map(|(_, value)| value)
        .filter(|value| !value.is_empty())
}

fn backup_metadata() -> (Option<String>, Option<String>) {
    (
        config_value(Some("Backup"), "version"),
        config_value(Some("Backup"), "with"),
    )
}

fn apps_state() -> &'static str {
    let apps = spotify_apps_dir();
    let has_spa = sorted_entries(&apps).iter().any(|path| {
        is_file_nolink(path)
            && path
                .file_name()
                .and_then(|name| name.to_str())
                .map(|name| name.ends_with(".spa"))
                .unwrap_or(false)
    });
    let has_applied = is_dir_nolink(&apps.join("xpui")) || is_dir_nolink(&apps.join("login"));
    match (has_spa, has_applied) {
        (true, true) => "mixed",
        (true, false) => "stock",
        (false, true) => "applied",
        (false, false) => "empty",
    }
}

fn prefs_version(content: &str) -> Option<String> {
    for line in content.lines() {
        if let Some(value) = line.strip_prefix("app.last-launched-version=") {
            return Some(value.trim().to_string());
        }
    }
    None
}

enum PrefsOutcome {
    Seeded(String),
    Updated,
    Present,
    MissingKey,
}

fn prepare_prefs(version: &str) -> Result<PrefsOutcome, String> {
    let path = spotify_prefs_path();
    if lexists(&path) {
        if !is_file_nolink(&path) {
            return Err(format!(
                "Spotify prefs path is not a regular file: {}",
                path.display()
            ));
        }
        let content = fs::read_to_string(&path)
            .map_err(|_| format!("Could not read Spotify prefs: {}", path.display()))?;
        let Some(current) = prefs_version(&content) else {
            return Ok(PrefsOutcome::MissingKey);
        };
        if current == version {
            return Ok(PrefsOutcome::Present);
        }
        let key = "app.last-launched-version=";
        let mut replaced = false;
        let mut updated = String::with_capacity(content.len() + version.len());
        for line in content.split_inclusive('\n') {
            let (body, ending) = if let Some(body) = line.strip_suffix("\r\n") {
                (body, "\r\n")
            } else if let Some(body) = line.strip_suffix('\n') {
                (body, "\n")
            } else {
                (line, "")
            };
            if !replaced && body.starts_with(key) {
                updated.push_str(key);
                updated.push_str(version);
                updated.push_str(ending);
                replaced = true;
            } else {
                updated.push_str(line);
            }
        }
        let mode = file_mode(&path).unwrap_or(0o600) & 0o777;
        atomic_write(&path, updated.as_bytes(), mode)
            .map_err(|_| format!("Could not update Spotify prefs: {}", path.display()))?;
        return Ok(PrefsOutcome::Updated);
    }
    let seed = format!("app.last-launched-version={version}\n");
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).map_err(|_| {
            format!(
                "Could not create Spotify prefs directory: {}",
                parent.display()
            )
        })?;
    }
    atomic_write(&path, seed.as_bytes(), 0o600)
        .map_err(|_| format!("Could not seed Spotify prefs: {}", path.display()))?;
    Ok(PrefsOutcome::Seeded(seed))
}

fn cleanup_seeded_prefs(seed: &str) {
    let path = spotify_prefs_path();
    if fs::read_to_string(&path)
        .map(|content| content == seed)
        .unwrap_or(false)
    {
        let _ = fs::remove_file(&path);
    }
}

fn spotify_dirs_ready() -> bool {
    is_dir_nolink(&spotify_dir()) && is_dir_nolink(&spotify_apps_dir())
}

fn spotify_writable() -> bool {
    spotify_dirs_ready() && is_writable(&spotify_dir()) && is_writable(&spotify_apps_dir())
}

fn ensure_spotify_writable() -> bool {
    if spotify_writable() {
        return true;
    }
    let Some(priv_cmd) = privilege_command() else {
        return false;
    };
    let owner = format!("{}:{}", current_uid(), current_gid());
    run_inherit(
        priv_cmd,
        &[
            "chown".to_string(),
            "-R".to_string(),
            owner,
            spotify_dir().to_string_lossy().into_owned(),
        ],
    )
}

pub struct SpicetifyReport {
    pub applied: bool,
    pub reason: String,
    pub spotify_version: Option<String>,
    pub spicetify_version: Option<String>,
    pub ownership: String,
    pub prefs: String,
    pub backup: String,
}

pub fn report() -> SpicetifyReport {
    let spotify_ver = spotify_version();
    let spicetify_ver = if command_exists("spicetify") {
        spicetify_version()
    } else {
        None
    };
    let dirs = spotify_dirs_ready();
    let writable = dirs && is_writable(&spotify_dir()) && is_writable(&spotify_apps_dir());
    let ownership = if !dirs {
        format!("missing ({})", spotify_dir().display())
    } else if writable {
        "writable".to_string()
    } else {
        "not writable".to_string()
    };
    let prefs_path = spotify_prefs_path();
    let prefs = match fs::read_to_string(&prefs_path) {
        Ok(content) => match prefs_version(&content) {
            Some(value) if spotify_ver.as_deref() == Some(value.as_str()) => "valid".to_string(),
            Some(value) => format!("version {value} does not match installed Spotify"),
            None => "missing app.last-launched-version".to_string(),
        },
        Err(_) => format!("missing ({})", prefs_path.display()),
    };
    let (backup_ver, backup_with) = backup_metadata();
    let backup_exists = backup_has_spa();
    let matching = backup_exists
        && backup_ver.as_deref() == spotify_ver.as_deref()
        && backup_with.as_deref() == spicetify_ver.as_deref()
        && spotify_ver.is_some()
        && spicetify_ver.is_some();
    let backup = if matching {
        "matching".to_string()
    } else if backup_exists || backup_ver.is_some() || backup_with.is_some() {
        "stale".to_string()
    } else {
        "missing".to_string()
    };
    let apps = apps_state();
    let applications = if !command_exists("spicetify") {
        "missing spicetify command".to_string()
    } else if !dirs {
        "Spotify installation not found; install Spotify first".to_string()
    } else if !writable {
        "Spotify files are not writable by the current user".to_string()
    } else if spotify_ver.is_none() {
        "could not determine installed Spotify version".to_string()
    } else if spicetify_ver.is_none() {
        "could not determine Spicetify version".to_string()
    } else if matches!(prefs.as_str(), "valid") {
        match apps {
            "mixed" => {
                "Spotify Apps contains mixed applied and stock files; reinstall Spotify".to_string()
            }
            "empty" => "Spotify Apps is empty; reinstall Spotify".to_string(),
            "stock" => "Spicetify apply needed".to_string(),
            _ if matching => "matching backup and applied applications".to_string(),
            _ if backup_exists => {
                "Spicetify backup is stale; restore and reapply needed".to_string()
            }
            _ => "Spicetify backup is missing; reinstall Spotify".to_string(),
        }
    } else if prefs.starts_with("missing app.") {
        "Spotify prefs has no app.last-launched-version entry".to_string()
    } else if prefs.starts_with("missing (") {
        "Spotify prefs missing".to_string()
    } else {
        "Spotify prefs version does not match installed Spotify".to_string()
    };
    let applied = applications == "matching backup and applied applications";
    SpicetifyReport {
        applied,
        reason: applications,
        spotify_version: spotify_ver,
        spicetify_version: spicetify_ver,
        ownership,
        prefs,
        backup,
    }
}

pub fn print_report(report: &SpicetifyReport) {
    let status = if report.applied { "applied" } else { "pending" };
    info(&format!("Spicetify: {status} ({})", report.reason));
    info(&format!(
        "Spicetify versions: Spotify {}, Spicetify {}",
        report.spotify_version.as_deref().unwrap_or("unknown"),
        report.spicetify_version.as_deref().unwrap_or("unknown")
    ));
    info(&format!(
        "Spotify ownership: {} ({})",
        report.ownership,
        spotify_dir().display()
    ));
    info(&format!(
        "Spotify prefs: {} ({})",
        report.prefs,
        spotify_prefs_path().display()
    ));
    info(&format!("Spicetify backup: {}", report.backup));
}

fn extensions_dir() -> PathBuf {
    spicetify_dir().join("Extensions")
}

fn extensions_backup_dir() -> PathBuf {
    state_dir().join("spicetify-backups/Extensions")
}

fn themes_dir() -> PathBuf {
    spicetify_dir().join("Themes")
}

fn theme_dir() -> PathBuf {
    themes_dir().join(THEME_NAME)
}

fn theme_source() -> PathBuf {
    root().join("data/spicetify/nocturne")
}

fn theme_backup_dir() -> PathBuf {
    state_dir().join("spicetify-backups/Themes")
}

fn theme_backup() -> PathBuf {
    theme_backup_dir().join(THEME_NAME)
}

pub fn noframe_lib() -> PathBuf {
    home().join(".local/lib/nocturne/cef-noframe.so")
}

fn noframe_source() -> PathBuf {
    root().join("data/integration/cef-noframe.c")
}

fn desktop_target() -> PathBuf {
    home().join(".local/share/applications/spotify.desktop")
}

fn desktop_source() -> PathBuf {
    root().join("data/integration/spotify.desktop")
}

fn desktop_backup_dir() -> PathBuf {
    state_dir().join("spotify-backups")
}

fn desktop_backup() -> PathBuf {
    desktop_backup_dir().join("spotify.desktop")
}

fn desktop_owned(path: &Path) -> bool {
    is_file_nolink(path) && file_contains_line(path, "X-Nocturne-Spotify-Noframe=true")
}

fn install_extensions() -> bool {
    let dir = extensions_dir();
    if fs::create_dir_all(&dir).is_err() {
        err(&format!(
            "Could not create Spicetify extension directory: {}",
            dir.display()
        ));
        return false;
    }
    let _ = chmod(&dir, 0o700);
    let Ok(staging) = create_temp_dir(&dir, ".nocturne.") else {
        err("Could not create Spicetify staging directory.");
        return false;
    };
    for (index, ext) in EXTENSIONS.iter().enumerate() {
        let dest = staging.join(ext);
        let dest_str = dest.to_string_lossy().into_owned();
        let downloaded = run_quiet(
            "curl",
            &[
                "--fail".to_string(),
                "--silent".to_string(),
                "--show-error".to_string(),
                "--location".to_string(),
                "--proto".to_string(),
                "=https".to_string(),
                "--tlsv1.2".to_string(),
                "--output".to_string(),
                dest_str,
                EXTENSION_URLS[index].to_string(),
            ],
        );
        let nonempty = fs::metadata(&dest)
            .map(|meta| meta.len() > 0)
            .unwrap_or(false);
        if !downloaded || !nonempty {
            let _ = remove_path(&staging);
            err(&format!(
                "Could not download Spicetify extension {ext} from {}.",
                EXTENSION_URLS[index]
            ));
            return false;
        }
    }
    for ext in EXTENSIONS {
        let dest = dir.join(ext);
        if is_dir_nolink(&dest) {
            let _ = remove_path(&staging);
            err(&format!(
                "Spicetify extension path is a directory: {}",
                dest.display()
            ));
            return false;
        }
        let backup = extensions_backup_dir().join(ext);
        if lexists(&dest)
            && !lexists(&backup)
            && (fs::create_dir_all(extensions_backup_dir()).is_err()
                || copy_tree(&dest, &backup).is_err())
        {
            let _ = remove_path(&staging);
            err(&format!(
                "Could not back up Spicetify extension: {}",
                dest.display()
            ));
            return false;
        }
    }
    for ext in EXTENSIONS {
        let dest = dir.join(ext);
        let staged = staging.join(ext);
        if chmod(&staged, 0o644).is_err() || fs::rename(&staged, &dest).is_err() {
            let _ = remove_path(&staging);
            err(&format!(
                "Could not install Spicetify extension: {}",
                dest.display()
            ));
            return false;
        }
    }
    let _ = remove_path(&staging);
    true
}

fn theme_owned(path: &Path) -> bool {
    is_dir_nolink(path) && is_file_nolink(&path.join(".nocturne"))
}

fn install_theme() -> bool {
    let source = theme_source();
    for file in ["color.ini", "user.css"] {
        if !is_file_nolink(&source.join(file)) {
            err(&format!(
                "Missing Spicetify theme asset: {}",
                source.join(file).display()
            ));
            return false;
        }
    }
    if fs::create_dir_all(themes_dir()).is_err() {
        err(&format!(
            "Could not create Spicetify theme directory: {}",
            themes_dir().display()
        ));
        return false;
    }
    let Ok(staging) = create_temp_dir(&themes_dir(), ".nocturne.") else {
        err("Could not create Spicetify theme staging directory.");
        return false;
    };
    let staged = (|| -> std::io::Result<()> {
        fs::copy(source.join("color.ini"), staging.join("color.ini"))?;
        fs::copy(source.join("user.css"), staging.join("user.css"))?;
        fs::write(staging.join(".nocturne"), format!("{THEME_NAME}\n"))?;
        chmod(&staging.join("color.ini"), 0o644)?;
        chmod(&staging.join("user.css"), 0o644)?;
        chmod(&staging.join(".nocturne"), 0o644)?;
        chmod(&staging, 0o755)?;
        Ok(())
    })();
    if staged.is_err() {
        let _ = remove_path(&staging);
        err(&format!("Could not stage Spicetify theme {THEME_NAME}."));
        return false;
    }
    let target = theme_dir();
    if lexists(&target) {
        let backup = theme_backup();
        if !theme_owned(&target)
            && !lexists(&backup)
            && (fs::create_dir_all(theme_backup_dir()).is_err()
                || copy_tree(&target, &backup).is_err())
        {
            let _ = remove_path(&staging);
            err(&format!(
                "Could not back up Spicetify theme: {}",
                target.display()
            ));
            return false;
        }
    }
    if remove_path(&target).is_err() || fs::rename(&staging, &target).is_err() {
        let _ = remove_path(&staging);
        err(&format!(
            "Could not install Spicetify theme: {}",
            target.display()
        ));
        return false;
    }
    true
}

fn desktop_install() -> bool {
    let source = desktop_source();
    if !is_file_nolink(&source) {
        err(&format!(
            "Missing Spotify desktop entry source: {}",
            source.display()
        ));
        return false;
    }
    let target = desktop_target();
    if is_dir_nolink(&target) {
        err(&format!(
            "Spotify desktop entry path is a directory: {}",
            target.display()
        ));
        return false;
    }
    if lexists(&target)
        && !desktop_owned(&target)
        && !lexists(&desktop_backup())
        && (fs::create_dir_all(desktop_backup_dir()).is_err()
            || atomic_copy(&target, &desktop_backup(), None).is_err())
    {
        err(&format!(
            "Could not back up existing Spotify desktop entry: {}",
            target.display()
        ));
        return false;
    }
    if atomic_copy(&source, &target, Some(0o644)).is_err() {
        err(&format!(
            "Could not install Spotify desktop entry: {}",
            target.display()
        ));
        return false;
    }
    true
}

fn noframe_build() -> bool {
    let source = noframe_source();
    if !is_file_nolink(&source) {
        err(&format!(
            "Missing Spotify no-titlebar shim source: {}",
            source.display()
        ));
        return false;
    }
    let compiler = ["gcc", "cc", "clang"]
        .iter()
        .find(|name| command_exists(name))
        .copied();
    let Some(compiler) = compiler else {
        err("C compiler (gcc or cc) is required to build the Spotify no-titlebar shim.");
        return false;
    };
    let lib = noframe_lib();
    let dir = lib.parent().unwrap_or(Path::new("/")).to_path_buf();
    if fs::create_dir_all(&dir).is_err() {
        err(&format!(
            "Could not create Spotify shim directory: {}",
            dir.display()
        ));
        return false;
    }
    let Ok((temp, _)) = create_temp_file(&dir, ".cef-noframe.") else {
        err("Could not create Spotify shim staging file.");
        return false;
    };
    let built = run_quiet(
        compiler,
        &[
            "-shared",
            "-fPIC",
            "-O2",
            "-Wall",
            "-Wextra",
            "-o",
            &temp.to_string_lossy(),
            &source.to_string_lossy(),
            "-ldl",
        ],
    );
    if !built {
        let _ = fs::remove_file(&temp);
        err("Could not build Spotify no-titlebar shim.");
        return false;
    }
    if chmod(&temp, 0o644).is_err() || fs::rename(&temp, &lib).is_err() {
        let _ = fs::remove_file(&temp);
        err(&format!(
            "Could not install Spotify no-titlebar shim: {}",
            lib.display()
        ));
        return false;
    }
    true
}

pub fn spotify_noframe_remove() -> bool {
    let target = desktop_target();
    let backup = desktop_backup();
    let lib = noframe_lib();
    if dry_run() {
        if desktop_owned(&target) {
            info(&format!("[dry-run] remove {}", target.display()));
        }
        if lexists(&backup) {
            info("[dry-run] restore backed-up Spotify desktop entry");
        }
        if lexists(&lib) {
            info(&format!("[dry-run] remove {}", lib.display()));
        }
        return true;
    }
    let mut restore = false;
    if desktop_owned(&target) {
        if fs::remove_file(&target).is_err() {
            return false;
        }
        restore = true;
    } else if !lexists(&target) {
        restore = true;
    }
    if restore && lexists(&backup) {
        if let Some(parent) = target.parent() {
            if fs::create_dir_all(parent).is_err() {
                return false;
            }
        }
        if copy_tree(&backup, &target).is_err() {
            err(&format!(
                "Could not restore Spotify desktop entry: {}",
                target.display()
            ));
            return false;
        }
        let _ = fs::remove_file(&backup);
        let _ = fs::remove_dir(desktop_backup_dir());
    }
    if lexists(&lib) {
        if fs::remove_file(&lib).is_err() {
            return false;
        }
        if let Some(parent) = lib.parent() {
            let _ = fs::remove_dir(parent);
        }
    }
    true
}

pub fn setup_spicetify() -> bool {
    section("Spicetify");
    let spotify = spotify_dir();
    let prefs = spotify_prefs_path();
    if dry_run() {
        info(&format!(
            "[dry-run] download and install Spicetify extension {} to {}",
            EXTENSIONS[0],
            extensions_dir().join(EXTENSIONS[0]).display()
        ));
        info(&format!(
            "[dry-run] download and install Spicetify extension {} to {}",
            EXTENSIONS[1],
            extensions_dir().join(EXTENSIONS[1]).display()
        ));
        info(&format!(
            "[dry-run] install Spicetify theme {THEME_NAME} to {}",
            theme_dir().display()
        ));
        info(&format!(
            "[dry-run] compile Spotify no-titlebar shim to {}",
            noframe_lib().display()
        ));
        info(&format!(
            "[dry-run] install Spotify launcher override at {}",
            desktop_target().display()
        ));
        if !spotify_writable() {
            let command = privilege_command().unwrap_or("sudo");
            info(&format!(
                "[dry-run] {command} chown -R {}:{} {}",
                current_uid(),
                current_gid(),
                spotify.display()
            ));
        }
        if !lexists(&prefs) {
            info(&format!(
                "[dry-run] seed Spotify prefs at {} with app.last-launched-version mode 600",
                prefs.display()
            ));
        }
        info(&format!(
            "[dry-run] spicetify -n config extensions {} extensions {} current_theme {THEME_NAME} color_scheme {THEME_SCHEME} inject_css 1 inject_theme_js 0 replace_colors 1 prefs_path {} spotify_path {}",
            EXTENSIONS[0],
            EXTENSIONS[1],
            prefs.display(),
            spotify.display()
        ));
        if backup_has_spa() {
            info("[dry-run] spicetify -n apply");
        } else {
            info("[dry-run] spicetify -n backup apply");
        }
        return true;
    }
    if !command_exists("spicetify") {
        if crate::paths::skip_packages() || !crate::packages::is_arch() {
            warn("spicetify is not installed; skipping Spicetify setup.");
            return true;
        }
        err("spicetify command is not available after package installation.");
        return false;
    }
    if !command_exists("curl") {
        err("curl is required to download Spicetify extensions.");
        return false;
    }
    if !install_extensions() || !install_theme() || !noframe_build() || !desktop_install() {
        return false;
    }
    if !spotify_dirs_ready() {
        warn(&format!(
            "Spotify installation not found at {}. Spicetify setup is pending; install Spotify and rerun setup.",
            spotify.display()
        ));
        return true;
    }
    let Some(version) = spotify_version() else {
        warn(&format!(
            "Could not determine the installed Spotify version from {}. Spicetify setup is pending.",
            spotify.display()
        ));
        return true;
    };
    let mut ownership_ok = true;
    if !spotify_writable() {
        if ensure_spotify_writable() && spotify_writable() {
            ok(&format!(
                "Spotify files made writable: {}",
                spotify.display()
            ));
        } else {
            ownership_ok = false;
            warn(&format!(
                "Could not make {} writable with chown. Spicetify setup will continue, but apply is pending.",
                spotify.display()
            ));
        }
    }
    let (seeded, pending_prefs) = match prepare_prefs(&version) {
        Ok(PrefsOutcome::Seeded(content)) => (Some(content), false),
        Ok(PrefsOutcome::Updated | PrefsOutcome::Present) => (None, false),
        Ok(PrefsOutcome::MissingKey) => (None, true),
        Err(message) => {
            warn(&format!("{message}. Spicetify setup is pending."));
            return true;
        }
    };
    let mut args: Vec<String> = vec!["-n".into(), "config".into()];
    for ext in EXTENSIONS {
        args.push("extensions".into());
        args.push(ext.into());
    }
    args.extend(
        [
            "current_theme",
            THEME_NAME,
            "color_scheme",
            THEME_SCHEME,
            "inject_css",
            "1",
            "inject_theme_js",
            "0",
            "replace_colors",
            "1",
        ]
        .map(String::from),
    );
    args.push("prefs_path".into());
    args.push(prefs.to_string_lossy().into_owned());
    args.push("spotify_path".into());
    args.push(spotify.to_string_lossy().into_owned());
    if !run_quiet("spicetify", &args) {
        err("Could not configure Spicetify.");
        return false;
    }
    let Some(configured) = capture_stdout("spicetify", &["-n", "config", "extensions"]) else {
        err("Could not read Spicetify extension configuration.");
        return false;
    };
    for ext in EXTENSIONS {
        if !configured.lines().any(|line| line == ext) {
            err(&format!(
                "Spicetify configuration is missing extension: {ext}"
            ));
            return false;
        }
    }
    let theme_value = capture_stdout("spicetify", &["-n", "config", "current_theme"]);
    if theme_value.as_deref().map(str::trim) != Some(THEME_NAME) {
        err(&format!(
            "Spicetify current_theme is not set to {THEME_NAME}."
        ));
        return false;
    }
    let scheme_value = capture_stdout("spicetify", &["-n", "config", "color_scheme"]);
    if scheme_value.as_deref().map(str::trim) != Some(THEME_SCHEME) {
        err(&format!(
            "Spicetify color_scheme is not set to {THEME_SCHEME}."
        ));
        return false;
    }
    if pending_prefs {
        warn("Spotify prefs has no app.last-launched-version entry; it was left unchanged and Spicetify apply is pending. Launch Spotify once or restore prefs, then rerun setup.");
        return true;
    }
    if !ownership_ok {
        warn("Spicetify extensions and theme are configured, but apply is pending until Spotify files are writable.");
        return true;
    }
    let Some(spicetify_ver) = spicetify_version() else {
        warn("Could not determine the Spicetify version; Spicetify apply is pending.");
        return true;
    };
    let apps = apps_state();
    if apps == "mixed" {
        warn("Spotify Apps contains mixed applied and stock files; reinstall Spotify. Spicetify apply is pending.");
        return true;
    }
    if apps == "empty" {
        warn("Spotify Apps is empty; reinstall Spotify. Spicetify apply is pending.");
        return true;
    }
    let (backup_version, backup_with) = backup_metadata();
    let backup_exists = backup_has_spa();
    let matching = backup_exists
        && backup_version.as_deref() == Some(version.as_str())
        && backup_with.as_deref() == Some(spicetify_ver.as_str());
    let result: Result<(), &'static str> = if matching {
        if run_quiet("spicetify", &["-n", "apply"]) {
            Ok(())
        } else {
            Err("Spicetify apply failed.")
        }
    } else if apps == "stock" {
        if run_quiet("spicetify", &["-n", "backup", "apply"]) {
            Ok(())
        } else {
            Err("Spicetify backup and apply failed.")
        }
    } else if backup_exists {
        if !run_quiet("spicetify", &["-n", "restore", "backup"]) {
            Err("Spicetify restore failed.")
        } else if run_quiet("spicetify", &["-n", "backup", "apply"]) {
            Ok(())
        } else {
            Err("Spicetify backup and apply failed.")
        }
    } else {
        warn("Spotify backup is missing and Spotify Apps has applied files; reinstall Spotify or restore a backup. Spicetify apply is pending.");
        return true;
    };
    if let Err(message) = result {
        if let Some(seed) = &seeded {
            cleanup_seeded_prefs(seed);
        }
        err(message);
        return false;
    }
    ok(&format!(
        "Spicetify extensions ready: {} {}",
        EXTENSIONS[0], EXTENSIONS[1]
    ));
    ok(&format!("Spicetify theme ready: {THEME_NAME}"));
    ok(&format!(
        "Spotify no-titlebar shim ready: {}",
        noframe_lib().display()
    ));
    ok(&format!(
        "Spotify launcher override ready: {}",
        desktop_target().display()
    ));
    true
}
