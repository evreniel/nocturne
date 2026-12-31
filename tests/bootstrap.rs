mod common;

use common::*;
use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::Path;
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
