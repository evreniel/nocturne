use crate::fsutil::is_executable_file;
use crate::output::info;
use std::env;
use std::ffi::OsStr;
use std::fs;
use std::os::unix::ffi::OsStrExt;
use std::path::Path;
use std::process::{Command, Stdio};

pub fn command_exists(program: &str) -> bool {
    if program.contains('/') {
        return is_executable_file(Path::new(program));
    }
    let Some(paths) = env::var_os("PATH") else {
        return false;
    };
    for dir in env::split_paths(&paths) {
        let candidate = dir.join(program);
        if is_executable_file(&candidate) {
            return true;
        }
    }
    false
}

pub fn privilege_command() -> Option<&'static str> {
    if command_exists("sudo") {
        Some("sudo")
    } else if command_exists("doas") {
        Some("doas")
    } else {
        None
    }
}

pub fn shell_quote(arg: &str) -> String {
    if !arg.is_empty()
        && arg
            .bytes()
            .all(|byte| byte.is_ascii_alphanumeric() || b"_@%+=:,./-".contains(&byte))
    {
        return arg.to_string();
    }
    if arg.is_empty() {
        return "''".to_string();
    }
    format!("'{}'", arg.replace('\'', "'\\''"))
}

pub fn quote_command(program: &str, args: &[String]) -> String {
    let mut parts = Vec::with_capacity(args.len() + 1);
    parts.push(shell_quote(program));
    for arg in args {
        parts.push(shell_quote(arg));
    }
    parts.join(" ")
}

pub fn dry_run_command(program: &str, args: &[String]) {
    info(&format!("[dry-run] {}", quote_command(program, args)));
}

pub fn run_inherit<S: AsRef<OsStr>>(program: &str, args: &[S]) -> bool {
    Command::new(program)
        .args(args)
        .stdin(Stdio::inherit())
        .stdout(Stdio::inherit())
        .stderr(Stdio::inherit())
        .status()
        .map(|status| status.success())
        .unwrap_or(false)
}

pub fn run_quiet<S: AsRef<OsStr>>(program: &str, args: &[S]) -> bool {
    Command::new(program)
        .args(args)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .map(|status| status.success())
        .unwrap_or(false)
}

pub fn capture<S: AsRef<OsStr>>(program: &str, args: &[S]) -> Option<(bool, Vec<u8>, Vec<u8>)> {
    let output = Command::new(program).args(args).output().ok()?;
    Some((output.status.success(), output.stdout, output.stderr))
}

pub fn capture_stdout<S: AsRef<OsStr>>(program: &str, args: &[S]) -> Option<String> {
    let (success, stdout, _) = capture(program, args)?;
    success.then(|| String::from_utf8_lossy(&stdout).into_owned())
}

pub fn capture_stdout_lossy<S: AsRef<OsStr>>(
    program: &str,
    args: &[S],
) -> Option<(bool, String, String)> {
    let (success, stdout, stderr) = capture(program, args)?;
    Some((
        success,
        String::from_utf8_lossy(&stdout).into_owned(),
        String::from_utf8_lossy(&stderr).into_owned(),
    ))
}

pub fn run_with_env<S: AsRef<OsStr>>(program: &str, args: &[S], envs: &[(&str, &str)]) -> bool {
    let mut command = Command::new(program);
    command.args(args);
    for (key, value) in envs {
        command.env(key, value);
    }
    command
        .status()
        .map(|status| status.success())
        .unwrap_or(false)
}

pub fn current_uid() -> u32 {
    unsafe extern "C" {
        fn getuid() -> u32;
    }
    unsafe { getuid() }
}

pub fn current_gid() -> u32 {
    unsafe extern "C" {
        fn getgid() -> u32;
    }
    unsafe { getgid() }
}

pub fn current_username() -> Option<String> {
    capture_stdout("id", &["-un"]).map(|value| value.trim().to_string())
}

pub fn crate_version() -> &'static str {
    env!("CARGO_PKG_VERSION")
}

pub fn path_bytes(path: &Path) -> &[u8] {
    path.as_os_str().as_bytes()
}

pub fn lexists_any(path: &Path) -> bool {
    fs::symlink_metadata(path).is_ok()
}
