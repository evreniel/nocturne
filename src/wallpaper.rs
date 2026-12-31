use crate::fsutil::{
    chmod, copy_tree, create_temp_file, file_mode, is_dir_nolink, is_file_nolink, lexists,
    resolve_path, symlink_target,
};
use crate::output::{err, info, ok, warn};
use crate::paths::{dry_run, home, root};
use crate::process::{command_exists, run_quiet};
use std::collections::HashSet;
use std::env;
use std::fs;
use std::io::{Read, Write};
use std::path::{Path, PathBuf};

pub fn wallpaper_asset() -> PathBuf {
    root().join("data/wallpapers/Ellen.png")
}

pub fn wallpaper_path() -> PathBuf {
    home().join("Pictures/Wallpapers/Ellen.png")
}

pub fn wallpaper_video_asset() -> PathBuf {
    root().join("data/wallpapers/Ellen.mp4")
}

pub fn wallpaper_video_path() -> PathBuf {
    home().join("Pictures/Wallpapers/Ellen.mp4")
}

fn noctalia_state_home() -> PathBuf {
    if let Ok(value) = env::var("NOCTALIA_STATE_HOME") {
        if !value.is_empty() {
            return PathBuf::from(value);
        }
    }
    if let Ok(value) = env::var("XDG_STATE_HOME") {
        if !value.is_empty() {
            return PathBuf::from(value);
        }
    }
    home().join(".local/state")
}

pub fn wallpaper_mpvpaper_state() -> PathBuf {
    noctalia_state_home().join("noctalia/mpvpaper")
}

fn install_wallpaper_file(
    asset: &Path,
    dest: &Path,
    kind: &str,
    dry_message: &str,
    copy_error: &str,
) -> bool {
    if !is_file_nolink(asset) {
        err(&format!("{kind} asset not found: {}", asset.display()));
        return false;
    }
    let dir = dest.parent().unwrap_or(Path::new("/")).to_path_buf();
    if dry_run() {
        info(dry_message);
        return true;
    }
    if is_dir_nolink(dest) {
        err(&format!(
            "{kind} destination is a directory: {}",
            dest.display()
        ));
        return false;
    }
    if fs::create_dir_all(&dir).is_err() {
        err(&format!(
            "Could not create {kind} directory: {}",
            dir.display()
        ));
        return false;
    }
    let prefix = format!(
        ".{}.",
        dest.file_name()
            .map(|name| name.to_string_lossy().into_owned())
            .unwrap_or_default()
    );
    let Ok((temp, mut file)) = create_temp_file(&dir, &prefix) else {
        err(&format!(
            "Could not create a temporary {kind} file under {}.",
            dir.display()
        ));
        return false;
    };
    let copied = (|| {
        let mut input = fs::File::open(asset)?;
        let mut buffer = [0u8; 65536];
        loop {
            let read = input.read(&mut buffer)?;
            if read == 0 {
                break;
            }
            file.write_all(&buffer[..read])?;
        }
        file.flush()?;
        drop(file);
        chmod(&temp, 0o644)?;
        fs::rename(&temp, dest)
    })();
    if copied.is_err() {
        let _ = fs::remove_file(&temp);
        err(copy_error);
        return false;
    }
    true
}

pub fn wallpaper_install() -> bool {
    crate::output::section("Wallpaper");
    let dest = wallpaper_path();
    let installed = install_wallpaper_file(
        &wallpaper_asset(),
        &dest,
        "Default wallpaper",
        &format!("[dry-run] install default wallpaper to {}", dest.display()),
        &format!(
            "Could not copy the default wallpaper to {}.",
            dest.display()
        ),
    );
    if installed && !dry_run() {
        ok(&format!("Default wallpaper installed: {}", dest.display()));
    }
    installed
}

pub fn wallpaper_sync_noctalia_after_setup() {
    let target = wallpaper_path();
    if dry_run() {
        info(&format!(
            "[dry-run] set Noctalia default wallpaper to {}",
            target.display()
        ));
        return;
    }
    let has_noctalia = command_exists("noctalia");
    let mut applied = false;
    if has_noctalia
        && run_quiet(
            "noctalia",
            &[
                "msg".to_string(),
                "wallpaper-set".to_string(),
                target.to_string_lossy().into_owned(),
            ],
        )
    {
        applied = true;
    }
    if applied {
        ok(&format!(
            "Noctalia wallpaper applied: {}.",
            target.display()
        ));
    } else if has_noctalia {
        info("Noctalia is not running or did not accept wallpaper-set; default wallpaper applies on the next start.");
    } else {
        info("Noctalia command not found; default wallpaper applies when Noctalia is installed.");
    }
}

pub fn wallpaper_video_install() -> bool {
    let dest = wallpaper_video_path();
    let installed = install_wallpaper_file(
        &wallpaper_video_asset(),
        &dest,
        "Animated wallpaper",
        &format!("[dry-run] install animated wallpaper to {}", dest.display()),
        &format!(
            "Could not copy the animated wallpaper to {}.",
            dest.display()
        ),
    );
    if installed && !dry_run() {
        ok(&format!("Animated wallpaper installed: {}", dest.display()));
    }
    installed
}

fn escape_json_string(value: &str) -> String {
    value.replace('\\', "\\\\").replace('"', "\\\"")
}

pub fn wallpaper_mpvpaper_assign() -> bool {
    let dir = wallpaper_mpvpaper_state();
    let file = dir.join("assignments.json");
    let path = escape_json_string(&wallpaper_video_path().to_string_lossy());
    if dry_run() {
        info(&format!(
            "[dry-run] write mpvpaper default assignment for {}",
            wallpaper_video_path().display()
        ));
        return true;
    }
    if symlink_target(&dir).is_some() || (lexists(&dir) && !is_dir_nolink(&dir)) {
        err(&format!(
            "mpvpaper state path is not a real directory: {}",
            dir.display()
        ));
        return false;
    }
    if fs::create_dir_all(&dir).is_err() {
        err(&format!(
            "Could not create mpvpaper state directory: {}",
            dir.display()
        ));
        return false;
    }
    let content = format!(
        "{{\n  \"assignments\": {{\n    \"*\": \"{path}\"\n  }},\n  \"lastAssignments\": {{\n    \"*\": \"{path}\"\n  }},\n  \"launchedAsSystemd\": {{}}\n}}\n"
    );
    let Ok((temp, mut handle)) = create_temp_file(&dir, ".assignments.json.") else {
        err("Could not create a temporary mpvpaper assignment file.");
        return false;
    };
    let result = (|| {
        handle.write_all(content.as_bytes())?;
        handle.flush()?;
        drop(handle);
        chmod(&temp, 0o644)?;
        fs::rename(&temp, &file)
    })();
    if result.is_err() {
        let _ = fs::remove_file(&temp);
        err(&format!(
            "Could not write mpvpaper assignment file: {}",
            file.display()
        ));
        return false;
    }
    ok(&format!(
        "mpvpaper animated wallpaper assigned: {}",
        wallpaper_video_path().display()
    ));
    true
}

fn canonical_key(raw: &str) -> String {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return String::new();
    }
    let mut segments: Vec<String> = Vec::new();
    let mut segment = String::new();
    let mut quote: Option<char> = None;
    for ch in trimmed.chars() {
        if let Some(active) = quote {
            if ch == active {
                quote = None;
            } else {
                segment.push(ch);
            }
        } else if ch == '"' || ch == '\'' {
            quote = Some(ch);
        } else if ch == '.' {
            let item = segment.trim();
            if item.is_empty() {
                return String::new();
            }
            segments.push(item.to_string());
            segment.clear();
        } else {
            segment.push(ch);
        }
    }
    if quote.is_some() {
        return String::new();
    }
    let item = segment.trim();
    if item.is_empty() {
        return String::new();
    }
    segments.push(item.to_string());
    segments.join("\u{1c}")
}

fn header_path(line: &str) -> String {
    let mut value = line.trim_start().to_string();
    if let Some(rest) = value.strip_prefix("[[") {
        let mut s = rest.to_string();
        let bytes = s.as_bytes();
        let mut index = 0;
        while index + 1 < bytes.len() {
            if bytes[index] == b']' && bytes[index + 1] == b']' {
                let tail = &s[index + 2..];
                let trimmed = tail.trim_start();
                if trimmed.is_empty() || trimmed.starts_with('#') {
                    s.truncate(index);
                    break;
                }
            }
            index += 1;
        }
        return canonical_key(&s);
    }
    if let Some(rest) = value.strip_prefix('[') {
        let mut s = rest.to_string();
        let bytes = s.as_bytes();
        for index in 0..bytes.len() {
            if bytes[index] == b']' {
                let tail = &s[index + 1..];
                let trimmed = tail.trim_start();
                if trimmed.is_empty() || trimmed.starts_with('#') {
                    s.truncate(index);
                    break;
                }
            }
        }
        return canonical_key(&s);
    }
    let _ = &mut value;
    String::new()
}

fn key_path(line: &str) -> String {
    match line.split_once('=') {
        Some((key, _)) => canonical_key(key),
        None => String::new(),
    }
}

fn is_wallpaper_table(line: &str) -> bool {
    let mut value = line.trim_start();
    if let Some(index) = value.find('#') {
        value = &value[..index];
    }
    let value = value.trim_end();
    if value.len() < 2 || !value.starts_with('[') || !value.ends_with(']') {
        return false;
    }
    let start = value.bytes().take_while(|byte| *byte == b'[').count();
    let end = value.bytes().rev().take_while(|byte| *byte == b']').count();
    if start + end > value.len() {
        let inner = value.trim_matches(|ch| ch == '[' || ch == ']');
        return wallpaper_table_name(inner);
    }
    let inner = &value[start..value.len() - end];
    wallpaper_table_name(inner)
}

fn wallpaper_table_name(inner: &str) -> bool {
    let Some(rest) = inner.strip_prefix("wallpaper.") else {
        return false;
    };
    rest == "default"
        || rest == "last"
        || rest == "favorite"
        || rest == "monitors"
        || rest.starts_with("monitors.")
}

fn is_path_assignment(line: &str) -> bool {
    let trimmed = line.trim_start();
    match trimmed.strip_prefix("path") {
        Some(rest) => rest.trim_start().starts_with('='),
        None => false,
    }
}

fn filter_noctalia_settings(shipped: &str, target: &str) -> String {
    let mut declared: HashSet<(String, String)> = HashSet::new();
    let mut table = String::new();
    for line in shipped.lines() {
        let trimmed = line.trim_start();
        if trimmed.is_empty() || trimmed.starts_with('#') {
            continue;
        }
        if trimmed.starts_with('[') {
            table = header_path(line);
            continue;
        }
        let key = key_path(line);
        if !table.is_empty() && !key.is_empty() {
            declared.insert((table.clone(), key));
        }
    }
    let mut out = String::new();
    let mut table = String::new();
    let mut wallpaper = false;
    for line in target.lines() {
        let trimmed = line.trim_start();
        if trimmed.starts_with('[') {
            table = header_path(line);
            wallpaper = is_wallpaper_table(line);
            out.push_str(line);
            out.push('\n');
            continue;
        }
        if !trimmed.is_empty() && !trimmed.starts_with('#') {
            let key = key_path(line);
            if !key.is_empty() && declared.contains(&(table.clone(), key)) {
                continue;
            }
            if wallpaper && is_path_assignment(line) {
                continue;
            }
        }
        out.push_str(line);
        out.push('\n');
    }
    out
}

pub fn noctalia_clear_state_overrides() -> bool {
    if dry_run() {
        return true;
    }
    let config = home().join(".config/nocturne/noctalia/config.toml");
    let file = noctalia_state_home().join("noctalia/settings.toml");
    if !config.is_file() {
        warn(&format!(
            "Shipped Noctalia config not found: {}",
            config.display()
        ));
        return false;
    }
    if !lexists(&file) {
        return true;
    }
    let target = if symlink_target(&file).is_some() {
        let resolved = resolve_path(&file);
        if !resolved.exists() {
            warn(&format!(
                "Noctalia settings symlink is broken: {}",
                file.display()
            ));
            return false;
        }
        resolved
    } else {
        file.clone()
    };
    if !target.is_file() {
        warn(&format!(
            "Noctalia settings path is not a regular file: {}",
            file.display()
        ));
        return false;
    }
    let dir = target.parent().unwrap_or(Path::new("/")).to_path_buf();
    let Ok((temp, _)) = create_temp_file(&dir, ".settings.toml.") else {
        warn(&format!(
            "Could not create a temporary file for {}.",
            target.display()
        ));
        return false;
    };
    let shipped = fs::read_to_string(&config).unwrap_or_default();
    let current = match fs::read_to_string(&target) {
        Ok(value) => value,
        Err(_) => {
            let _ = fs::remove_file(&temp);
            warn(&format!(
                "Could not update Noctalia settings: {}",
                target.display()
            ));
            return false;
        }
    };
    let filtered = filter_noctalia_settings(&shipped, &current);
    if fs::write(&temp, filtered.as_bytes()).is_err() {
        let _ = fs::remove_file(&temp);
        warn(&format!(
            "Could not update Noctalia settings: {}",
            target.display()
        ));
        return false;
    }
    if filtered.as_bytes() == current.as_bytes() {
        let _ = fs::remove_file(&temp);
        return true;
    }
    let mode = file_mode(&target).unwrap_or(0o644);
    if chmod(&temp, mode).is_err() && chmod(&temp, 0o644).is_err() {
        let _ = fs::remove_file(&temp);
        warn("Could not set permissions on the temporary Noctalia settings file.");
        return false;
    }
    if fs::rename(&temp, &target).is_err() {
        let _ = fs::remove_file(&temp);
        warn(&format!(
            "Could not replace Noctalia settings: {}",
            target.display()
        ));
        return false;
    }
    if command_exists("noctalia") {
        let _ = run_quiet("noctalia", &["msg", "config-reload"]);
    }
    true
}

pub fn wallpaper_focus_bin() -> PathBuf {
    home().join(".local/bin/nocturne-wallpaper-focus")
}

fn find_focus_binary() -> Option<PathBuf> {
    if let Ok(value) = env::var("NOCTURNE_WALLPAPER_FOCUS_BIN") {
        if !value.is_empty() {
            let path = PathBuf::from(value);
            if is_file_nolink(&path) {
                return Some(path);
            }
        }
    }
    let exe = env::current_exe().ok()?;
    let mut dir = exe.parent()?.to_path_buf();
    for _ in 0..4 {
        let candidate = dir.join("nocturne-wallpaper-focus");
        if is_file_nolink(&candidate) {
            return Some(candidate);
        }
        let release = dir.join("release/nocturne-wallpaper-focus");
        if is_file_nolink(&release) {
            return Some(release);
        }
        dir = dir.parent()?.to_path_buf();
    }
    None
}

fn install_focus_binary() -> bool {
    let dest = wallpaper_focus_bin();
    let dir = dest.parent().unwrap_or(Path::new("/")).to_path_buf();
    if fs::create_dir_all(&dir).is_err() {
        err(&format!(
            "Could not create wallpaper focus daemon directory: {}",
            dir.display()
        ));
        return false;
    }
    let Ok((temp, _)) = create_temp_file(&dir, ".nocturne-wallpaper-focus.") else {
        err("Could not create wallpaper focus daemon staging file.");
        return false;
    };
    let built = if let Some(binary) = find_focus_binary() {
        copy_tree(&binary, &temp).is_ok()
    } else {
        let source = root().join("src/bin/nocturne-wallpaper-focus.rs");
        if !is_file_nolink(&source) {
            err(&format!(
                "Missing wallpaper focus daemon source: {}",
                source.display()
            ));
            let _ = fs::remove_file(&temp);
            return false;
        }
        let mut compiler = if command_exists("rustc") {
            Some("rustc".to_string())
        } else {
            None
        };
        if compiler.is_none()
            && command_exists("rustup")
            && run_quiet("rustup", &["default", "stable"])
            && command_exists("rustc")
        {
            compiler = Some("rustc".to_string());
        }
        let Some(compiler) = compiler else {
            err("Rust compiler (rustc) is required to build the wallpaper focus daemon.");
            let _ = fs::remove_file(&temp);
            return false;
        };
        run_quiet(
            &compiler,
            &[
                "--edition".to_string(),
                "2021".to_string(),
                "-O".to_string(),
                "-C".to_string(),
                "strip=symbols".to_string(),
                "-o".to_string(),
                temp.to_string_lossy().into_owned(),
                source.to_string_lossy().into_owned(),
            ],
        )
    };
    if !built {
        let _ = fs::remove_file(&temp);
        err("Could not build wallpaper focus daemon.");
        return false;
    }
    if chmod(&temp, 0o755).is_err() || fs::rename(&temp, &dest).is_err() {
        let _ = fs::remove_file(&temp);
        err(&format!(
            "Could not install wallpaper focus daemon: {}",
            dest.display()
        ));
        return false;
    }
    true
}

pub fn wallpaper_focus_setup() -> bool {
    if dry_run() {
        info(&format!(
            "[dry-run] compile wallpaper focus daemon to {}",
            wallpaper_focus_bin().display()
        ));
        return true;
    }
    if !install_focus_binary() {
        return false;
    }
    ok(&format!(
        "Wallpaper focus daemon ready: {}",
        wallpaper_focus_bin().display()
    ));
    true
}

pub fn wallpaper_focus_remove() -> bool {
    let bin = wallpaper_focus_bin();
    if dry_run() {
        if lexists(&bin) {
            info(&format!("[dry-run] remove {}", bin.display()));
        }
        return true;
    }
    if lexists(&bin) {
        if fs::remove_file(&bin).is_err() {
            return false;
        }
        if let Some(parent) = bin.parent() {
            let _ = fs::remove_dir(parent);
        }
    }
    true
}
