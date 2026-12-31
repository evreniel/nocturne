use crate::fsutil::{
    copy_tree, create_temp_dir, is_dir_nolink, is_file_nolink, lexists, remove_path, timestamp,
};
use crate::output::{err, info, ok, section, warn};
use crate::paths::{dry_run, root, state_dir};
use crate::process::{privilege_command, run_inherit};
use std::env;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::{Mutex, OnceLock};

const THEME_FILES: [&str; 3] = ["metadata.desktop", "Main.qml", "theme.conf"];
const SDDM_SERVICE: &str = "sddm.service";

fn theme_source() -> PathBuf {
    root().join("data/sddm/nocturne")
}

fn wallpaper_source() -> PathBuf {
    root().join("data/wallpapers/Ellen.png")
}

fn theme_dir() -> PathBuf {
    env::var("NOCTURNE_SDDM_THEME_DIR")
        .ok()
        .filter(|value| !value.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/usr/share/sddm/themes/nocturne"))
}

fn config_dir() -> PathBuf {
    env::var("NOCTURNE_SDDM_CONFIG_DIR")
        .ok()
        .filter(|value| !value.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/etc/sddm.conf.d"))
}

fn config_file() -> PathBuf {
    env::var("NOCTURNE_SDDM_CONFIG_FILE")
        .ok()
        .filter(|value| !value.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| config_dir().join("99-nocturne.conf"))
}

fn backup_root() -> PathBuf {
    state_dir().join("sddm-backups")
}

fn backup_pointer() -> PathBuf {
    state_dir().join("sddm-system.backup")
}

fn created_cell() -> &'static Mutex<Option<PathBuf>> {
    static CREATED: OnceLock<Mutex<Option<PathBuf>>> = OnceLock::new();
    CREATED.get_or_init(|| Mutex::new(None))
}

fn set_created(value: Option<PathBuf>) {
    *created_cell().lock().unwrap() = value;
}

fn created() -> Option<PathBuf> {
    created_cell().lock().unwrap().clone()
}

fn theme_owned() -> bool {
    let dir = theme_dir();
    is_dir_nolink(&dir) && is_file_nolink(&dir.join(".nocturne-theme"))
}

fn config_owned() -> bool {
    let file = config_file();
    if !is_file_nolink(&file) {
        return false;
    }
    fs::read_to_string(&file)
        .map(|content| content.lines().any(|line| line == "# Managed by Nocturne."))
        .unwrap_or(false)
}

fn discard_backup() {
    let Some(snap) = created() else {
        return;
    };
    let _ = remove_path(&snap);
    let _ = fs::remove_dir(backup_root());
    let _ = fs::remove_file(backup_pointer());
    set_created(None);
}

fn sources_valid() -> bool {
    let source = theme_source();
    for file in THEME_FILES {
        if !is_file_nolink(&source.join(file)) {
            err(&format!(
                "SDDM theme source is missing: {}",
                source.join(file).display()
            ));
            return false;
        }
    }
    let wallpaper = wallpaper_source();
    if !is_file_nolink(&wallpaper) {
        err(&format!(
            "SDDM wallpaper source is missing: {}",
            wallpaper.display()
        ));
        return false;
    }
    true
}

fn store_theme_backup(backup: &Path) -> bool {
    let tmp = PathBuf::from(format!("{}.nocturne-new", backup.display()));
    let old = PathBuf::from(format!("{}.nocturne-old", backup.display()));
    let dir = theme_dir();
    let _ = remove_path(&tmp);
    let _ = remove_path(&old);
    if copy_tree(&dir, &tmp).is_err() {
        err(&format!(
            "Could not back up existing SDDM theme: {}",
            dir.display()
        ));
        return false;
    }
    if lexists(backup) && fs::rename(backup, &old).is_err() {
        let _ = remove_path(&tmp);
        err(&format!(
            "Could not rotate existing SDDM theme backup: {}",
            backup.display()
        ));
        return false;
    }
    if fs::rename(&tmp, backup).is_err() {
        if lexists(&old) {
            let _ = fs::rename(&old, backup);
        }
        let _ = remove_path(&tmp);
        err(&format!(
            "Could not store SDDM theme backup: {}",
            backup.display()
        ));
        return false;
    }
    let _ = remove_path(&old);
    true
}

fn store_file_backup(source: &Path, backup: &Path) -> bool {
    let tmp = PathBuf::from(format!("{}.nocturne-new", backup.display()));
    let _ = remove_path(&tmp);
    if copy_tree(source, &tmp).is_err() || fs::rename(&tmp, backup).is_err() {
        let _ = remove_path(&tmp);
        err(&format!(
            "Could not back up existing SDDM configuration: {}",
            source.display()
        ));
        return false;
    }
    true
}

fn backup_existing() -> bool {
    let dir = theme_dir();
    let config = config_file();
    let theme_conflict = lexists(&dir) && !theme_owned();
    let config_conflict = lexists(&config) && !config_owned();
    if !theme_conflict && !config_conflict {
        return true;
    }
    let pointer = backup_pointer();
    let mut snap: Option<PathBuf> = None;
    if is_file_nolink(&pointer) {
        if let Ok(content) = fs::read_to_string(&pointer) {
            let value = content.trim_end_matches(['\n', '\r']).to_string();
            if !value.is_empty() {
                let candidate = PathBuf::from(value);
                if is_dir_nolink(&candidate) {
                    snap = Some(candidate);
                }
            }
        }
    }
    if snap.is_none() {
        let base = backup_root().join(timestamp());
        let mut candidate = base.clone();
        let mut n = 1;
        while lexists(&candidate) {
            candidate = PathBuf::from(format!("{}-{n}", base.display()));
            n += 1;
        }
        if fs::create_dir_all(&candidate).is_err() {
            return false;
        }
        set_created(Some(candidate.clone()));
        if fs::write(&pointer, format!("{}\n", candidate.display())).is_err() {
            return false;
        }
        snap = Some(candidate);
    }
    let snap = snap.unwrap();
    if theme_conflict && !store_theme_backup(&snap.join("theme")) {
        return false;
    }
    if config_conflict && !store_file_backup(&config, &snap.join("99-nocturne.conf")) {
        return false;
    }
    ok(&format!(
        "Backed up existing SDDM files to {}",
        snap.display()
    ));
    true
}

fn rollback(priv_cmd: &str, rb: &Path, theme_existed: bool, config_existed: bool) {
    let dir = theme_dir();
    let config = config_file();
    let _ = run_inherit(priv_cmd, &["rm", "-rf", "--", &dir.to_string_lossy()]);
    if theme_existed && lexists(&rb.join("theme")) {
        let _ = run_inherit(
            priv_cmd,
            &[
                "cp",
                "-a",
                "--",
                &rb.join("theme").to_string_lossy(),
                &dir.to_string_lossy(),
            ],
        );
    }
    let _ = run_inherit(priv_cmd, &["rm", "-f", "--", &config.to_string_lossy()]);
    if config_existed && lexists(&rb.join("config")) {
        let _ = run_inherit(
            priv_cmd,
            &[
                "cp",
                "-a",
                "--",
                &rb.join("config").to_string_lossy(),
                &config.to_string_lossy(),
            ],
        );
    }
    let _ = remove_path(rb);
}

fn install_files(priv_cmd: &str, rb: &Path) -> bool {
    let dir = theme_dir();
    let config = config_file();
    let source = theme_source();
    let mut ok = run_inherit(priv_cmd, &["rm", "-rf", "--", &dir.to_string_lossy()]);
    if ok {
        ok = run_inherit(
            priv_cmd,
            &["install", "-d", "-m", "755", "--", &dir.to_string_lossy()],
        );
    }
    for file in THEME_FILES {
        if !ok {
            break;
        }
        ok = run_inherit(
            priv_cmd,
            &[
                "install",
                "-m",
                "644",
                "--",
                &source.join(file).to_string_lossy(),
                &dir.join(file).to_string_lossy(),
            ],
        );
    }
    if ok {
        ok = run_inherit(
            priv_cmd,
            &[
                "install",
                "-m",
                "644",
                "--",
                &wallpaper_source().to_string_lossy(),
                &dir.join("Ellen.png").to_string_lossy(),
            ],
        );
    }
    if ok {
        ok = run_inherit(
            priv_cmd,
            &[
                "install",
                "-m",
                "644",
                "--",
                &rb.join("marker").to_string_lossy(),
                &dir.join(".nocturne-theme").to_string_lossy(),
            ],
        );
    }
    if ok {
        ok = run_inherit(
            priv_cmd,
            &[
                "install",
                "-d",
                "-m",
                "755",
                "--",
                &config_dir().to_string_lossy(),
            ],
        );
    }
    if ok {
        ok = run_inherit(
            priv_cmd,
            &[
                "install",
                "-m",
                "644",
                "--",
                &rb.join("new-config").to_string_lossy(),
                &config.to_string_lossy(),
            ],
        );
    }
    if ok {
        ok = run_inherit(priv_cmd, &["systemctl", "enable", SDDM_SERVICE]);
    }
    ok
}

pub fn sddm_setup() -> bool {
    section("Display Manager");
    if !sources_valid() {
        return false;
    }
    let dir = theme_dir();
    let config = config_file();
    if dry_run() {
        info(&format!(
            "[dry-run] install SDDM theme to {}",
            dir.display()
        ));
        info(&format!(
            "[dry-run] write SDDM theme selection to {}",
            config.display()
        ));
        info(&format!("[dry-run] systemctl enable {SDDM_SERVICE}"));
        return true;
    }
    let Some(priv_cmd) = privilege_command() else {
        err("Neither sudo nor doas is available. SDDM theme and service could not be installed.");
        return false;
    };
    if fs::create_dir_all(state_dir()).is_err() {
        return false;
    }
    let Ok(rb) = create_temp_dir(state_dir(), ".sddm.") else {
        return false;
    };
    let mut theme_existed = false;
    let mut config_existed = false;
    if lexists(&dir) {
        if copy_tree(&dir, &rb.join("theme")).is_err() {
            let _ = remove_path(&rb);
            return false;
        }
        theme_existed = true;
    }
    if lexists(&config) {
        if copy_tree(&config, &rb.join("config")).is_err() {
            let _ = remove_path(&rb);
            return false;
        }
        config_existed = true;
    }
    set_created(None);
    if !backup_existing() {
        discard_backup();
        let _ = remove_path(&rb);
        return false;
    }
    if fs::write(rb.join("marker"), "Nocturne SDDM theme\n").is_err()
        || fs::write(
            rb.join("new-config"),
            "# Managed by Nocturne.\n[Theme]\nCurrent=nocturne\n",
        )
        .is_err()
    {
        discard_backup();
        let _ = remove_path(&rb);
        return false;
    }
    if !install_files(priv_cmd, &rb) {
        err(&format!(
            "Could not install the SDDM theme or enable {SDDM_SERVICE}. Rolling back."
        ));
        rollback(priv_cmd, &rb, theme_existed, config_existed);
        discard_backup();
        return false;
    }
    let _ = remove_path(&rb);
    ok(&format!("SDDM theme installed: {}", dir.display()));
    ok(&format!("SDDM service enabled: {SDDM_SERVICE}"));
    true
}

pub fn sddm_remove() -> bool {
    let dir = theme_dir();
    let config = config_file();
    let pointer = backup_pointer();
    if dry_run() {
        if theme_owned() || config_owned() || is_file_nolink(&pointer) {
            info("[dry-run] remove Nocturne SDDM theme and configuration");
        }
        return true;
    }
    if !theme_owned() && !config_owned() && !is_file_nolink(&pointer) {
        return true;
    }
    let Some(priv_cmd) = privilege_command() else {
        warn(
            "Neither sudo nor doas is available; SDDM theme and configuration were left in place.",
        );
        return true;
    };
    if config_owned() && !run_inherit(priv_cmd, &["rm", "-f", "--", &config.to_string_lossy()]) {
        return false;
    }
    if theme_owned() && !run_inherit(priv_cmd, &["rm", "-rf", "--", &dir.to_string_lossy()]) {
        return false;
    }
    if is_file_nolink(&pointer) {
        let mut snap: Option<PathBuf> = None;
        if let Ok(content) = fs::read_to_string(&pointer) {
            let value = content.trim_end_matches(['\n', '\r']).to_string();
            if !value.is_empty() {
                let candidate = PathBuf::from(value);
                if is_dir_nolink(&candidate) {
                    snap = Some(candidate);
                }
            }
        }
        if let Some(snap) = snap {
            if lexists(&snap.join("theme")) && !lexists(&dir) {
                if let Some(parent) = dir.parent() {
                    if !run_inherit(
                        priv_cmd,
                        &[
                            "install",
                            "-d",
                            "-m",
                            "755",
                            "--",
                            &parent.to_string_lossy(),
                        ],
                    ) {
                        return false;
                    }
                }
                if !run_inherit(
                    priv_cmd,
                    &[
                        "cp",
                        "-a",
                        "--",
                        &snap.join("theme").to_string_lossy(),
                        &dir.to_string_lossy(),
                    ],
                ) {
                    return false;
                }
            }
            if lexists(&snap.join("99-nocturne.conf")) && !lexists(&config) {
                if !run_inherit(
                    priv_cmd,
                    &[
                        "install",
                        "-d",
                        "-m",
                        "755",
                        "--",
                        &config_dir().to_string_lossy(),
                    ],
                ) {
                    return false;
                }
                if !run_inherit(
                    priv_cmd,
                    &[
                        "cp",
                        "-a",
                        "--",
                        &snap.join("99-nocturne.conf").to_string_lossy(),
                        &config.to_string_lossy(),
                    ],
                ) {
                    return false;
                }
            }
            let _ = remove_path(&snap);
        }
        let _ = fs::remove_file(&pointer);
        let _ = fs::remove_dir(backup_root());
    }
    ok("Removed Nocturne SDDM theme and configuration.");
    true
}
