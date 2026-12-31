use crate::fsutil::{
    atomic_copy, chmod, copy_tree, create_temp_dir, create_temp_file, file_contains_line,
    is_dir_nolink, is_file_nolink, lexists, remove_path, sorted_entries,
};
use crate::output::{err, info, ok, section, warn};
use crate::paths::{dry_run, home, root, state_dir};
use crate::process::{capture_stdout, command_exists, run_quiet};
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

fn backup_ready() -> bool {
    let dir = spicetify_state_dir().join("Backup");
    is_dir_nolink(&dir) && !sorted_entries(&dir).is_empty()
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

fn prefs_path() -> String {
    let config = spicetify_dir().join("config-xpui.ini");
    let mut value = String::new();
    if let Ok(content) = fs::read_to_string(&config) {
        for line in content.lines() {
            let trimmed = line.trim_start();
            let Some(rest) = trimmed.strip_prefix("prefs_path") else {
                continue;
            };
            let rest = rest.trim_start();
            let Some(rest) = rest.strip_prefix('=') else {
                continue;
            };
            value = rest.trim_end_matches(['\r', ' ', '\t']).to_string();
            break;
        }
    }
    if value.is_empty() {
        let base = env::var("XDG_CONFIG_HOME")
            .ok()
            .filter(|item| !item.is_empty())
            .map(PathBuf::from)
            .unwrap_or_else(|| home().join(".config"));
        base.join("spotify/prefs").to_string_lossy().into_owned()
    } else {
        value.replace("$HOME", &home().to_string_lossy())
    }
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
        info(&format!(
            "[dry-run] spicetify -n config extensions {} extensions {} current_theme {THEME_NAME} color_scheme {THEME_SCHEME} inject_css 1 inject_theme_js 0 replace_colors 1",
            EXTENSIONS[0], EXTENSIONS[1]
        ));
        if backup_ready() {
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
    if !run_quiet("spicetify", &args) {
        err("Could not configure Spicetify.");
        return false;
    }
    let Some(configured) = capture_stdout("spicetify", &["config", "extensions"]) else {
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
    let theme_value = capture_stdout("spicetify", &["config", "current_theme"]);
    if theme_value.as_deref().map(str::trim) != Some(THEME_NAME) {
        err(&format!(
            "Spicetify current_theme is not set to {THEME_NAME}."
        ));
        return false;
    }
    let scheme_value = capture_stdout("spicetify", &["config", "color_scheme"]);
    if scheme_value.as_deref().map(str::trim) != Some(THEME_SCHEME) {
        err(&format!(
            "Spicetify color_scheme is not set to {THEME_SCHEME}."
        ));
        return false;
    }
    let prefs = prefs_path();
    if prefs.is_empty() || !Path::new(&prefs).is_file() {
        warn("Spotify has not been launched yet; Spicetify extensions and theme are configured but not applied. Launch Spotify, quit it, then rerun setup.");
        return true;
    }
    if backup_ready() {
        if !run_quiet("spicetify", &["-n", "apply"]) {
            err("Spicetify apply failed.");
            return false;
        }
    } else if !run_quiet("spicetify", &["-n", "backup", "apply"]) {
        err("Spicetify backup and apply failed.");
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
