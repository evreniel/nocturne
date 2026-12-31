use crate::fsutil::{atomic_write, is_executable_file, lexists};
use crate::output::{info, ok, section, warn};
use crate::paths::{dry_run, state_dir};
use crate::process::{
    capture_stdout, command_exists, current_uid, privilege_command, run_inherit, shell_quote,
};
use std::env;
use std::fs;
use std::io::IsTerminal;
use std::path::PathBuf;

fn state_file() -> PathBuf {
    state_dir().join("default-shell.tsv")
}

fn default_shell_user() -> Option<String> {
    capture_stdout("id", &["-un"])
        .map(|value| value.trim().to_string())
        .filter(|value| !value.is_empty())
}

pub fn default_shell_target() -> Option<PathBuf> {
    let fish = capture_stdout("sh", &["-c", "command -v fish"])
        .map(|value| value.trim().to_string())
        .filter(|value| !value.is_empty())?;
    let path = PathBuf::from(fish);
    if is_executable_file(&path) {
        Some(path)
    } else {
        None
    }
}

pub fn default_shell_current() -> Option<String> {
    let user = default_shell_user()?;
    if command_exists("getent") {
        if let Some(passwd) = capture_stdout("getent", &["passwd", &user]) {
            let fields: Vec<&str> = passwd.trim_end().split(':').collect();
            if fields.len() > 6 && !fields[6].is_empty() {
                return Some(fields[6].to_string());
            }
        }
    }
    env::var("SHELL").ok().filter(|value| !value.is_empty())
}

fn path_valid(value: &str) -> bool {
    let Some(rest) = value.strip_prefix('/') else {
        return false;
    };
    if rest.is_empty() {
        return false;
    }
    rest.split('/').all(|segment| {
        !segment.is_empty()
            && segment.bytes().all(|byte| {
                byte.is_ascii_alphanumeric() || matches!(byte, b'.' | b'_' | b'+' | b'-')
            })
    })
}

fn state_load() -> Option<(String, String)> {
    let file = state_file();
    let metadata = fs::symlink_metadata(&file).ok()?;
    if !metadata.file_type().is_file() || !crate::fsutil::is_readable(&file) {
        return None;
    }
    let content = fs::read_to_string(&file).ok()?;
    let line = content.lines().next()?;
    let mut fields = line.split('\t');
    let previous = fields.next()?.to_string();
    let applied = fields.next()?.to_string();
    if fields.next().is_some() {
        return None;
    }
    if !path_valid(&previous) || !path_valid(&applied) {
        return None;
    }
    Some((previous, applied))
}

fn state_write(previous: &str, applied: &str) -> bool {
    if dry_run() {
        return true;
    }
    atomic_write(
        &state_file(),
        format!("{previous}\t{applied}\n").as_bytes(),
        0o644,
    )
    .is_ok()
}

fn invoke_chsh(target: &str, user: &str) -> bool {
    if current_uid() == 0 {
        return run_inherit("chsh", &["-s", target, user]);
    }
    if let Some(priv_cmd) = privilege_command() {
        if std::io::stdin().is_terminal() && std::io::stdout().is_terminal() {
            return run_inherit(priv_cmd, &["chsh", "-s", target, user]);
        }
        return run_inherit(priv_cmd, &["-n", "chsh", "-s", target, user]);
    }
    if !std::io::stdin().is_terminal() {
        return false;
    }
    run_inherit("chsh", &["-s", target, user])
}

pub fn default_shell_apply() {
    section("Login Shell");
    let Some(current) = default_shell_current() else {
        warn("Could not determine the current login shell; leaving it unchanged.");
        return;
    };
    let Some(target_path) = default_shell_target() else {
        warn(&format!(
            "fish is not installed; login shell left as {current}."
        ));
        return;
    };
    let target = target_path.to_string_lossy().into_owned();
    if current == target {
        ok(&format!("Login shell is already {target}."));
        return;
    }
    let user = default_shell_user().unwrap_or_default();
    if dry_run() {
        info(&format!(
            "[dry-run] chsh -s {} {}",
            shell_quote(&target),
            shell_quote(&user)
        ));
        return;
    }
    if !command_exists("chsh") {
        warn(&format!(
            "chsh not found; login shell left as {current}. Change it manually with: chsh -s {target} {user}"
        ));
        return;
    }
    if !invoke_chsh(&target, &user) {
        warn(&format!(
            "Could not change login shell to {target}. Run manually: chsh -s {target} {user}"
        ));
        return;
    }
    if !state_write(&current, &target) {
        warn(&format!(
            "Login shell changed to {target}, but the previous shell could not be recorded for uninstall."
        ));
    }
    ok(&format!("Login shell set to {target} (was {current})."));
}

pub fn default_shell_restore() -> bool {
    let file = state_file();
    if !lexists(&file) {
        return true;
    }
    let Some((previous, applied)) = state_load() else {
        warn(&format!(
            "Invalid login shell state file: {}",
            file.display()
        ));
        return false;
    };
    let Some(current) = default_shell_current() else {
        warn("Could not determine the current login shell; leaving it unchanged.");
        return false;
    };
    if current != applied {
        info(&format!(
            "Login shell is {current}, not the Nocturne-managed {applied}; leaving it unchanged."
        ));
        if !dry_run() {
            let _ = fs::remove_file(&file);
        }
        return true;
    }
    let user = default_shell_user().unwrap_or_default();
    if dry_run() {
        info(&format!(
            "[dry-run] chsh -s {} {}",
            shell_quote(&previous),
            shell_quote(&user)
        ));
        return true;
    }
    if !command_exists("chsh") {
        warn(&format!(
            "chsh not found; cannot restore login shell to {previous}."
        ));
        return false;
    }
    if !invoke_chsh(&previous, &user) {
        warn(&format!(
            "Could not restore login shell to {previous}. Run manually: chsh -s {previous} {user}"
        ));
        return false;
    }
    let _ = fs::remove_file(&file);
    ok(&format!("Restored login shell to {previous}."));
    true
}

pub fn default_shell_report() {
    section("Login Shell");
    let current = default_shell_current().unwrap_or_else(|| "unknown".to_string());
    match default_shell_target() {
        Some(target) => {
            let target = target.to_string_lossy().into_owned();
            info(&format!("Current login shell: {current}"));
            info(&format!("Fish shell: {target}"));
            if current == target {
                ok("Login shell uses fish.");
            } else {
                info(&format!(
                    "Login shell is not fish yet; setup changes it to {target}."
                ));
            }
        }
        None => {
            info(&format!("Current login shell: {current}"));
            info("Fish shell: not installed");
        }
    }
    let file = state_file();
    if lexists(&file) {
        match state_load() {
            Some((previous, applied)) => {
                info(&format!("Saved restore state: {applied} -> {previous}"));
            }
            None => warn(&format!(
                "Invalid login shell state file: {}",
                file.display()
            )),
        }
    }
}
