mod common;

use common::*;
use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

fn run_env(program: &str, args: &[String], envs: &[(String, String)], stdin: Option<&Path>) -> Out {
    let mut command = Command::new(program);
    command.args(args).env_clear();
    for (key, value) in envs {
        command.env(key, value);
    }
    if let Some(path) = stdin {
        command.stdin(Stdio::from(fs::File::open(path).unwrap()));
    } else {
        command.stdin(Stdio::null());
    }
    let output = command.output().unwrap();
    let mut text = String::from_utf8_lossy(&output.stdout).into_owned();
    text.push_str(&String::from_utf8_lossy(&output.stderr));
    Out {
        code: output.status.code().unwrap_or(1),
        text,
    }
}

fn git(args: &[&str]) {
    let status = Command::new("git").args(args).status().unwrap();
    assert!(status.success(), "git failed: {args:?}");
}

fn env_for(home: &Path, sandbox_bin: &Path, overrides: &[(&str, &str)]) -> Vec<(String, String)> {
    let mut envs = vec![
        ("PATH".to_string(), sandbox_bin.display().to_string()),
        ("HOME".to_string(), home.display().to_string()),
        (
            "XDG_STATE_HOME".to_string(),
            home.join(".local/state").display().to_string(),
        ),
        ("LC_ALL".to_string(), "C".to_string()),
    ];
    for (key, value) in overrides {
        envs.push(((*key).to_string(), (*value).to_string()));
    }
    envs
}

fn set_exec(path: &Path) {
    fs::set_permissions(path, fs::Permissions::from_mode(0o755)).unwrap();
}

fn write_exec(path: &Path, content: &str) {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).unwrap();
    }
    fs::write(path, content).unwrap();
    set_exec(path);
}

fn link_tool(bin: &Path, name: &str) {
    fs::create_dir_all(bin).unwrap();
    std::os::unix::fs::symlink(format!("/usr/bin/{name}"), bin.join(name)).unwrap();
}

fn run_script(program: &Path, args: &[&str], envs: &[(String, String)]) -> Out {
    let mut argv = vec![program.display().to_string()];
    argv.extend(args.iter().map(|arg| (*arg).to_string()));
    run_env("/bin/bash", &argv, envs, None)
}

fn install_env(home: &Path, bin: &Path, log: &Path) -> Vec<(String, String)> {
    let log = log.display().to_string();
    let bin_text = bin.display().to_string();
    env_for(home, bin, &[("TEST_LOG", &log), ("TEST_BIN", &bin_text)])
}

fn push_env(envs: &mut Vec<(String, String)>, key: &str, value: &str) {
    envs.push((key.to_string(), value.to_string()));
}

#[test]
fn install_dry_run_without_rust() {
    let s = Sandbox::new();
    let bin = s.path("toolchain-free-bin");
    s.mkdir(&bin);
    std::os::unix::fs::symlink("/usr/bin/dirname", bin.join("dirname")).unwrap();
    let home = s.path("dry-run-home");
    s.mkdir(&home);
    let cache = home.join(".cache");
    let envs = vec![
        ("PATH".to_string(), bin.display().to_string()),
        ("HOME".to_string(), home.display().to_string()),
        (
            "XDG_STATE_HOME".to_string(),
            home.join(".local/state").display().to_string(),
        ),
        ("LC_ALL".to_string(), "C".to_string()),
    ];
    let install = repo_root().join("install.sh");
    let install_arg = install.display().to_string();
    let out = run_env(
        "/bin/bash",
        &[install_arg, "--dry-run".to_string()],
        &envs,
        None,
    );
    out.ok("dry-run without Rust exit code")
        .contains("Rust toolchain not found; would ensure rustup and stable toolchain")
        .contains("C linker not found; would ensure gcc")
        .contains("cargo build --release --locked --offline")
        .contains("--dry-run");
    assert_absent(&cache);
}

#[test]
fn curl_bootstrap() {
    let s = Sandbox::new();
    let src = s.path("bootstrap-src");
    let bare = s.path("remote.git");
    s.write(
        &src.join("install.sh"),
        "#!/usr/bin/env bash\nprintf '%s\\n' \"$*\" > \"$HOME/bootstrap-install-args\"\n",
    );
    set_exec(&src.join("install.sh"));
    s.write(&src.join("Cargo.toml"), "keep\n");
    s.write(&src.join("src/.keep"), "keep\n");
    s.write(&src.join("stow/.keep"), "keep\n");
    let src_arg = src.display().to_string();
    let bare_arg = bare.display().to_string();
    git(&["init", "-q", "-b", "main", &src_arg]);
    git(&[
        "-C",
        &src_arg,
        "add",
        "install.sh",
        "Cargo.toml",
        "src/.keep",
        "stow/.keep",
    ]);
    git(&[
        "-C",
        &src_arg,
        "-c",
        "user.name=Test",
        "-c",
        "user.email=test@example.com",
        "commit",
        "-qm",
        "initial",
    ]);
    git(&["clone", "-q", "--bare", &src_arg, &bare_arg]);

    let bootstrap = repo_root().join("bootstrap.sh").display().to_string();
    let repo_url = format!("file://{bare_arg}");
    let fresh_home = s.path("bootstrap-home");
    s.mkdir(&fresh_home);
    let checkout = fresh_home.join("nocturne");
    let dir = checkout.display().to_string();
    let envs = env_for(
        &fresh_home,
        &s.sandbox_bin,
        &[("NOCTURNE_REPO_URL", &repo_url), ("NOCTURNE_DIR", &dir)],
    );
    let out = run_env(
        "bash",
        &[
            bootstrap.clone(),
            "--dry-run".to_string(),
            "--skip-packages".to_string(),
        ],
        &envs,
        None,
    );
    out.ok("fresh bootstrap exit code")
        .contains(&format!("Cloning Nocturne into {dir}"));
    assert_eq_str(
        read_text(&fresh_home.join("bootstrap-install-args")).trim_end(),
        "--dry-run --skip-packages",
        "bootstrap forwards arguments",
    );
    let branch = Command::new("git")
        .args(["-C", &dir, "rev-parse", "--abbrev-ref", "HEAD"])
        .output()
        .unwrap();
    assert_eq_str(
        String::from_utf8_lossy(&branch.stdout).trim(),
        "main",
        "bootstrap checkout branch",
    );

    s.write(&src.join("version2"), "v2\n");
    git(&["-C", &src_arg, "add", "version2"]);
    git(&[
        "-C",
        &src_arg,
        "-c",
        "user.name=Test",
        "-c",
        "user.email=test@example.com",
        "commit",
        "-qm",
        "second",
    ]);
    git(&["-C", &src_arg, "push", "-q", &bare_arg, "main"]);
    fs::remove_file(fresh_home.join("bootstrap-install-args")).unwrap();
    let out = run_env(
        "bash",
        &[bootstrap.clone(), "--skip-packages".to_string()],
        &envs,
        None,
    );
    out.ok("clean bootstrap update exit code")
        .contains(&format!("Updating Nocturne in {dir}"));
    assert_file(&checkout.join("version2"));
    assert_eq_str(
        read_text(&fresh_home.join("bootstrap-install-args")).trim_end(),
        "--skip-packages",
        "bootstrap update forwards arguments",
    );

    s.write(&checkout.join("dirty"), "dirty\n");
    fs::remove_file(fresh_home.join("bootstrap-install-args")).unwrap();
    let out = run_env(
        "bash",
        &[bootstrap.clone(), "--skip-packages".to_string()],
        &envs,
        None,
    );
    out.fail("bootstrap should reject a dirty worktree")
        .contains("Nocturne worktree is dirty");
    assert_absent(&fresh_home.join("bootstrap-install-args"));

    let other_home = s.path("bootstrap-other-home");
    let other_dir = s.path("not-nocturne");
    s.mkdir(&other_home);
    s.write(&other_dir.join("keep"), "keep\n");
    let other_dir_arg = other_dir.display().to_string();
    let other_envs = env_for(
        &other_home,
        &s.sandbox_bin,
        &[
            ("NOCTURNE_REPO_URL", &repo_url),
            ("NOCTURNE_DIR", &other_dir_arg),
        ],
    );
    let out = run_env("bash", std::slice::from_ref(&bootstrap), &other_envs, None);
    out.fail("bootstrap should reject a non-Nocturne directory")
        .contains("not a Nocturne Git checkout");
    assert_eq_str(
        &read_text(&other_dir.join("keep")),
        "keep\n",
        "bootstrap leaves foreign directory intact",
    );

    let curl_bin = s.path("bootstrap-curl-bin");
    s.mkdir(&curl_bin);
    s.write(
        &curl_bin.join("curl"),
        &format!(
            "#!/usr/bin/env bash\ncat \"{}\"\n",
            repo_root().join("bootstrap.sh").display()
        ),
    );
    set_exec(&curl_bin.join("curl"));
    let piped_home = s.path("bootstrap-piped-home");
    s.mkdir(&piped_home);
    let piped_checkout = piped_home.join("nocturne");
    let piped_dir = piped_checkout.display().to_string();
    let piped_envs = vec![
        (
            "PATH".to_string(),
            format!("{}:{}", curl_bin.display(), s.sandbox_bin.display()),
        ),
        ("HOME".to_string(), piped_home.display().to_string()),
        (
            "XDG_STATE_HOME".to_string(),
            piped_home.join(".local/state").display().to_string(),
        ),
        ("LC_ALL".to_string(), "C".to_string()),
        ("NOCTURNE_REPO_URL".to_string(), repo_url.clone()),
        ("NOCTURNE_DIR".to_string(), piped_dir.clone()),
        ("NOCTURNE_BOOTSTRAP_URL".to_string(), "test".to_string()),
    ];
    let out = run_env(
        "bash",
        &[
            "-s".to_string(),
            "--".to_string(),
            "--skip-packages".to_string(),
        ],
        &piped_envs,
        Some(&repo_root().join("install.sh")),
    );
    out.ok("piped install bootstrap exit code")
        .contains(&format!("Cloning Nocturne into {piped_dir}"));
    assert_file(&piped_checkout.join("install.sh"));
    assert_eq_str(
        read_text(&piped_home.join("bootstrap-install-args")).trim_end(),
        "--skip-packages",
        "piped install forwards arguments",
    );
}

#[test]
fn bootstrap_installs_missing_git_with_privilege() {
    for privilege in ["sudo", "doas"] {
        let s = Sandbox::new();
        let bin = s.path("min-bin");
        s.mkdir(&bin);
        for tool in ["bash", "dirname", "mkdir"] {
            link_tool(&bin, tool);
        }
        let git_template = s.path("git-template");
        write_exec(
            &git_template,
            r#"#!/bin/bash
set -euo pipefail
printf 'git %s\n' "$*" >> "$TEST_LOG"
target="${@: -1}"
/usr/bin/mkdir -p "$target"
/usr/bin/cat > "$target/install.sh" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" > "$TEST_INSTALL_LOG"
exit 0
EOF
/usr/bin/chmod +x "$target/install.sh"
"#,
        );
        write_exec(
            &bin.join(privilege),
            r#"#!/bin/bash
printf '%s %s\n' "${0##*/}" "$*" >> "$TEST_LOG"
exec "$@"
"#,
        );
        write_exec(
            &bin.join("pacman"),
            r#"#!/bin/bash
printf 'pacman %s\n' "$*" >> "$TEST_LOG"
/usr/bin/cp -p "$TEST_GIT_TEMPLATE" "$TEST_BIN/git"
exit 0
"#,
        );
        let home = s.path("bootstrap-install-home");
        s.mkdir(&home);
        let target = home.join("nocturne");
        let log = s.path("bootstrap.log");
        let install_log = s.path("bootstrap-install.log");
        let mut envs = install_env(&home, &bin, &log);
        push_env(
            &mut envs,
            "TEST_GIT_TEMPLATE",
            &git_template.display().to_string(),
        );
        push_env(
            &mut envs,
            "TEST_INSTALL_LOG",
            &install_log.display().to_string(),
        );
        push_env(&mut envs, "NOCTURNE_DIR", &target.display().to_string());
        let out = run_script(
            &repo_root().join("bootstrap.sh"),
            &["--skip-packages"],
            &envs,
        );
        out.ok(&format!("missing git bootstrap via {privilege} exit code"))
            .contains("git not found; installing git with pacman...");
        let logged = read_text(&log);
        assert_contains(
            &logged,
            &format!("{privilege} pacman -Syu --needed --noconfirm git"),
        );
        assert_contains(&logged, "pacman -Syu --needed --noconfirm git");
        assert_eq_str(
            read_text(&install_log).trim_end(),
            "--skip-packages",
            "bootstrap install forwards arguments",
        );
    }
}

#[test]
fn bootstrap_reports_missing_git_and_privilege() {
    let s = Sandbox::new();
    let bin = s.path("min-bin");
    s.mkdir(&bin);
    for tool in ["bash", "dirname", "mkdir"] {
        link_tool(&bin, tool);
    }
    let home = s.path("bootstrap-missing-home");
    s.mkdir(&home);
    let log = s.path("bootstrap-missing.log");
    let envs = install_env(&home, &bin, &log);
    let out = run_script(&repo_root().join("bootstrap.sh"), &[], &envs);
    out.fail("bootstrap without git or pacman exit code")
        .contains("git is required. Install git and run the command again.");

    write_exec(
        &bin.join("pacman"),
        r#"#!/bin/bash
printf 'pacman %s\n' "$*" >> "$TEST_LOG"
exit 0
"#,
    );
    let out = run_script(&repo_root().join("bootstrap.sh"), &[], &envs);
    out.fail("bootstrap without privilege exit code")
        .contains("git is required and neither sudo nor doas is available.");
    assert_absent(&log);
}

fn write_rust_stubs(s: &Sandbox, templates: &Path) -> (PathBuf, PathBuf, PathBuf, PathBuf) {
    let rustc = templates.join("rustc");
    write_exec(
        &rustc,
        r#"#!/bin/bash
if [[ ${1:-} == --version ]]; then
    printf 'rustc 1.99.1\n'
    exit 0
fi
exit 1
"#,
    );
    let cargo = templates.join("cargo");
    write_exec(
        &cargo,
        r#"#!/bin/bash
if [[ ${1:-} == --version ]]; then
    printf 'cargo 1.99.1\n'
    exit 0
fi
printf 'cargo %s\n' "$*" >> "$TEST_LOG"
target=""
prev=""
for arg in "$@"; do
    if [[ $prev == --target-dir ]]; then
        target=$arg
    fi
    prev=$arg
done
/usr/bin/mkdir -p "$target/release"
/usr/bin/cp -p "$TEST_FAKE_BIN" "$target/release/nocturne"
exit 0
"#,
    );
    let fake_bin = s.path("fake-nocturne");
    write_exec(
        &fake_bin,
        r#"#!/bin/bash
printf 'exec %s\n' "$*" >> "$TEST_LOG"
exit 0
"#,
    );
    let gcc = templates.join("gcc");
    write_exec(
        &gcc,
        r#"#!/bin/bash
if [[ ${1:-} == --version ]]; then
    printf 'gcc 14.0\n'
    exit 0
fi
exit 1
"#,
    );
    (rustc, cargo, fake_bin, gcc)
}

fn write_rustup_stub(path: &Path) {
    write_exec(
        path,
        r#"#!/bin/bash
printf 'rustup %s\n' "$*" >> "$TEST_LOG"
if [[ ${1:-} == default ]]; then
    /usr/bin/cp -p "$TEST_RUSTC_TEMPLATE" "$TEST_BIN/rustc"
    /usr/bin/cp -p "$TEST_CARGO_TEMPLATE" "$TEST_BIN/cargo"
fi
exit 0
"#,
    );
}

fn push_rust_envs(
    envs: &mut Vec<(String, String)>,
    rustc: &Path,
    cargo: &Path,
    gcc: &Path,
    fake_bin: &Path,
) {
    push_env(envs, "TEST_RUSTC_TEMPLATE", &rustc.display().to_string());
    push_env(envs, "TEST_CARGO_TEMPLATE", &cargo.display().to_string());
    push_env(envs, "TEST_GCC_TEMPLATE", &gcc.display().to_string());
    push_env(envs, "TEST_FAKE_BIN", &fake_bin.display().to_string());
}

#[test]
fn install_arch_installs_missing_rust_and_linker() {
    let s = Sandbox::new();
    let bin = s.path("min-bin");
    s.mkdir(&bin);
    for tool in ["dirname", "mkdir"] {
        link_tool(&bin, tool);
    }
    let templates = s.path("templates");
    s.mkdir(&templates);
    let (rustc, cargo, fake_bin, gcc) = write_rust_stubs(&s, &templates);
    let rustup = templates.join("rustup");
    write_rustup_stub(&rustup);
    write_exec(
        &bin.join("sudo"),
        r#"#!/bin/bash
printf 'sudo %s\n' "$*" >> "$TEST_LOG"
exec "$@"
"#,
    );
    write_exec(
        &bin.join("pacman"),
        r#"#!/bin/bash
set -euo pipefail
printf 'pacman %s\n' "$*" >> "$TEST_LOG"
/usr/bin/cp -p "$TEST_RUSTUP_TEMPLATE" "$TEST_BIN/rustup"
/usr/bin/cp -p "$TEST_GCC_TEMPLATE" "$TEST_BIN/gcc"
exit 0
"#,
    );
    let home = s.path("install-home");
    s.mkdir(&home);
    let log = s.path("install.log");
    let mut envs = install_env(&home, &bin, &log);
    push_rust_envs(&mut envs, &rustc, &cargo, &gcc, &fake_bin);
    push_env(
        &mut envs,
        "TEST_RUSTUP_TEMPLATE",
        &rustup.display().to_string(),
    );
    let out = run_script(&repo_root().join("install.sh"), &["--skip-packages"], &envs);
    out.ok("Arch missing Rust and linker install exit code");
    let logged = read_text(&log);
    let sudo_calls = logged
        .lines()
        .filter(|line| *line == "sudo pacman -Syu --needed --noconfirm rustup gcc")
        .count();
    assert_eq!(
        sudo_calls, 1,
        "expected one sudo package transaction:\n{logged}"
    );
    let pacman_calls = logged
        .lines()
        .filter(|line| *line == "pacman -Syu --needed --noconfirm rustup gcc")
        .count();
    assert_eq!(
        pacman_calls, 1,
        "expected one pacman package transaction:\n{logged}"
    );
    assert_contains(&logged, "rustup default stable --profile minimal");
    assert_contains(
        &logged,
        &format!(
            "cargo build --release --locked --offline --manifest-path {}/Cargo.toml --target-dir {}/.cache/nocturne/build",
            repo_root().display(),
            home.display()
        ),
    );
    assert_contains(&logged, "exec --skip-packages");
}

#[test]
fn install_arch_missing_privilege_fails() {
    let s = Sandbox::new();
    let bin = s.path("min-bin");
    s.mkdir(&bin);
    for tool in ["dirname", "mkdir"] {
        link_tool(&bin, tool);
    }
    write_exec(
        &bin.join("pacman"),
        r#"#!/bin/bash
printf 'pacman %s\n' "$*" >> "$TEST_LOG"
exit 0
"#,
    );
    let home = s.path("install-home");
    s.mkdir(&home);
    let log = s.path("install.log");
    let envs = install_env(&home, &bin, &log);
    let out = run_script(&repo_root().join("install.sh"), &[], &envs);
    out.fail("Arch missing Rust and privilege exit code")
        .contains("Rust or a C linker is required, and neither sudo nor doas is available to install packages.");
    assert_absent(&log);
}

#[test]
fn install_non_arch_rustup_fallback() {
    let s = Sandbox::new();
    let bin = s.path("min-bin");
    s.mkdir(&bin);
    for tool in ["dirname", "mkdir"] {
        link_tool(&bin, tool);
    }
    let templates = s.path("templates");
    s.mkdir(&templates);
    let (rustc, cargo, fake_bin, gcc) = write_rust_stubs(&s, &templates);
    fs::copy(&gcc, bin.join("gcc")).unwrap();
    set_exec(&bin.join("gcc"));
    let rustup = templates.join("rustup");
    write_rustup_stub(&rustup);
    fs::copy(&rustup, bin.join("rustup")).unwrap();
    set_exec(&bin.join("rustup"));
    let home = s.path("install-home");
    s.mkdir(&home);
    let log = s.path("install.log");
    let mut envs = install_env(&home, &bin, &log);
    push_rust_envs(&mut envs, &rustc, &cargo, &gcc, &fake_bin);
    let out = run_script(&repo_root().join("install.sh"), &["--skip-packages"], &envs);
    out.ok("non-Arch rustup fallback exit code");
    let logged = read_text(&log);
    assert_contains(&logged, "rustup default stable --profile minimal");
    assert_not_contains(&logged, "pacman");
    assert_contains(&logged, "exec --skip-packages");
}

#[test]
fn install_non_arch_curl_fallback() {
    let s = Sandbox::new();
    let bin = s.path("min-bin");
    s.mkdir(&bin);
    for tool in ["dirname", "mkdir", "sh"] {
        link_tool(&bin, tool);
    }
    let templates = s.path("templates");
    s.mkdir(&templates);
    let (rustc, cargo, fake_bin, gcc) = write_rust_stubs(&s, &templates);
    fs::copy(&gcc, bin.join("gcc")).unwrap();
    set_exec(&bin.join("gcc"));
    write_exec(
        &bin.join("curl"),
        r#"#!/bin/bash
printf 'curl %s\n' "$*" >> "$TEST_LOG"
/usr/bin/cat <<'EOF'
#!/bin/sh
printf 'curl-sh %s\n' "$*" >> "$TEST_LOG"
/usr/bin/cp -p "$TEST_RUSTC_TEMPLATE" "$TEST_BIN/rustc"
/usr/bin/cp -p "$TEST_CARGO_TEMPLATE" "$TEST_BIN/cargo"
exit 0
EOF
"#,
    );
    let home = s.path("install-home");
    s.mkdir(&home);
    let log = s.path("install.log");
    let mut envs = install_env(&home, &bin, &log);
    push_rust_envs(&mut envs, &rustc, &cargo, &gcc, &fake_bin);
    let out = run_script(&repo_root().join("install.sh"), &["--skip-packages"], &envs);
    out.ok("non-Arch curl fallback exit code");
    let logged = read_text(&log);
    assert_contains(
        &logged,
        "curl --proto =https --tlsv1.2 -sSf https://sh.rustup.rs",
    );
    assert_contains(&logged, "curl-sh");
    assert_contains(&logged, "exec --skip-packages");
}

#[test]
fn install_non_arch_prerequisite_errors() {
    let s = Sandbox::new();
    let bin = s.path("min-bin");
    s.mkdir(&bin);
    for tool in ["dirname", "mkdir"] {
        link_tool(&bin, tool);
    }
    let templates = s.path("templates");
    s.mkdir(&templates);
    let (_rustc, _cargo, _fake_bin, gcc) = write_rust_stubs(&s, &templates);
    fs::copy(&gcc, bin.join("gcc")).unwrap();
    set_exec(&bin.join("gcc"));
    let home = s.path("install-home");
    s.mkdir(&home);
    let log = s.path("install.log");
    let envs = install_env(&home, &bin, &log);
    let out = run_script(&repo_root().join("install.sh"), &[], &envs);
    out.fail("non-Arch missing curl exit code")
        .contains("Rust is required, and curl is unavailable to install rustup.");
    assert_absent(&home.join(".cache"));

    let s = Sandbox::new();
    let bin = s.path("min-bin");
    s.mkdir(&bin);
    for tool in ["dirname", "mkdir"] {
        link_tool(&bin, tool);
    }
    let templates = s.path("templates");
    s.mkdir(&templates);
    let (rustc, cargo, _fake_bin, _gcc) = write_rust_stubs(&s, &templates);
    fs::copy(&rustc, bin.join("rustc")).unwrap();
    set_exec(&bin.join("rustc"));
    fs::copy(&cargo, bin.join("cargo")).unwrap();
    set_exec(&bin.join("cargo"));
    let home = s.path("install-home");
    s.mkdir(&home);
    let log = s.path("install.log");
    let envs = install_env(&home, &bin, &log);
    let out = run_script(&repo_root().join("install.sh"), &[], &envs);
    out.fail("non-Arch missing linker exit code")
        .contains("A C linker is required to build Nocturne, and no supported linker was found.");
    assert_absent(&home.join(".cache"));
}
