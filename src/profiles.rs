use crate::fsutil::{atomic_write, is_readable};
use crate::output::{die, info, ok, section};
use crate::paths::{dry_run, home, retention, retention_set};
use std::fs;
use std::path::{Path, PathBuf};

pub fn profiles_file() -> PathBuf {
    home().join(".config/nocturne/install.conf")
}

pub fn profile_valid_name(name: &str) -> bool {
    let mut bytes = name.bytes();
    match bytes.next() {
        Some(first) if first.is_ascii_alphanumeric() => {}
        _ => return false,
    }
    bytes.all(|byte| byte.is_ascii_alphanumeric() || matches!(byte, b'.' | b'_' | b'-'))
}

fn valid_retention(value: &str) -> bool {
    !value.is_empty()
        && value.len() <= 6
        && value.as_bytes()[0].is_ascii_digit()
        && value.as_bytes()[0] != b'0'
        && value.bytes().all(|byte| byte.is_ascii_digit())
}

// Returns Ok(retention), Err(2) for invalid profile/file, Err(1) for not found.
pub fn profile_read(name: &str) -> Result<u32, i32> {
    let file = profiles_file();
    if !profile_valid_name(name) {
        return Err(2);
    }
    if !is_readable(&file) {
        return Err(1);
    }
    let content = fs::read_to_string(&file).map_err(|_| 2)?;
    let mut current = String::new();
    let mut found = false;
    let mut retention_value: u32 = 10;
    let mut seen_retention = false;
    for raw in content.lines() {
        let line = raw.trim_end_matches('\r');
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        if line.starts_with('[') {
            let Some(inner) = line
                .strip_prefix("[profile ")
                .and_then(|value| value.strip_suffix(']'))
            else {
                return Err(2);
            };
            if inner.contains(']') || !profile_valid_name(inner) {
                return Err(2);
            }
            current = inner.to_string();
            if current == name {
                if found {
                    return Err(2);
                }
                found = true;
            }
            continue;
        }
        if current != name || !found {
            continue;
        }
        let Some((key, value)) = line.split_once('=') else {
            return Err(2);
        };
        if value.contains('\t') || value.contains('\r') {
            return Err(2);
        }
        match key {
            "backup_retention" => {
                if seen_retention || !valid_retention(value) {
                    return Err(2);
                }
                retention_value = value.parse().map_err(|_| 2)?;
                seen_retention = true;
            }
            "packages" | "components" | "aur_helper" => {}
            _ => return Err(2),
        }
    }
    if !found {
        return Err(1);
    }
    Ok(retention_value)
}

pub fn profile_load(name: &str) {
    if !profile_valid_name(name) {
        die(&format!("Invalid profile name: {name}"));
    }
    match profile_read(name) {
        Ok(value) => retention_set(&value.to_string()),
        Err(_) => die(&format!(
            "Install profile not found or invalid: {name} ({})",
            profiles_file().display()
        )),
    }
}

fn profile_write_filtered(name: &str, dest: &Path) -> bool {
    if !profile_valid_name(name) {
        return false;
    }
    let mut out = String::new();
    let file = profiles_file();
    if is_readable(&file) {
        let Ok(content) = fs::read_to_string(&file) else {
            return false;
        };
        let mut skip = false;
        let mut wrote = false;
        for raw in content.lines() {
            let line = raw.trim_end_matches('\r');
            if let Some(inner) = line
                .strip_prefix("[profile ")
                .and_then(|value| value.strip_suffix(']'))
            {
                skip = inner == name;
            }
            if skip {
                continue;
            }
            if !wrote && line.is_empty() {
                continue;
            }
            out.push_str(line);
            out.push('\n');
            wrote = true;
        }
    }
    atomic_write(dest, out.as_bytes(), 0o644).is_ok()
}

pub fn profile_save(name: &str) -> bool {
    if !profile_valid_name(name) {
        die(&format!("Invalid profile name: {name}"));
    }
    let file = profiles_file();
    if dry_run() {
        info(&format!(
            "[dry-run] save profile {name} to {}",
            file.display()
        ));
        return true;
    }
    let Some(parent) = file.parent() else {
        return false;
    };
    if fs::create_dir_all(parent).is_err() {
        return false;
    }
    let Ok((tmp, _)) = crate::fsutil::create_temp_file(parent, ".install.conf.") else {
        return false;
    };
    if !profile_write_filtered(name, &tmp) {
        let _ = fs::remove_file(&tmp);
        return false;
    }
    let existing = fs::read(&tmp).unwrap_or_default();
    let mut content = existing;
    if !content.is_empty() {
        content.push(b'\n');
    }
    content.extend_from_slice(
        format!("[profile {name}]\nbackup_retention={}\n", retention()).as_bytes(),
    );
    if atomic_write(&tmp, &content, 0o644).is_err() || fs::rename(&tmp, &file).is_err() {
        let _ = fs::remove_file(&tmp);
        return false;
    }
    true
}

pub fn profile_delete(name: &str) -> bool {
    if !profile_valid_name(name) {
        die(&format!("Invalid profile name: {name}"));
    }
    if profile_read(name).is_err() {
        die(&format!("Install profile not found: {name}"));
    }
    let file = profiles_file();
    if dry_run() {
        info(&format!(
            "[dry-run] delete profile {name} from {}",
            file.display()
        ));
        return true;
    }
    let Some(parent) = file.parent() else {
        return false;
    };
    let Ok((tmp, _)) = crate::fsutil::create_temp_file(parent, ".install.conf.") else {
        return false;
    };
    if !profile_write_filtered(name, &tmp) {
        let _ = fs::remove_file(&tmp);
        return false;
    }
    if fs::rename(&tmp, &file).is_err() {
        let _ = fs::remove_file(&tmp);
        return false;
    }
    ok(&format!("Deleted install profile: {name}"));
    true
}

fn profile_list() {
    section("Install Profiles");
    let file = profiles_file();
    let mut count = 0;
    if is_readable(&file) {
        if let Ok(content) = fs::read_to_string(&file) {
            for raw in content.lines() {
                let line = raw.trim_end_matches('\r');
                if let Some(inner) = line
                    .strip_prefix("[profile ")
                    .and_then(|value| value.strip_suffix(']'))
                {
                    if !profile_valid_name(inner) {
                        continue;
                    }
                    count += 1;
                    info(inner);
                }
            }
        }
    }
    if count == 0 {
        info(&format!("No install profiles saved ({}).", file.display()));
    }
}

fn profile_show(name: &str) {
    if !profile_valid_name(name) {
        die(&format!("Invalid profile name: {name}"));
    }
    let Ok(value) = profile_read(name) else {
        die(&format!("Install profile not found: {name}"));
    };
    section(&format!("Install Profile: {name}"));
    info(&format!("Backup retention: {value}"));
}

pub fn profile_command(args: &[String]) -> bool {
    let sub = args.first().map(String::as_str).unwrap_or("list");
    let rest = if args.is_empty() { args } else { &args[1..] };
    match sub {
        "list" => {
            if !rest.is_empty() {
                die("profile list takes no arguments.");
            }
            profile_list();
            true
        }
        "show" => {
            if rest.len() != 1 {
                die("Usage: ./install.sh profile show <name>");
            }
            profile_show(&rest[0]);
            true
        }
        "delete" => {
            if rest.len() != 1 {
                die("Usage: ./install.sh profile delete <name>");
            }
            profile_delete(&rest[0])
        }
        other => die(&format!(
            "Unknown profile command: {other}. Use list, show, or delete."
        )),
    }
}
