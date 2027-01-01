mod common;

use common::*;
use std::fs;
use std::os::unix::fs::{symlink, PermissionsExt};
use std::path::{Path, PathBuf};
use std::process::Command;

fn repo(rel: &str) -> PathBuf {
    repo_root().join(rel)
}

fn id_value(flag: &str) -> String {
    let out = Command::new("id").arg(flag).output().unwrap();
    String::from_utf8_lossy(&out.stdout).trim().to_string()
}

fn aur_list() -> String {
    aur_packages().join(" ")
}

fn preinstall_all_sb() -> Sandbox {
    let s = Sandbox::new();
    s.preinstall_all();
    s
}

fn pacman_install_args(s: &Sandbox) -> Vec<String> {
    let path = s.pacman.join("pacman_calls.log");
    assert_file(&path);
    let calls = read_text(&path);
    let line = calls
        .lines()
        .find(|line| line.contains("-Syu"))
        .unwrap_or_else(|| panic!("no pacman -Syu call in:\n{calls}"));
    line.split_whitespace().map(str::to_string).collect()
}

fn assert_pkg_once(args: &[String], pkg: &str) {
    let count = args.iter().filter(|item| item.as_str() == pkg).count();
    assert_eq!(
        count, 1,
        "expected package {pkg} exactly once in pacman args: {args:?}"
    );
}

fn assert_no_pkg(args: &[String], pkg: &str) {
    assert!(
        !args.iter().any(|item| item == pkg),
        "unexpected package {pkg} in pacman args: {args:?}"
    );
}

fn assert_no_pacman_install(s: &Sandbox) {
    let path = s.pacman.join("pacman_calls.log");
    if let Ok(calls) = fs::read_to_string(&path) {
        assert!(
            !calls.lines().any(|line| line.contains("-S")),
            "unexpected pacman install call:\n{calls}"
        );
    }
}

#[test]
fn fixed_package_list() {
    let all = official_packages()
        .into_iter()
        .chain(aur_packages())
        .collect::<Vec<_>>();
    let core = core_packages();
    let official = official_packages();
    let aur = aur_packages();
    assert_eq!(core.len(), 16, "core package count");
    assert!(
        !all.iter().any(|pkg| pkg == "swaylock"),
        "swaylock must not be required"
    );
    assert_eq!(official.len(), 129, "official package count");
    assert_eq!(aur.len(), 13, "AUR package count");
    let mut seen = std::collections::HashSet::new();
    for pkg in &all {
        assert!(
            pkg.bytes().all(|b| b.is_ascii_lowercase()
                || b.is_ascii_digit()
                || b == b'_'
                || b == b'-'
                || b == b'+'),
            "invalid package name: {pkg}"
        );
        assert!(seen.insert(pkg.clone()), "duplicate package: {pkg}");
    }
    let s = Sandbox::new();
    for option in [
        "--packages",
        "--groups",
        "--components",
        "--wizard",
        "--no-wizard",
    ] {
        let out = s.run(&[option, "x", "--dry-run"]);
        out.fail(&format!("{option} should be rejected"))
            .contains(&format!("unknown option: {option}"));
    }
    s.run(&["catalog"])
        .fail("catalog command should be rejected")
        .contains("unknown command: catalog");
}

#[test]
fn fixed_core_components_and_theme() {
    let s = preinstall_all_sb();
    let out = s.run(&["--skip-packages"]);
    out.ok("core setup exit code");
    out.contains("Official packages: 129 required");
    out.contains("Dotfile components: niri noctalia kitty fish starship fastfetch btop opencode");
    out.contains(&format!("AUR packages: {}", aur_list()));
    for (target, source) in [
        (
            ".config/nocturne/niri/config.kdl",
            "stow/niri/.config/nocturne/niri/config.kdl",
        ),
        (
            ".config/nocturne/noctalia/config.toml",
            "stow/noctalia/.config/nocturne/noctalia/config.toml",
        ),
        (
            ".config/nocturne/kitty/kitty.conf",
            "stow/kitty/.config/nocturne/kitty/kitty.conf",
        ),
        (
            ".config/nocturne/fish/config.fish",
            "stow/fish/.config/nocturne/fish/config.fish",
        ),
        (
            ".config/nocturne/starship/starship.toml",
            "stow/starship/.config/nocturne/starship/starship.toml",
        ),
        (
            ".config/nocturne/btop/btop.conf",
            "stow/btop/.config/nocturne/btop/btop.conf",
        ),
        (
            ".config/systemd/user/niri.service.d/nocturne.conf",
            "data/integration/niri.service.conf",
        ),
        (
            ".config/uwsm/env-niri.d/nocturne",
            "data/integration/uwsm-niri-env.sh",
        ),
        (
            ".config/fish/conf.d/nocturne.fish",
            "data/integration/fish-nocturne.fish",
        ),
        (".local/bin/noctalia", "data/integration/wrapper.sh"),
        (".local/bin/kitty", "data/integration/wrapper.sh"),
        (".local/bin/starship", "data/integration/wrapper.sh"),
        (".local/bin/btop", "data/integration/wrapper.sh"),
        (".local/bin/htop", "data/integration/wrapper.sh"),
        (
            ".local/share/fish/completions/nocturne.fish",
            "cli/completions/nocturne.fish",
        ),
    ] {
        assert_copy_of(&s.path(target), &repo(source));
    }
    assert_file(&s.path(".local/bin/nocturne"));
    for absent in [
        ".local/bin/alacritty",
        ".local/bin/ghostty",
        ".local/bin/foot",
        ".local/bin/wezterm",
        ".local/bin/zeditor",
        ".local/share/bash-completion/completions/nocturne",
        ".local/share/zsh/site-functions/_nocturne",
        ".config/nocturne/alacritty/alacritty.toml",
        ".config/nocturne/bash/bashrc",
        ".config/nocturne/zsh/zshrc",
        ".config/nocturne/zed/settings.json",
        ".config/niri",
        ".config/noctalia",
        ".config/kitty",
        ".config/fish/config.fish",
        ".config/starship.toml",
    ] {
        assert_absent(&s.path(absent));
    }
    let theme_dir = s.path(".local/state/nocturne/theme");
    for file in [
        "niri-colors.kdl",
        "kitty-colors.conf",
        "gtk.css",
        "thunar.css",
        "nocturne.theme",
        "htoprc",
    ] {
        let path = theme_dir.join(file);
        assert_file(&path);
        assert_eq!(s.mode(&path), 0o644, "mode of {file}");
    }
    for absent in [
        "alacritty.toml",
        "ghostty-colors",
        "foot-colors.ini",
        "wezterm-colors.lua",
    ] {
        assert_absent(&theme_dir.join(absent));
    }
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/kitty-colors.conf"),
        "background #0B0E13",
    );
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/niri-colors.kdl"),
        "active-color \"#EA5367B3\"",
    );
    s.run(&["uninstall"])
        .ok("uninstall core components exit code");
    for absent in [
        ".config/nocturne/niri/config.kdl",
        ".config/nocturne/noctalia/config.toml",
        ".config/nocturne/kitty/kitty.conf",
        ".config/nocturne/fish/config.fish",
        ".config/nocturne/starship/starship.toml",
        ".config/nocturne/btop/btop.conf",
        ".config/systemd/user/niri.service.d/nocturne.conf",
        ".config/uwsm/env-niri.d/nocturne",
        ".config/fish/conf.d/nocturne.fish",
        ".local/bin/noctalia",
        ".local/bin/kitty",
        ".local/bin/starship",
        ".local/bin/btop",
        ".local/bin/htop",
        ".local/bin/nocturne",
        ".local/bin/nocturne-wallpaper-focus",
        ".local/share/fish/completions/nocturne.fish",
        ".local/state/nocturne/default-shell.tsv",
    ] {
        assert_absent(&s.path(absent));
    }
    assert_eq!(
        read_text(&s.pacman.join("login-shell")).trim_end(),
        "/usr/bin/bash",
        "uninstall restores login shell"
    );
}

#[test]
fn gtk_thunar_sddm_and_uwsm_setup() {
    let s = preinstall_all_sb();
    let sddm_theme = s.path(".test-sddm/themes/nocturne");
    let sddm_conf_dir = s.path(".test-sddm/sddm.conf.d");
    let sddm_conf = sddm_conf_dir.join("99-nocturne.conf");
    for dir in [".config/gtk-3.0", ".config/gtk-4.0"] {
        s.mkdir(&s.path(dir));
    }
    s.mkdir(&sddm_theme);
    s.mkdir(&sddm_conf_dir);
    s.write_home(".config/gtk-3.0/gtk.css", "original gtk3\n");
    s.write_home(".config/gtk-3.0/thunar.css", "original thunar3\n");
    s.write_home(".config/gtk-4.0/gtk.css", "original gtk4\n");
    s.write_home(".config/gtk-4.0/thunar.css", "original thunar4\n");
    s.write(&sddm_theme.join("legacy.txt"), "legacy sddm theme\n");
    s.write(&sddm_conf, "[Theme]\nCurrent=legacy\n");
    s.run(&["--skip-packages"]).ok("setup exit code");
    assert_copy_of(
        &s.path(".config/uwsm/env-niri.d/nocturne"),
        &repo("data/integration/uwsm-niri-env.sh"),
    );
    for rel in [
        "gtk-3.0/gtk.css",
        "gtk-3.0/thunar.css",
        "gtk-4.0/gtk.css",
        "gtk-4.0/thunar.css",
    ] {
        let path = s.path(&format!(".config/{rel}"));
        assert_file(&path);
        assert_eq!(s.mode(&path), 0o644, "mode of {rel}");
        assert_contains(
            &s.read_home(&format!(".config/{rel}")),
            "Generated by Nocturne theme: nocturne-crimson (dark).",
        );
    }
    assert_contains(
        &s.read_home(".config/gtk-3.0/gtk.css"),
        "@define-color accent_color #EA5367;",
    );
    assert_contains(
        &s.read_home(".config/gtk-4.0/gtk.css"),
        "@import \"thunar.css\";",
    );
    assert_contains(
        &s.read_home(".config/gtk-3.0/thunar.css"),
        ".thunar .frame.standard-view",
    );
    assert_contains(
        &s.read_home(".config/gtk-4.0/thunar.css"),
        "background-color: #0B0E13;",
    );
    let gtk_backups = s.path(".local/state/nocturne/gtk-backups");
    let backup_dir = find_dir(&gtk_backups, |_| true).expect("gtk backup dir");
    assert_file(&backup_dir.join(".config/gtk-3.0/gtk.css"));
    for file in [
        "metadata.desktop",
        "Main.qml",
        "theme.conf",
        "Ellen.png",
        ".nocturne-theme",
    ] {
        assert_file(&sddm_theme.join(file));
    }
    assert_eq!(
        s.mode(&sddm_theme.join("Main.qml")),
        0o644,
        "SDDM Main.qml mode"
    );
    assert_copy_of(
        &sddm_theme.join("Ellen.png"),
        &repo("data/wallpapers/Ellen.png"),
    );
    assert_contains(
        &read_text(&sddm_theme.join("metadata.desktop")),
        "Author=Evren",
    );
    assert_contains(&read_text(&sddm_conf), "Current=nocturne");
    assert_contains(
        &read_text(&s.pacman.join("systemctl.log")),
        "enable sddm.service",
    );
    assert_contains(
        &read_text(&s.pacman.join("sudo.log")),
        "systemctl enable sddm.service",
    );
    s.run(&["theme", "set", "nocturne-monochrome", "light"])
        .ok("theme set exit code");
    assert_contains(
        &s.read_home(".config/gtk-3.0/gtk.css"),
        "Generated by Nocturne theme: nocturne-monochrome (light).",
    );
    assert_contains(
        &s.read_home(".config/gtk-4.0/thunar.css"),
        "Generated by Nocturne theme: nocturne-monochrome (light).",
    );
    s.run(&["uninstall"]).ok("uninstall exit code");
    assert_absent(&s.path(".config/uwsm/env-niri.d/nocturne"));
    assert_eq_str(
        s.read_home(".config/gtk-3.0/gtk.css").trim_end(),
        "original gtk3",
        "restored gtk3 css",
    );
    assert_eq_str(
        s.read_home(".config/gtk-3.0/thunar.css").trim_end(),
        "original thunar3",
        "restored thunar3 css",
    );
    assert_eq_str(
        s.read_home(".config/gtk-4.0/gtk.css").trim_end(),
        "original gtk4",
        "restored gtk4 css",
    );
    assert_eq_str(
        s.read_home(".config/gtk-4.0/thunar.css").trim_end(),
        "original thunar4",
        "restored thunar4 css",
    );
    assert_file(&sddm_theme.join("legacy.txt"));
    assert_absent(&sddm_theme.join("Main.qml"));
    assert_eq_str(
        &read_text(&sddm_conf),
        "[Theme]\nCurrent=legacy\n",
        "restored SDDM config",
    );
    assert_absent(&s.path(".local/state/nocturne/gtk-theme.backup"));
    assert_absent(&s.path(".local/state/nocturne/sddm-system.backup"));
}

#[test]
fn gtk_and_sddm_rollback_on_failure() {
    let s = preinstall_all_sb();
    s.mkdir(&s.path(".config/gtk-3.0"));
    s.write_home(".config/gtk-3.0/gtk.css", "original gtk3\n");
    s.write_home(".config/gtk-4.0", "not a directory\n");
    let out = s.run(&["--skip-packages"]);
    out.fail("setup should fail when GTK theme installation fails")
        .contains("previous files were restored");
    assert_eq_str(
        s.read_home(".config/gtk-3.0/gtk.css").trim_end(),
        "original gtk3",
        "gtk3 css restored after failure",
    );
    assert_absent(&s.path(".config/gtk-3.0/thunar.css"));
    assert_eq_str(
        s.read_home(".config/gtk-4.0").trim_end(),
        "not a directory",
        "unrelated file preserved",
    );
    assert_absent(&s.path(".local/state/nocturne/gtk-backups"));
    let leftovers = fs::read_dir(s.path(".local/state/nocturne"))
        .unwrap()
        .filter_map(Result::ok)
        .filter(|e| e.file_name().to_string_lossy().starts_with(".gtk-"))
        .count();
    assert_eq!(
        leftovers, 0,
        "no GTK staging or rollback directories left behind"
    );
    fs::remove_file(s.path(".config/gtk-4.0")).unwrap();
    let sddm_theme = s.path(".test-sddm/themes/nocturne");
    let sddm_conf_dir = s.path(".test-sddm/sddm.conf.d");
    let sddm_conf = sddm_conf_dir.join("99-nocturne.conf");
    s.mkdir(&sddm_theme);
    s.mkdir(&sddm_conf_dir);
    s.write(&sddm_theme.join("legacy.txt"), "legacy sddm theme\n");
    s.write(&sddm_conf, "[Theme]\nCurrent=legacy\n");
    let out = s.run_env(&[("TEST_SYSTEMCTL_FAIL", "1")], &["--skip-packages"]);
    out.fail("setup should fail when systemctl enable sddm fails")
        .contains("Rolling back.");
    assert_file(&sddm_theme.join("legacy.txt"));
    assert_absent(&sddm_theme.join("Main.qml"));
    assert_eq_str(
        read_text(&sddm_conf).trim_end(),
        "[Theme]\nCurrent=legacy",
        "SDDM config restored after failure",
    );
    assert_absent(&s.path(".local/state/nocturne/sddm-system.backup"));
    assert_absent(&s.path(".local/state/nocturne/sddm-backups"));
    let leftovers = fs::read_dir(s.path(".local/state/nocturne"))
        .unwrap()
        .filter_map(Result::ok)
        .filter(|e| e.file_name().to_string_lossy().starts_with(".sddm."))
        .count();
    assert_eq!(leftovers, 0, "no SDDM rollback directories left behind");
}

#[test]
fn theme_backup_refresh_and_preserve_user_state() {
    let s = preinstall_all_sb();
    let gtk3 = s.path(".config/gtk-3.0/gtk.css");
    let gtk4 = s.path(".config/gtk-4.0/gtk.css");
    let sddm_theme = s.path(".test-sddm/themes/nocturne");
    let sddm_conf_dir = s.path(".test-sddm/sddm.conf.d");
    let sddm_conf = sddm_conf_dir.join("99-nocturne.conf");
    s.mkdir(gtk3.parent().unwrap());
    s.mkdir(gtk4.parent().unwrap());
    s.mkdir(&sddm_theme);
    s.mkdir(&sddm_conf_dir);
    s.write(&gtk3, "original gtk3\n");
    s.write(&gtk4, "original gtk4\n");
    s.write(&sddm_theme.join("legacy.txt"), "legacy theme v1\n");
    s.write(&sddm_conf, "[Theme]\nCurrent=legacy-v1\n");
    s.run(&["--skip-packages"]).ok("first setup exit code");
    s.write(&gtk3, "user gtk3 v2\n");
    fs::remove_dir_all(&sddm_theme).unwrap();
    s.mkdir(&sddm_theme);
    s.write(&sddm_theme.join("custom.txt"), "custom theme v2\n");
    s.write(&sddm_conf, "[Theme]\nCurrent=custom-v2\n");
    s.run(&["--skip-packages"]).ok("second setup exit code");
    let gtk_snap =
        find_dir(&s.path(".local/state/nocturne/gtk-backups"), |_| true).expect("gtk snapshot");
    let sddm_snap =
        find_dir(&s.path(".local/state/nocturne/sddm-backups"), |_| true).expect("sddm snapshot");
    assert_eq_str(
        read_text(&gtk_snap.join(".config/gtk-3.0/gtk.css")).trim_end(),
        "user gtk3 v2",
        "GTK backup refreshed",
    );
    assert_eq_str(
        read_text(&sddm_snap.join("theme/custom.txt")).trim_end(),
        "custom theme v2",
        "SDDM theme backup refreshed",
    );
    assert_eq_str(
        &read_text(&sddm_snap.join("99-nocturne.conf")),
        "[Theme]\nCurrent=custom-v2\n",
        "SDDM config backup refreshed",
    );
    assert_contains(&read_text(&gtk3), "Generated by Nocturne theme:");
    assert_file(&sddm_theme.join(".nocturne-theme"));
    s.run(&["uninstall"]).ok("first uninstall exit code");
    assert_eq_str(
        read_text(&gtk3).trim_end(),
        "user gtk3 v2",
        "GTK restore uses latest backup",
    );
    assert_eq_str(
        read_text(&gtk4).trim_end(),
        "original gtk4",
        "GTK4 original restored",
    );
    assert_absent(&sddm_theme.join(".nocturne-theme"));
    assert_eq_str(
        read_text(&sddm_theme.join("custom.txt")).trim_end(),
        "custom theme v2",
        "SDDM restore uses latest backup",
    );
    assert_eq_str(
        read_text(&sddm_conf).trim_end(),
        "[Theme]\nCurrent=custom-v2",
        "SDDM config restore uses latest backup",
    );
    assert_absent(&s.path(".local/state/nocturne/gtk-backups"));
    assert_absent(&s.path(".local/state/nocturne/sddm-backups"));
    s.run(&["--skip-packages"]).ok("third setup exit code");
    s.write(&gtk3, "user gtk3 v3\n");
    fs::remove_dir_all(&sddm_theme).unwrap();
    s.mkdir(&sddm_theme);
    s.write(&sddm_theme.join("custom.txt"), "custom theme v3\n");
    s.write(&sddm_conf, "[Theme]\nCurrent=custom-v3\n");
    s.run(&["uninstall"]).ok("second uninstall exit code");
    assert_eq_str(
        read_text(&gtk3).trim_end(),
        "user gtk3 v3",
        "uninstall preserves current GTK files",
    );
    assert_eq_str(
        read_text(&gtk4).trim_end(),
        "original gtk4",
        "uninstall restores only missing GTK files",
    );
    assert_eq_str(
        read_text(&sddm_theme.join("custom.txt")).trim_end(),
        "custom theme v3",
        "uninstall preserves current SDDM theme",
    );
    assert_eq_str(
        read_text(&sddm_conf).trim_end(),
        "[Theme]\nCurrent=custom-v3",
        "uninstall preserves current SDDM config",
    );
    for absent in [
        "gtk-backups",
        "gtk-theme.backup",
        "sddm-backups",
        "sddm-system.backup",
    ] {
        assert_absent(&s.path(&format!(".local/state/nocturne/{absent}")));
    }
}

#[test]
fn aur_default_paru_bootstrap_dry_run() {
    let s = Sandbox::new();
    s.preinstall_official();
    let out = s.run(&["--dry-run"]);
    out.ok("AUR dry-run exit code");
    out.contains(&format!("Missing AUR packages: {}", aur_list()));
    out.contains("https://aur.archlinux.org/paru.git");
    out.contains("makepkg -si --noconfirm");
    out.contains(&format!("paru -S --needed --noconfirm {}", aur_list()));
    out.not_contains("approved");
    assert_absent(&s.path(".local/bin/nocturne"));
}

#[test]
fn aur_uses_installed_yay() {
    let s = Sandbox::new();
    s.preinstall_official();
    s.install_fixture_stub("yay");
    let out = s.run(&[]);
    out.ok("AUR install exit code");
    out.contains(&format!("Missing AUR packages: {}", aur_list()));
    out.contains(&format!("Installing AUR packages with yay: {}", aur_list()));
    out.contains("AUR packages ready.");
    assert_file(&s.pacman.join("yay.log"));
    assert_contains(
        &read_text(&s.pacman.join("yay.log")),
        &format!("-S --needed --noconfirm {}", aur_list()),
    );
    assert_copy_of(
        &s.path(".config/nocturne/niri/config.kdl"),
        &repo("stow/niri/.config/nocturne/niri/config.kdl"),
    );
}

#[test]
fn aur_prefers_paru_when_both_installed() {
    let s = Sandbox::new();
    s.preinstall_official();
    s.install_fixture_stub("paru");
    s.write(&s.stub("yay"), "#!/usr/bin/env bash\nexit 99\n");
    fs::set_permissions(s.stub("yay"), fs::Permissions::from_mode(0o755)).unwrap();
    let out = s.run(&[]);
    out.ok("AUR install with both helpers exit code");
    out.contains(&format!(
        "Installing AUR packages with paru: {}",
        aur_list()
    ));
    assert_file(&s.pacman.join("paru.log"));
    assert_absent(&s.pacman.join("yay.log"));
}

#[test]
fn profiles_save_load_delete() {
    let s = preinstall_all_sb();
    let out = s.run(&[
        "--skip-packages",
        "--backup-retention",
        "5",
        "--save-profile",
        "workstation",
    ]);
    out.ok("profile save setup exit code");
    let profile_file = s.path(".config/nocturne/install.conf");
    assert_file(&profile_file);
    let content = read_text(&profile_file);
    assert_contains(&content, "[profile workstation]");
    assert_contains(&content, "backup_retention=5");
    assert!(!content.contains("packages="));
    assert!(!content.contains("components="));
    assert!(!content.contains("aur_helper="));
    let out = s.run(&["profile", "list"]);
    out.ok("profile list exit code").contains("workstation");
    let out = s.run(&["profile", "show", "workstation"]);
    out.ok("profile show exit code")
        .contains("Backup retention: 5");
    let out = s.run(&["--skip-packages", "--profile", "workstation", "--dry-run"]);
    out.ok("profile load exit code")
        .contains("Backup retention: 5 snapshot(s)");
    let out = s.run(&["profile", "delete", "workstation"]);
    out.ok("profile delete exit code")
        .contains("Deleted install profile: workstation");
    s.run(&["profile", "list"])
        .contains("No install profiles saved");
}

#[test]
fn doctor_reports_packages() {
    let s = preinstall_all_sb();
    s.write(&s.stub("yay"), "#!/usr/bin/env bash\nexit 0\n");
    fs::set_permissions(s.stub("yay"), fs::Permissions::from_mode(0o755)).unwrap();
    let out = s.run(&["doctor"]);
    out.ok("doctor exit code");
    out.contains("AUR helper: yay");
    out.contains("AUR helper: paru not installed");
    out.contains("Required packages satisfied: 142 of 142");
    out.contains("All required packages are installed.");
}

#[test]
fn update_reapplies_profile() {
    let s = preinstall_all_sb();
    s.run(&[
        "--skip-packages",
        "--backup-retention",
        "5",
        "--save-profile",
        "default",
    ])
    .ok("default profile setup exit code");
    fs::write(s.pacman.join("git.log"), "").unwrap();
    let out = s.run(&["update"]);
    out.ok("update exit code");
    out.contains("Repository updated.");
    out.contains("Dotfiles installed.");
    out.contains("Backup retention: 5 snapshot(s)");
    assert_contains(&read_text(&s.pacman.join("git.log")), "pull --ff-only");
    let out = s.run_env(&[("TEST_GIT_PULL_FAIL", "1")], &["update"]);
    out.fail("update should fail when pull fails")
        .contains("git pull --ff-only failed. Nothing was reapplied.");
}

#[test]
fn non_tty_setup_dry_run() {
    let s = Sandbox::new();
    let out = s.run(&["--dry-run"]);
    out.ok("non-TTY setup exit code")
        .contains("Official packages: 129 required")
        .contains("Next steps:");
    assert_absent(&s.path(".config"));
}

#[test]
fn legacy_shell_blocks_and_uninstall_ownership() {
    let s = preinstall_all_sb();
    let state_dir = s.path(".local/state/nocturne");
    let bashrc = s.path(".bashrc");
    let zshrc = s.path(".zshrc");
    let fish_path = s.path(".config/fish/conf.d/nocturne-path.fish");
    s.mkdir(&s.path(".local/state/nocturne/shell-backups"));
    s.mkdir(fish_path.parent().unwrap());
    s.write(&bashrc, "alias ll='ls -l'\n# >>> nocturne source >>>\n. x\n# <<< nocturne source <<<\n# >>> nocturne path >>>\nexport PATH=\"$HOME/.local/bin:$PATH\"\n# <<< nocturne path <<<\n");
    s.write(
        &zshrc,
        "keep zsh\n# >>> nocturne source >>>\nsource x\n# <<< nocturne source <<<\n",
    );
    s.write(&fish_path, "# >>> nocturne path >>>\nfish_add_path --global $HOME/.local/bin\n# <<< nocturne path <<<\n");
    s.write(&state_dir.join("shell-backups/.bashrc.bak"), "backup\n");
    s.write(
        &state_dir.join("path-blocks.tsv"),
        &format!(
            ".bashrc\t0\t{}\n.zshrc\t0\t{}\n.config/fish/conf.d/nocturne-path.fish\t1\t{}\n",
            state_dir.join("shell-backups/.bashrc.bak").display(),
            state_dir.join("shell-backups/zshrc.bak").display(),
            state_dir
                .join("shell-backups/nocturne-path.fish.bak")
                .display()
        ),
    );
    s.write(
        &state_dir.join("source-blocks.tsv"),
        ".bashrc\t0\t-\n.zshrc\t0\t-\n",
    );
    s.run(&["--skip-packages"]).ok("setup exit code");
    assert_eq_str(
        &read_text(&bashrc),
        "alias ll='ls -l'\n",
        "bashrc user content preserved",
    );
    assert_eq_str(
        &read_text(&zshrc),
        "keep zsh\n",
        "zshrc user content preserved",
    );
    assert!(!read_text(&bashrc).contains("# >>> nocturne"));
    assert!(!read_text(&zshrc).contains("# >>> nocturne"));
    for absent in [
        ".config/fish/conf.d/nocturne-path.fish",
        ".local/state/nocturne/path-blocks.tsv",
        ".local/state/nocturne/source-blocks.tsv",
        ".local/state/nocturne/shell-backups",
        ".local/state/nocturne/backups",
        ".local/share/bash-completion/completions/nocturne",
        ".local/share/zsh/site-functions/_nocturne",
    ] {
        assert_absent(&s.path(absent));
    }
    assert_file(&s.path(".local/bin/nocturne"));
    assert_copy_of(
        &s.path(".local/share/fish/completions/nocturne.fish"),
        &repo("cli/completions/nocturne.fish"),
    );
    s.run(&["--skip-packages"]).ok("idempotent setup exit code");
    assert_eq_str(
        &read_text(&bashrc),
        "alias ll='ls -l'\n",
        "bashrc unchanged on rerun",
    );
    assert_absent(&fish_path);
    fs::remove_file(s.path(".local/bin/nocturne")).unwrap();
    s.write_home(".local/bin/nocturne", "user wrapper\n");
    s.run(&["uninstall"]).ok("uninstall exit code");
    assert_eq_str(
        &read_text(&bashrc),
        "alias ll='ls -l'\n",
        "uninstall leaves bashrc untouched",
    );
    assert_eq_str(
        &read_text(&zshrc),
        "keep zsh\n",
        "uninstall leaves zshrc untouched",
    );
    assert_absent(&state_dir.join("path-blocks.tsv"));
    assert_absent(&state_dir.join("source-blocks.tsv"));
    assert_absent(&s.path(".local/share/bash-completion/completions/nocturne"));
    assert_absent(&s.path(".local/share/zsh/site-functions/_nocturne"));
    assert_absent(&s.path(".local/share/fish/completions/nocturne.fish"));
    assert_contains(&s.read_home(".local/bin/nocturne"), "user wrapper");
    assert_eq!(
        read_text(&s.pacman.join("login-shell")).trim_end(),
        "/usr/bin/bash",
        "uninstall restores login shell"
    );
}

#[test]
fn default_shell_setup_and_restore() {
    let s = preinstall_all_sb();
    let state_file = s.path(".local/state/nocturne/default-shell.tsv");
    let fish = s.stub("fish");
    let user = {
        let out = std::process::Command::new("id")
            .arg("-un")
            .output()
            .unwrap();
        String::from_utf8_lossy(&out.stdout).trim().to_string()
    };
    let out = s.run(&["--skip-packages", "--dry-run"]);
    out.ok("dry-run default shell exit code").contains(&format!(
        "[dry-run] chsh -s {} {}",
        fish.display(),
        user
    ));
    assert_absent(&s.pacman.join("chsh.log"));
    assert_eq!(
        read_text(&s.pacman.join("login-shell")),
        "/usr/bin/bash\n",
        "dry-run leaves login shell unchanged"
    );
    assert_absent(&state_file);
    let out = s.run_env(&[("TEST_CHSH_FAIL", "1")], &["--skip-packages"]);
    out.ok("chsh failure should not fail setup")
        .contains(&format!(
            "Could not change login shell to {}.",
            fish.display()
        ));
    assert_eq!(
        read_text(&s.pacman.join("login-shell")),
        "/usr/bin/bash\n",
        "failed chsh leaves login shell unchanged"
    );
    assert_absent(&state_file);
    let out = s.run(&["--skip-packages"]);
    out.ok("setup applies fish login shell");
    assert_eq!(
        read_text(&s.pacman.join("login-shell")),
        format!("{}\n", fish.display()),
        "login shell set to fish"
    );
    assert_eq!(
        read_text(&state_file),
        format!("/usr/bin/bash\t{}\n", fish.display()),
        "saved shell state"
    );
    out.contains(&format!(
        "Login shell set to {} (was /usr/bin/bash).",
        fish.display()
    ));
    out.contains(&format!(
        "Login shell: {} (fish: {})",
        fish.display(),
        fish.display()
    ));
    fs::write(s.pacman.join("chsh.log"), "").unwrap();
    let out = s.run(&["--skip-packages"]);
    out.ok("idempotent setup exit code")
        .contains(&format!("Login shell is already {}.", fish.display()));
    assert_eq!(
        read_text(&s.pacman.join("chsh.log")).lines().count(),
        0,
        "rerun should not invoke chsh"
    );
    assert_eq!(
        read_text(&state_file),
        format!("/usr/bin/bash\t{}\n", fish.display()),
        "state preserved on rerun"
    );
    fs::write(s.pacman.join("login-shell"), "/usr/bin/zsh\n").unwrap();
    let out = s.run(&["uninstall"]);
    out.ok("uninstall with user-changed shell")
        .contains(&format!(
            "Login shell is /usr/bin/zsh, not the Nocturne-managed {}; leaving it unchanged.",
            fish.display()
        ));
    assert_eq!(
        read_text(&s.pacman.join("login-shell")),
        "/usr/bin/zsh\n",
        "user-changed shell preserved"
    );
    assert_absent(&state_file);
    s.run(&["--skip-packages"])
        .ok("setup after user shell change");
    assert_eq!(
        read_text(&state_file),
        format!("/usr/bin/zsh\t{}\n", fish.display()),
        "saved shell state for changed previous shell"
    );
    let out = s.run(&["uninstall"]);
    out.ok("uninstall restores previous shell")
        .contains("Restored login shell to /usr/bin/zsh.");
    assert_eq!(
        read_text(&s.pacman.join("login-shell")),
        "/usr/bin/zsh\n",
        "restored previous login shell"
    );
    assert_absent(&state_file);
    s.run(&["--skip-packages"])
        .ok("setup before restore failure");
    let out = s.run_env(&[("TEST_CHSH_FAIL", "1")], &["uninstall"]);
    out.ok("uninstall survives restore failure")
        .contains("Could not restore login shell to /usr/bin/zsh.");
    assert_eq!(
        read_text(&s.pacman.join("login-shell")),
        format!("{}\n", fish.display()),
        "failed restore leaves login shell unchanged"
    );
    assert_file(&state_file);
    s.run(&["uninstall"]).ok("uninstall retries restore");
    assert_eq!(
        read_text(&s.pacman.join("login-shell")),
        "/usr/bin/zsh\n",
        "restored login shell after retry"
    );
    assert_absent(&state_file);
}

#[test]
fn prune_rotation() {
    let s = Sandbox::new();
    let backup_root = s.path(".local/state/nocturne/backups");
    for name in [
        "20260101-000001",
        "20260102-000001",
        "20260103-000001",
        "20260103-000002-pre-restore",
    ] {
        let dir = backup_root.join(name);
        s.mkdir(&dir.join(".config/nocturne/niri"));
        s.write(
            &dir.join("manifest.tsv"),
            "file\t.config/nocturne/niri/config.kdl\t-\n",
        );
        s.write(
            &dir.join(".config/nocturne/niri/config.kdl"),
            &format!("{name}\n"),
        );
    }
    s.mkdir(&backup_root.join("not-a-snapshot"));
    s.run(&["prune", "2"]).ok("prune exit code");
    assert_absent(&backup_root.join("20260101-000001"));
    assert_absent(&backup_root.join("20260102-000001"));
    assert_file(&backup_root.join("20260103-000001/manifest.tsv"));
    assert_file(&backup_root.join("20260103-000002-pre-restore/manifest.tsv"));
    assert_dir(&backup_root.join("not-a-snapshot"));
    let out = s.run(&["--dry-run", "prune", "1"]);
    out.ok("prune dry-run exit code").contains(&format!(
        "[dry-run] prune backup snapshot {}",
        backup_root.join("20260103-000001").display()
    ));
    assert_file(&backup_root.join("20260103-000001/manifest.tsv"));
    s.run(&["prune", "1"]).ok("prune final exit code");
    assert_absent(&backup_root.join("20260103-000001"));
    assert_file(&backup_root.join("20260103-000002-pre-restore/manifest.tsv"));
    assert_dir(&backup_root.join("not-a-snapshot"));
    s.run(&["prune", "0"])
        .fail("prune 0 should fail")
        .contains("Backup retention must be a positive integer: 0");
    s.run(&["prune", "1234567"])
        .fail("prune with overlong retention should fail")
        .contains("Backup retention must be a positive integer: 1234567");
}

#[test]
fn restore_retention_and_ownership() {
    let s = Sandbox::new();
    s.mkdir(&s.path(".config/nocturne/niri"));
    s.mkdir(&s.path(".config/nocturne/kitty"));
    s.write_home(".config/nocturne/niri/config.kdl", "old niri\n");
    s.run(&["--skip-packages", "--backup-retention", "1"])
        .ok("setup exit code");
    let backup_root = s.path(".local/state/nocturne/backups");
    let snap = single_snapshot(&s);
    let niri = s.path(".config/nocturne/niri/config.kdl");
    fs::remove_file(&niri).unwrap();
    s.write(&niri, "current niri\n");
    let kitty = s.path(".config/nocturne/kitty/kitty.conf");
    let _ = fs::remove_file(&kitty);
    s.link(Path::new("/tmp/foreign-kitty"), &kitty);
    let out = s.run_env(&[("NOCTURNE_BACKUP_RETENTION", "1")], &["restore"]);
    out.ok("restore exit code");
    assert_contains(&read_text(&niri), "old niri");
    assert_not_symlink(&niri);
    let pre = find_dir(&backup_root, |name| name.ends_with("-pre-restore"))
        .expect("expected pre-restore snapshot");
    assert_contains(
        &read_text(&pre.join(".config/nocturne/niri/config.kdl")),
        "current niri",
    );
    assert_symlink(&kitty);
    assert_eq!(
        fs::read_link(&kitty).unwrap(),
        Path::new("/tmp/foreign-kitty"),
        "foreign symlink target"
    );
    assert_eq!(
        count_dirs(&backup_root),
        2,
        "restore keeps source and pre-restore snapshots"
    );
    assert_file(&snap.join("manifest.tsv"));
}

#[test]
fn integration_wrappers_and_conflicts() {
    let s = preinstall_all_sb();
    for rel in [
        ".config/niri",
        ".config/noctalia",
        ".config/kitty",
        ".local/bin",
        ".config/systemd/user/niri.service.d",
    ] {
        s.mkdir(&s.path(rel));
    }
    s.write_home(".config/niri/config.kdl", "native niri\n");
    s.write_home(".config/noctalia/config.toml", "native noctalia\n");
    s.write_home(".config/kitty/kitty.conf", "native kitty config\n");
    s.write_home(".local/bin/kitty", "native kitty wrapper\n");
    s.write_home(
        ".config/systemd/user/niri.service.d/nocturne.conf",
        "native niri drop-in\n",
    );
    s.write_home(".bashrc", "alias keep='true'\n");
    s.run(&["--skip-packages"])
        .ok("integration setup exit code");
    assert_contains(&s.read_home(".config/niri/config.kdl"), "native niri");
    assert_contains(
        &s.read_home(".config/noctalia/config.toml"),
        "native noctalia",
    );
    assert_contains(
        &s.read_home(".config/kitty/kitty.conf"),
        "native kitty config",
    );
    assert_eq_str(
        &s.read_home(".bashrc"),
        "alias keep='true'\n",
        "user bashrc preserved",
    );
    for (target, source) in [
        (
            ".config/nocturne/niri/config.kdl",
            "stow/niri/.config/nocturne/niri/config.kdl",
        ),
        (
            ".config/nocturne/kitty/kitty.conf",
            "stow/kitty/.config/nocturne/kitty/kitty.conf",
        ),
        (".local/bin/kitty", "data/integration/wrapper.sh"),
        (".local/bin/noctalia", "data/integration/wrapper.sh"),
        (".local/bin/starship", "data/integration/wrapper.sh"),
        (".local/bin/btop", "data/integration/wrapper.sh"),
        (".local/bin/htop", "data/integration/wrapper.sh"),
        (
            ".config/systemd/user/niri.service.d/nocturne.conf",
            "data/integration/niri.service.conf",
        ),
    ] {
        assert_copy_of(&s.path(target), &repo(source));
    }
    let snap = single_snapshot(&s);
    assert_file(&snap.join("manifest.tsv"));
    assert_contains(&read_text(&snap.join("manifest.tsv")), ".local/bin/kitty");
    assert_contains(
        &read_text(&snap.join("manifest.tsv")),
        ".config/systemd/user/niri.service.d/nocturne.conf",
    );
    assert_contains(
        &read_text(&snap.join(".local/bin/kitty")),
        "native kitty wrapper",
    );
    assert_contains(
        &read_text(&snap.join(".config/systemd/user/niri.service.d/nocturne.conf")),
        "native niri drop-in",
    );
    assert_absent(&s.path(".local/state/nocturne/shell-backups"));
    let wrapper_log = s.pacman.join("wrapper.log");
    for cmd in ["kitty", "noctalia", "starship", "fastfetch", "btop", "htop"] {
        s.write(&s.stub(cmd), "#!/usr/bin/env bash\n{\n    printf 'args=%s\\n' \"$*\"\n    printf 'KITTY_CONFIG_DIRECTORY=%s\\n' \"${KITTY_CONFIG_DIRECTORY-}\"\n    printf 'NOCTALIA_CONFIG_HOME=%s\\n' \"${NOCTALIA_CONFIG_HOME-}\"\n    printf 'STARSHIP_CONFIG=%s\\n' \"${STARSHIP_CONFIG-}\"\n    printf 'HTOPRC=%s\\n' \"${HTOPRC-}\"\n} >> \"$TEST_WRAPPER_LOG\"\n");
        fs::set_permissions(s.stub(cmd), fs::Permissions::from_mode(0o755)).unwrap();
    }
    let root = s.path(".config/nocturne");
    let wrapper_run = |cmd: &str, args: &[&str]| -> String {
        fs::write(&wrapper_log, "").unwrap();
        let output = std::process::Command::new(s.path(&format!(".local/bin/{cmd}")))
            .args(args)
            .env_clear()
            .env("HOME", &s.home)
            .env(
                "PATH",
                format!(
                    "{}:{}:{}",
                    s.path(".local/bin").display(),
                    s.stubs.display(),
                    s.sandbox_bin.display()
                ),
            )
            .env("TEST_WRAPPER_LOG", &wrapper_log)
            .output()
            .unwrap();
        assert!(
            output.status.success(),
            "wrapper {cmd} failed: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        read_text(&wrapper_log)
    };
    assert_contains(&wrapper_run("kitty", &["--version"]), "args=--version");
    assert_contains(
        &wrapper_run("kitty", &["--version"]),
        &format!("KITTY_CONFIG_DIRECTORY={}/kitty", root.display()),
    );
    assert_contains(
        &wrapper_run("noctalia", &["msg"]),
        &format!("NOCTALIA_CONFIG_HOME={}", root.display()),
    );
    assert_contains(
        &wrapper_run("starship", &["--version"]),
        &format!("STARSHIP_CONFIG={}/starship/starship.toml", root.display()),
    );
    assert_contains(
        &wrapper_run("fastfetch", &["--logo-only"]),
        &format!(
            "args=--config {}/fastfetch/config.jsonc --logo-only",
            root.display()
        ),
    );
    assert_contains(
        &wrapper_run("btop", &["--version"]),
        &format!(
            "args=--config {}/btop/btop.conf --themes-dir {}/.local/state/nocturne/theme --version",
            root.display(),
            s.home.display()
        ),
    );
    assert_contains(
        &wrapper_run("htop", &["--version"]),
        &format!(
            "HTOPRC={}/.local/state/nocturne/theme/htoprc",
            s.home.display()
        ),
    );
    s.run(&["uninstall"]).ok("integration uninstall exit code");
    assert_contains(&s.read_home(".config/niri/config.kdl"), "native niri");
    assert_contains(
        &s.read_home(".config/noctalia/config.toml"),
        "native noctalia",
    );
    assert_contains(
        &s.read_home(".config/kitty/kitty.conf"),
        "native kitty config",
    );
    assert_eq_str(
        &s.read_home(".bashrc"),
        "alias keep='true'\n",
        "uninstall preserves user bashrc",
    );
    for absent in [
        ".config/nocturne/niri/config.kdl",
        ".config/nocturne/kitty/kitty.conf",
        ".local/bin/kitty",
        ".local/bin/noctalia",
        ".local/bin/starship",
        ".config/systemd/user/niri.service.d/nocturne.conf",
    ] {
        assert_absent(&s.path(absent));
    }
    s.run(&["restore"]).ok("integration restore exit code");
    assert_file(&s.path(".local/bin/kitty"));
    assert_not_symlink(&s.path(".local/bin/kitty"));
    assert_contains(&s.read_home(".local/bin/kitty"), "native kitty wrapper");
    assert_contains(
        &s.read_home(".config/systemd/user/niri.service.d/nocturne.conf"),
        "native niri drop-in",
    );
    assert_contains(&s.read_home(".config/niri/config.kdl"), "native niri");
}

#[test]
fn restore_rejects_unsafe_snapshots() {
    let s = Sandbox::new();
    let backup_root = s.path(".local/state/nocturne/backups");
    let marker = s.path(".config/nocturne/niri/config.kdl");
    s.mkdir(&backup_root);
    s.mkdir(marker.parent().unwrap());
    s.write(&marker, "current config\n");
    s.run(&["restore", "../outside"])
        .fail("restore should reject traversal snapshot names")
        .contains("Backup snapshot must be a snapshot directory inside");
    s.mkdir(&backup_root.join("target"));
    s.mkdir(&s.path("elsewhere"));
    s.write(
        &backup_root.join("target/manifest.tsv"),
        "file\t.config/nocturne/niri/config.kdl\t-\n",
    );
    s.link(&backup_root.join("target"), &backup_root.join("linkedsnap"));
    s.run(&["restore", "linkedsnap"])
        .fail("restore should reject snapshot directory symlinks")
        .contains("Backup snapshot must be a snapshot directory inside");
    s.write(
        &s.path("elsewhere/manifest.tsv"),
        "file\t.config/nocturne/niri/config.kdl\t-\n",
    );
    s.mkdir(&backup_root.join("linkedmanifest"));
    s.link(
        &s.path("elsewhere/manifest.tsv"),
        &backup_root.join("linkedmanifest/manifest.tsv"),
    );
    s.run(&["restore", "linkedmanifest"])
        .fail("restore should reject manifest symlinks")
        .contains("Backup snapshot must be a snapshot directory inside");
    let cases: &[(&str, &str, &str)] = &[
        (
            "bad-tabs",
            "file\t.config/x\t-\textra\n",
            "Malformed entry in manifest",
        ),
        (
            "bad-path",
            "file\t../escape\t-\n",
            "Invalid path in manifest: ../escape",
        ),
        (
            "bad-extra",
            "file\t.config/x\tnot-dash\n",
            "Invalid extra field for file manifest entry",
        ),
        (
            "bad-type",
            "fifo\t.config/x\t-\n",
            "Invalid entry type in manifest: fifo",
        ),
        (
            "bad-target",
            "symlink\t.config/nocturne/link\tbad\u{1}target\n",
            "Invalid symlink target in manifest entry: .config/nocturne/link",
        ),
    ];
    for (name, manifest, expected) in cases {
        s.mkdir(&backup_root.join(name));
        s.write(&backup_root.join(name).join("manifest.tsv"), manifest);
        s.run(&["restore", name])
            .fail(&format!("restore should reject {name}"))
            .contains(expected);
    }
    s.mkdir(&backup_root.join("bad-kind/.config/nocturne/niri"));
    s.link(
        Path::new("/etc/passwd"),
        &backup_root.join("bad-kind/.config/nocturne/niri/config.kdl"),
    );
    s.write(
        &backup_root.join("bad-kind/manifest.tsv"),
        "file\t.config/nocturne/niri/config.kdl\t-\n",
    );
    s.run(&["restore", "bad-kind"])
        .fail("restore should reject manifest type mismatches")
        .contains("Snapshot entry does not match its manifest type");
    s.mkdir(&backup_root.join("bad-parent"));
    s.mkdir(&s.path("outside-parent/nocturne/niri"));
    s.write(
        &s.path("outside-parent/nocturne/niri/config.kdl"),
        "outside\n",
    );
    s.link(
        &s.path("outside-parent"),
        &backup_root.join("bad-parent/.config"),
    );
    s.write(
        &backup_root.join("bad-parent/manifest.tsv"),
        "file\t.config/nocturne/niri/config.kdl\t-\n",
    );
    s.run(&["restore", "bad-parent"])
        .fail("restore should reject symlinked snapshot parent components")
        .contains("Snapshot entry does not match its manifest type");
    s.mkdir(&backup_root.join("duplicate/.config/nocturne"));
    s.write(
        &backup_root.join("duplicate/.config/nocturne/file"),
        "snapshot\n",
    );
    s.write(
        &backup_root.join("duplicate/manifest.tsv"),
        "file\t.config/nocturne/file\t-\nfile\t.config/nocturne/file\t-\n",
    );
    s.run(&["restore", "duplicate"])
        .fail("restore should reject duplicate manifest paths")
        .contains("Duplicate path in manifest: .config/nocturne/file");
    s.mkdir(&backup_root.join("empty"));
    s.write(&backup_root.join("empty/manifest.tsv"), "");
    s.run(&["restore", "empty"])
        .fail("restore should reject empty manifests")
        .contains("Snapshot manifest is empty");
    assert_eq_str(
        &read_text(&marker),
        "current config\n",
        "current config after rejected restores",
    );
    let pre_restore = fs::read_dir(&backup_root)
        .unwrap()
        .filter_map(Result::ok)
        .filter(|e| e.file_name().to_string_lossy().ends_with("-pre-restore"))
        .count();
    assert_eq!(
        pre_restore, 0,
        "no pre-restore snapshots after rejected restores"
    );
}

#[test]
fn restore_failure_rolls_back() {
    let s = Sandbox::new();
    let backup_root = s.path(".local/state/nocturne/backups");
    let snap = backup_root.join("20260101-000001");
    let niri = s.path(".config/nocturne/niri/config.kdl");
    let locked = s.path(".config/locked");
    let locked_target = locked.join("second");
    s.mkdir(niri.parent().unwrap());
    s.mkdir(&locked);
    s.mkdir(&snap.join(".config/nocturne/niri"));
    s.mkdir(&snap.join(".config/locked"));
    s.write(&niri, "current niri\n");
    let niri_snap = snap.join(".config/nocturne/niri/config.kdl");
    s.write(&niri_snap, "snapshot niri\n");
    s.write(&snap.join(".config/locked/second"), "snapshot second\n");
    s.write(
        &snap.join("manifest.tsv"),
        "file\t.config/nocturne/niri/config.kdl\t-\nfile\t.config/locked/second\t-\n",
    );
    fs::set_permissions(&locked, fs::Permissions::from_mode(0o555)).unwrap();
    let out = s.run(&["restore", "20260101-000001"]);
    fs::set_permissions(&locked, fs::Permissions::from_mode(0o755)).unwrap();
    out.fail("restore should fail when a copy fails")
        .contains("Restore failed after 1 of 2 entries. Rolling back.");
    assert_contains(&read_text(&niri), "current niri");
    assert_absent(&locked_target);
    assert_contains(&read_text(&niri_snap), "snapshot niri");
    let pre_restore = fs::read_dir(&backup_root)
        .unwrap()
        .filter_map(Result::ok)
        .filter(|e| e.file_name().to_string_lossy().contains("-pre-restore"))
        .count();
    assert_eq!(
        pre_restore, 0,
        "pre-restore snapshot after successful rollback"
    );
}

#[test]
fn wrapper_recursion_and_relative_path() {
    let s = Sandbox::new();
    let selfbin = s.path("selfbin");
    s.mkdir(&selfbin);
    s.link(&repo("data/integration/wrapper.sh"), &selfbin.join("kitty"));
    s.write(&s.stub("kitty"), "#!/usr/bin/env bash\nprintf 'stub args=%s config=%s\\n' \"$*\" \"${KITTY_CONFIG_DIRECTORY-}\"\n");
    fs::set_permissions(s.stub("kitty"), fs::Permissions::from_mode(0o755)).unwrap();
    let out = std::process::Command::new(selfbin.join("kitty"))
        .arg("--version")
        .env_clear()
        .env("HOME", &s.home)
        .env(
            "PATH",
            format!(
                "{}:{}:{}",
                selfbin.display(),
                s.stubs.display(),
                s.sandbox_bin.display()
            ),
        )
        .output()
        .unwrap();
    let text = String::from_utf8_lossy(&out.stdout);
    assert_contains(
        &text,
        &format!(
            "stub args=--version config={}/.config/nocturne/kitty",
            s.home.display()
        ),
    );
    let selfbin2 = s.path("selfbin2");
    let work = s.path("work");
    s.mkdir(&selfbin2);
    s.mkdir(&work.join("bin"));
    s.link(
        &repo("data/integration/wrapper.sh"),
        &selfbin2.join("kitty"),
    );
    s.write(&work.join("bin/kitty"), "#!/usr/bin/env bash\nprintf 'relative args=%s config=%s\\n' \"$*\" \"${KITTY_CONFIG_DIRECTORY-}\"\n");
    fs::set_permissions(work.join("bin/kitty"), fs::Permissions::from_mode(0o755)).unwrap();
    let out = std::process::Command::new(selfbin2.join("kitty"))
        .arg("--version")
        .current_dir(&work)
        .env_clear()
        .env("HOME", &s.home)
        .env(
            "PATH",
            format!("bin:{}:{}", s.stubs.display(), s.sandbox_bin.display()),
        )
        .output()
        .unwrap();
    let text = String::from_utf8_lossy(&out.stdout);
    assert_contains(
        &text,
        &format!(
            "relative args=--version config={}/.config/nocturne/kitty",
            s.home.display()
        ),
    );
}

#[test]
fn harness_setup_and_mandatory_skills() {
    let s = preinstall_all_sb();
    for rel in [
        ".config/opencode",
        ".config/rtk",
        ".agents/skills/old-skill",
        ".claude/skills",
        ".local/state/skills",
    ] {
        s.mkdir(&s.path(rel));
    }
    s.write_home(
        ".config/opencode/opencode.json",
        r#"{
  "instructions": ["/keep/policy.md"],
  "rtk_instruction": true,
  "rtk_compress": true,
  "ponytail": "ultra",
  "caveman": "ultra",
  "custom": {"keep": true}
}
"#,
    );
    s.write_home(".agents/skills/old-skill/SKILL.md", "old skill\n");
    s.link(
        Path::new("../../.agents/skills/old-skill"),
        &s.path(".claude/skills/old-skill"),
    );
    s.write_home(
        ".local/state/skills/.skill-lock.json",
        "{\"version\":3,\"skills\":{\"old-skill\":{}}}\n",
    );
    s.write_home(".config/rtk/pipeline.toml", "schema_version = 1\n");
    let out = s.run(&["--skip-packages"]);
    out.ok("harness setup exit code");
    out.contains("OpenCode harness ready.");
    out.contains("Harness: OpenCode, Caveman, RTK, Ponytail");
    out.contains("Harness skills: 27 required");
    out.contains("Backed up previous skills to");
    assert_copy_of(
        &s.path(".config/opencode/cli.json"),
        &repo("stow/opencode/.config/opencode/cli.json"),
    );
    assert_copy_of(
        &s.path(".config/ponytail/config.json"),
        &repo("stow/opencode/.config/ponytail/config.json"),
    );
    assert_copy_of(
        &s.path(".local/bin/caveman"),
        &repo("stow/opencode/.local/bin/caveman"),
    );
    assert_executable(&s.path(".local/bin/caveman"));
    let cli = s.read_home(".config/opencode/cli.json");
    assert!(!cli.contains("rtk_instruction"));
    assert!(!cli.contains("ponytail"));
    assert_eq_str(
        &s.read_home(".config/ponytail/config.json")
            .replace(['\n', ' '], ""),
        "{\"defaultMode\":\"ultra\"}",
        "ponytail mode",
    );
    let cfg_path = s.path(".config/opencode/opencode.json");
    let jq = |expr: &str| -> String {
        let out = std::process::Command::new("jq")
            .args(["-r", expr])
            .arg(&cfg_path)
            .output()
            .unwrap();
        assert!(
            out.status.success(),
            "jq {expr}: {}",
            String::from_utf8_lossy(&out.stderr)
        );
        String::from_utf8_lossy(&out.stdout).trim_end().to_string()
    };
    assert_eq_str(
        &jq(".provider.openai.options.baseURL"),
        "http://127.0.0.1:8787/w/opencode/openai/v1",
        "openai proxy route",
    );
    assert_eq_str(
        &jq(".provider.anthropic.options.baseURL"),
        "http://127.0.0.1:8787/w/opencode/anthropic/v1",
        "anthropic proxy route",
    );
    assert_eq_str(
        &jq(".provider[\"opencode-go\"].options.baseURL"),
        "http://127.0.0.1:8787/w/opencode/compat/opencode-go/v1",
        "opencode-go proxy route",
    );
    assert_eq_str(
        &jq(".mcp.caveman.command[0]"),
        &s.path(".caveman/bin/caveman-mcp").display().to_string(),
        "caveman MCP path",
    );
    assert_eq_str(&jq(".mcp.caveman.enabled"), "true", "caveman MCP enabled");
    assert_eq_str(
        &jq(".plugins | index(\"@dietrichgebert/ponytail\") != null"),
        "true",
        "ponytail plugin listed",
    );
    assert_eq_str(
        &jq(".custom.keep"),
        "true",
        "existing user config preserved",
    );
    assert_eq_str(
        &jq(".instructions[0]"),
        "/keep/policy.md",
        "existing instructions preserved",
    );
    assert_eq_str(&jq("has(\"rtk_instruction\") or has(\"rtk_compress\") or has(\"ponytail\") or has(\"caveman\")"), "false", "unused OpenCode keys removed");
    assert_contains(
        &s.read_home(".local/state/nocturne/harness-backups/opencode.json"),
        "\"custom\": {\"keep\": true}",
    );
    assert_contains(&s.read_home(".caveman/caveman.yaml"), "mode: compress");
    assert_contains(
        &s.read_home(".caveman/caveman.yaml"),
        "savings_profile: max",
    );
    assert_contains(
        &s.read_home(".caveman/caveman.yaml"),
        "trim_level: smart_max",
    );
    let cloud_path = s.path(".caveman/cloud.json");
    let cloud_jq = |expr: &str| -> String {
        let out = std::process::Command::new("jq")
            .args(["-r", expr])
            .arg(&cloud_path)
            .output()
            .unwrap();
        assert!(out.status.success());
        String::from_utf8_lossy(&out.stdout).trim_end().to_string()
    };
    assert_eq_str(
        &cloud_jq(".modules[\"waste-fixes\"]"),
        "true",
        "caveman waste-fixes",
    );
    assert_eq_str(
        &cloud_jq(".modules.routing"),
        "false",
        "caveman routing off",
    );
    assert_eq_str(
        &cloud_jq(".telemetry.enabled"),
        "false",
        "caveman telemetry off",
    );
    assert_file(&s.path(".config/opencode/plugins/caveman-native.js"));
    assert_file(&s.path(".config/opencode/plugins/rtk.ts"));
    assert_file(&s.path(".claude/RTK.md"));
    assert_contains(&s.read_home(".claude/CLAUDE.md"), "@RTK");
    assert_absent(&s.path(".config/rtk/pipeline.toml"));
    let skills_dir = s.path(".config/opencode/skills");
    assert_eq!(
        count_dirs(&skills_dir),
        27,
        "mandatory skill directory count"
    );
    for skill in [
        "audit-context-building",
        "codeql",
        "gh-cli",
        "obsidian-markdown",
        "defuddle",
        "doc-coauthoring",
        "skill-creator",
    ] {
        assert_file(&skills_dir.join(skill).join("SKILL.md"));
    }
    assert_absent(&skills_dir.join("old-skill"));
    assert_absent(&s.path(".agents/skills/old-skill"));
    assert_absent(&s.path(".claude/skills/old-skill"));
    assert_eq!(
        fs::read_dir(s.path(".agents/skills"))
            .map(|it| it.filter_map(Result::ok).count())
            .unwrap_or(0),
        0,
        "compatibility skills directory should be empty"
    );
    assert_eq!(
        fs::read_dir(s.path(".claude/skills"))
            .map(|it| it.filter_map(Result::ok).count())
            .unwrap_or(0),
        0,
        "Claude skills directory should be empty"
    );
    assert_absent(&s.path(".local/state/skills/.skill-lock.json"));
    let backup_skill = fs::read_dir(s.path(".local/state/nocturne/harness-backups"))
        .unwrap()
        .filter_map(Result::ok)
        .map(|e| e.path().join("agents/old-skill/SKILL.md"))
        .find(|p| p.exists())
        .expect("backup skill");
    assert_file(&backup_skill);
    let backup_count = count_dirs(&s.path(".local/state/nocturne/harness-backups"));
    s.run(&["--skip-packages"]).ok("harness rerun exit code");
    assert_eq_str(
        &jq(".custom.keep"),
        "true",
        "user config preserved on rerun",
    );
    assert_eq!(count_dirs(&skills_dir), 27, "skills count on rerun");
    assert_eq!(
        count_dirs(&s.path(".local/state/nocturne/harness-backups")),
        backup_count,
        "no extra skills backup on rerun"
    );
    let log = read_text(&s.pacman.join("harness.log"));
    let needles = vec![
        format!("npm install --global --prefix {}/.caveman/cli @caveman-ai/cli@latest", s.home.display()),
        "caveman setup --install".to_string(),
        "caveman telemetry off".to_string(),
        "caveman tools config set think.mode compress".to_string(),
        "caveman tools config set execute.proxy true".to_string(),
        "caveman enable opencode".to_string(),
        "curl -fsSL https://raw.githubusercontent.com/rtk-ai/rtk/refs/heads/master/install.sh -o".to_string(),
        "rtk telemetry disable".to_string(),
        "rtk config recall sqlite".to_string(),
        "rtk init -g --opencode --no-patch".to_string(),
        "opencode plugin add @dietrichgebert/ponytail".to_string(),
        "npx --yes skills@latest add trailofbits/skills -g -a opencode -y --copy --skill audit-context-building".to_string(),
        "npx --yes skills@latest add kepano/obsidian-skills -g -a opencode -y --copy --skill obsidian-markdown".to_string(),
        "npx --yes skills@latest add anthropics/skills -g -a opencode -y --copy --skill doc-coauthoring".to_string(),
        "--skill skill-creator".to_string(),
    ];
    for needle in &needles {
        assert_contains(&log, needle);
    }
}

#[test]
fn harness_failure_modes() {
    let s = preinstall_all_sb();
    let out = s.run_env(&[("TEST_NPM_FAIL", "1")], &["--skip-packages"]);
    out.fail("harness setup should fail when npm install fails")
        .contains("Could not install the Caveman CLI with npm.");
    let out = s.run_env(&[("TEST_CURL_FAIL", "1")], &["--skip-packages"]);
    out.fail("harness setup should fail when RTK download fails")
        .contains("Could not download the RTK installer.");
    let out = s.run_env(&[("TEST_OPENCODE_PLUGIN_FAIL", "1")], &["--skip-packages"]);
    out.fail("harness setup should fail when Ponytail plugin install fails")
        .contains("Could not install the Ponytail plugin");
    let out = s.run_env(&[("TEST_SKILLS_FAIL", "1")], &["--skip-packages"]);
    out.fail("harness setup should fail when skills install fails")
        .contains("Could not install mandatory Trail of Bits skills.");
    s.run(&["--skip-packages"])
        .ok("harness setup should recover on retry")
        .contains("OpenCode harness ready.");
}

#[test]
fn spicetify_setup_and_idempotence() {
    let s = preinstall_all_sb();
    s.mkdir(&s.path(".config/spicetify"));
    s.mkdir(&s.path(".config/spotify"));
    s.write_home(".config/spotify/prefs", "app.last-launched-version=1.2.3\n");
    s.write_home(
        ".config/spicetify/config-xpui.ini",
        &format!(
            "[Setting]\ncurrent_theme = caelestia\ncustom_setting = keep\nprefs_path             = {}/.config/spotify/prefs\n",
            s.home.display()
        ),
    );
    let out = s.run(&["--skip-packages"]);
    out.ok("spicetify setup exit code");
    out.contains("Spicetify extensions ready: adblock.js spicy-lyrics.mjs");
    out.contains("Spicetify theme ready: Nocturne");
    out.contains(&format!(
        "Spotify no-titlebar shim ready: {}/.local/lib/nocturne/cef-noframe.so",
        s.home.display()
    ));
    out.contains(&format!(
        "Spotify launcher override ready: {}/.local/share/applications/spotify.desktop",
        s.home.display()
    ));
    out.contains("Spicetify extensions: adblock.js spicy-lyrics.mjs");
    out.contains("Spicetify theme: Nocturne");
    out.contains(&format!(
        "Spotify no-titlebar shim: {}/.local/lib/nocturne/cef-noframe.so",
        s.home.display()
    ));
    let extensions = s.path(".config/spicetify/Extensions");
    assert_eq_str(
        &read_text(&extensions.join("adblock.js")),
        "// adblockify stub\n",
        "adblockify file",
    );
    assert_eq_str(
        &read_text(&extensions.join("spicy-lyrics.mjs")),
        "// spicy lyrics stub\n",
        "spicy lyrics file",
    );
    assert_eq!(
        s.mode(&extensions.join("adblock.js")),
        0o644,
        "adblockify mode"
    );
    assert_eq!(
        s.mode(&extensions.join("spicy-lyrics.mjs")),
        0o644,
        "spicy lyrics mode"
    );
    assert!(!fs::read_dir(&extensions).unwrap().any(|e| e
        .ok()
        .map(|e| e.file_name().to_string_lossy().starts_with(".nocturne."))
        .unwrap_or(false)));
    let config = s.read_home(".config/spicetify/config-xpui.ini");
    for needle in [
        "current_theme = Nocturne",
        "color_scheme = Nocturne",
        "inject_css = 1",
        "inject_theme_js = 0",
        "replace_colors = 1",
        "extensions = adblock.js|spicy-lyrics.mjs",
        "custom_setting = keep",
    ] {
        assert_contains(&config, needle);
    }
    let theme = s.path(".config/spicetify/Themes/Nocturne");
    assert_copy_of(
        &theme.join("color.ini"),
        &repo("data/spicetify/nocturne/color.ini"),
    );
    assert_copy_of(
        &theme.join("user.css"),
        &repo("data/spicetify/nocturne/user.css"),
    );
    assert_eq_str(
        read_text(&theme.join(".nocturne")).trim_end(),
        "Nocturne",
        "theme ownership marker",
    );
    assert_eq!(s.mode(&theme.join("color.ini")), 0o644, "color.ini mode");
    assert_eq!(s.mode(&theme.join("user.css")), 0o644, "user.css mode");
    let shim = s.path(".local/lib/nocturne/cef-noframe.so");
    assert_file(&shim);
    assert!(
        fs::metadata(&shim).unwrap().len() > 0,
        "compiled no-titlebar shim should not be empty"
    );
    assert!(elf_magic(&shim), "shim ELF magic");
    assert!(!fs::read_dir(shim.parent().unwrap()).unwrap().any(|e| e
        .ok()
        .map(|e| e.file_name().to_string_lossy().starts_with(".cef-noframe."))
        .unwrap_or(false)));
    let desktop = s.path(".local/share/applications/spotify.desktop");
    assert_copy_of(&desktop, &repo("data/integration/spotify.desktop"));
    assert_eq!(s.mode(&desktop), 0o644, "desktop override mode");
    assert_file(&s.path(".local/state/spicetify/Backup/xpui.spa"));
    assert_eq_str(
        &s.read_home(".config/spotify/prefs"),
        &format!("app.last-launched-version={SPOTIFY_VERSION}\n"),
        "existing prefs version updated to installed Spotify",
    );
    let log = read_text(&s.pacman.join("spicetify.log"));
    let harness = read_text(&s.pacman.join("harness.log"));
    assert_contains(&log, "spicetify -n config extensions adblock.js extensions spicy-lyrics.mjs current_theme Nocturne color_scheme Nocturne inject_css 1 inject_theme_js 0 replace_colors 1");
    assert_contains(&log, "spicetify -n backup apply");
    assert_contains(
        &harness,
        "https://raw.githubusercontent.com/rxri/spicetify-extensions/main/adblock/adblock.js",
    );
    assert_contains(
        &harness,
        "https://raw.githubusercontent.com/Spikerko/spicy-lyrics/main/builds/spicy-lyrics.mjs",
    );
    fs::write(s.pacman.join("spicetify.log"), "").unwrap();
    s.run(&["--skip-packages"]).ok("spicetify rerun exit code");
    let log = read_text(&s.pacman.join("spicetify.log"));
    assert_contains(&log, "spicetify -n apply");
    assert!(
        !log.contains("backup apply"),
        "rerun should reuse the existing Spicetify backup"
    );
    assert_eq_str(
        &read_text(&extensions.join("adblock.js")),
        "// adblockify stub\n",
        "adblockify updated on rerun",
    );
    assert_eq_str(
        read_text(&theme.join(".nocturne")).trim_end(),
        "Nocturne",
        "theme marker preserved on rerun",
    );
    assert_copy_of(
        &theme.join("user.css"),
        &repo("data/spicetify/nocturne/user.css"),
    );
    let config = s.read_home(".config/spicetify/config-xpui.ini");
    assert_eq!(
        config
            .lines()
            .filter(|l| l.starts_with("current_theme"))
            .count(),
        1,
        "single current_theme entry"
    );
    assert_eq!(
        config
            .lines()
            .filter(|l| l.starts_with("extensions"))
            .count(),
        1,
        "single extensions entry"
    );
    assert_copy_of(&desktop, &repo("data/integration/spotify.desktop"));
}

#[test]
fn spicetify_preserves_existing_extensions() {
    let s = preinstall_all_sb();
    s.mkdir(&s.path(".config/spicetify/Extensions"));
    s.mkdir(&s.path(".config/spotify"));
    s.write_home(".config/spotify/prefs", "app.last-launched-version=1.2.3\n");
    s.write_home(".config/spicetify/Extensions/adblock.js", "user adblock\n");
    s.write_home("custom-lyrics.mjs", "linked lyrics\n");
    s.link(
        &s.path("custom-lyrics.mjs"),
        &s.path(".config/spicetify/Extensions/spicy-lyrics.mjs"),
    );
    s.run(&["--skip-packages"])
        .ok("spicetify preserve exit code");
    let extensions = s.path(".config/spicetify/Extensions");
    let backup = s.path(".local/state/nocturne/spicetify-backups/Extensions");
    assert_eq_str(
        &read_text(&backup.join("adblock.js")),
        "user adblock\n",
        "existing adblock backed up",
    );
    assert_symlink(&backup.join("spicy-lyrics.mjs"));
    assert_not_symlink(&extensions.join("spicy-lyrics.mjs"));
    assert_eq_str(
        &read_text(&s.path("custom-lyrics.mjs")),
        "linked lyrics\n",
        "symlink target untouched",
    );
    assert_eq_str(
        &read_text(&extensions.join("spicy-lyrics.mjs")),
        "// spicy lyrics stub\n",
        "lyrics replaced",
    );
    s.write(&extensions.join("adblock.js"), "user modified\n");
    s.run(&["--skip-packages"])
        .ok("spicetify second rerun exit code");
    assert_eq_str(
        &read_text(&backup.join("adblock.js")),
        "user adblock\n",
        "original extension backup preserved",
    );
    assert_eq_str(
        &read_text(&extensions.join("adblock.js")),
        "// adblockify stub\n",
        "extension refreshed from upstream",
    );
}

#[test]
fn spicetify_theme_and_launcher_backups() {
    let s = preinstall_all_sb();
    s.mkdir(&s.path(".config/spicetify/Themes/Nocturne"));
    s.mkdir(&s.path(".config/spotify"));
    s.mkdir(&s.path(".local/share/applications"));
    s.write_home(".config/spotify/prefs", "app.last-launched-version=1.2.3\n");
    s.write_home(
        ".config/spicetify/Themes/Nocturne/user.css",
        "user theme css\n",
    );
    s.write_home(
        ".config/spicetify/Themes/Nocturne/color.ini",
        "user theme color\n",
    );
    s.write_home(
        ".local/share/applications/spotify.desktop",
        "user launcher\n",
    );
    s.run(&["--skip-packages"]).ok("spicetify backup exit code");
    let theme = s.path(".config/spicetify/Themes/Nocturne");
    let theme_backup = s.path(".local/state/nocturne/spicetify-backups/Themes/Nocturne");
    assert_eq_str(
        &read_text(&theme_backup.join("user.css")),
        "user theme css\n",
        "existing theme user.css backed up",
    );
    assert_eq_str(
        &read_text(&theme_backup.join("color.ini")),
        "user theme color\n",
        "existing theme color.ini backed up",
    );
    assert_copy_of(
        &theme.join("user.css"),
        &repo("data/spicetify/nocturne/user.css"),
    );
    assert_eq_str(
        read_text(&theme.join(".nocturne")).trim_end(),
        "Nocturne",
        "theme ownership marker",
    );
    let desktop = s.path(".local/share/applications/spotify.desktop");
    let desktop_backup = s.path(".local/state/nocturne/spotify-backups/spotify.desktop");
    assert_eq_str(
        &read_text(&desktop_backup),
        "user launcher\n",
        "existing launcher backed up",
    );
    assert_copy_of(&desktop, &repo("data/integration/spotify.desktop"));
    s.write(&theme.join("user.css"), "modified installed theme\n");
    s.run(&["--skip-packages"])
        .ok("spicetify backup rerun exit code");
    assert_eq_str(
        &read_text(&theme_backup.join("user.css")),
        "user theme css\n",
        "theme backup preserved",
    );
    assert_copy_of(
        &theme.join("user.css"),
        &repo("data/spicetify/nocturne/user.css"),
    );
    assert_eq_str(
        &read_text(&desktop_backup),
        "user launcher\n",
        "launcher backup preserved",
    );
}

#[test]
fn spicetify_seeds_prefs_without_first_launch() {
    let s = preinstall_all_sb();
    let out = s.run(&["--skip-packages"]);
    out.ok("Spotify setup without first launch exit code")
        .contains("Spicetify extensions ready: adblock.js spicy-lyrics.mjs")
        .contains("Spicetify: applied (matching backup and applied applications)");
    let prefs = s.path(".config/spotify/prefs");
    assert_file(&prefs);
    assert_eq_str(
        &read_text(&prefs),
        &format!("app.last-launched-version={SPOTIFY_VERSION}\n"),
        "seeded Spotify prefs",
    );
    assert_eq!(s.mode(&prefs), 0o600, "seeded prefs mode");
    assert_file(&s.path(".config/spicetify/Extensions/adblock.js"));
    assert_file(&s.path(".config/spicetify/Extensions/spicy-lyrics.mjs"));
    assert_file(&s.path(".config/spicetify/Themes/Nocturne/user.css"));
    assert_file(&s.path(".local/lib/nocturne/cef-noframe.so"));
    assert_file(&s.path(".local/share/applications/spotify.desktop"));
    assert_dir(&s.spotify.join("Apps/xpui"));
    assert_absent(&s.spotify.join("Apps/xpui.spa"));
    let log = read_text(&s.pacman.join("spicetify.log"));
    assert_contains(&log, "spicetify -n config extensions adblock.js extensions spicy-lyrics.mjs current_theme Nocturne color_scheme Nocturne inject_css 1 inject_theme_js 0 replace_colors 1");
    assert_contains(&log, &format!("prefs_path {}", prefs.display()));
    assert_contains(&log, &format!("spotify_path {}", s.spotify.display()));
    assert_contains(&log, "spicetify -n backup apply");
    assert!(!read_text(&s.pacman.join("sudo.log")).contains("chown"));
}

#[test]
fn spicetify_failure_modes() {
    let s = preinstall_all_sb();
    s.mkdir(&s.path(".config/spicetify/Extensions"));
    s.mkdir(&s.path(".config/spotify"));
    s.write_home(".config/spotify/prefs", "app.last-launched-version=1.2.3\n");
    s.write_home(".config/spicetify/Extensions/adblock.js", "keep adblock\n");
    let out = s.run_env(
        &[("TEST_SPICETIFY_DOWNLOAD_FAIL", "1")],
        &["--skip-packages"],
    );
    out.fail("spicetify setup should fail when a download fails")
        .contains("Could not download Spicetify extension adblock.js");
    assert_eq_str(
        &s.read_home(".config/spicetify/Extensions/adblock.js"),
        "keep adblock\n",
        "download failure preserves the existing extension",
    );
    assert_absent(&s.path(".config/spicetify/Extensions/spicy-lyrics.mjs"));
    assert_eq_str(
        &s.read_home(".config/spotify/prefs"),
        "app.last-launched-version=1.2.3\n",
        "download failure leaves prefs unchanged",
    );
    assert!(!fs::read_dir(s.path(".config/spicetify/Extensions"))
        .unwrap()
        .any(|e| e
            .ok()
            .map(|e| e.file_name().to_string_lossy().starts_with(".nocturne."))
            .unwrap_or(false)));
    let out = s.run_env(&[("TEST_SPICETIFY_FAIL", "1")], &["--skip-packages"]);
    out.fail("spicetify setup should fail when backup apply fails")
        .contains("Spicetify backup and apply failed.");
    assert_file(&s.path(".config/spicetify/Extensions/spicy-lyrics.mjs"));
    assert_absent(&s.path(".local/state/spicetify/Backup/xpui.spa"));
    s.run(&["--skip-packages"])
        .ok("spicetify retry exit code")
        .contains("Spicetify extensions ready: adblock.js spicy-lyrics.mjs");
    let out = s.run_env(&[("TEST_SPICETIFY_FAIL", "1")], &["--skip-packages"]);
    out.fail("spicetify setup should fail when apply fails")
        .contains("Spicetify apply failed.");
    s.run(&["--skip-packages"])
        .ok("spicetify final retry exit code")
        .contains("Spicetify: applied (matching backup and applied applications)");
}

#[test]
fn spicetify_apply_failure_cleans_seeded_prefs() {
    let s = preinstall_all_sb();
    let prefs = s.path(".config/spotify/prefs");
    let out = s.run_env(&[("TEST_SPICETIFY_FAIL", "1")], &["--skip-packages"]);
    out.fail("seed failure setup")
        .contains("Spicetify backup and apply failed.");
    assert_absent(&prefs);
    let out = s.run_env(
        &[
            ("TEST_SPICETIFY_FAIL", "1"),
            ("TEST_SPICETIFY_MUTATE_PREFS", "1"),
        ],
        &["--skip-packages"],
    );
    out.fail("mutated seed failure setup")
        .contains("Spicetify backup and apply failed.");
    assert_eq_str(
        &read_text(&prefs),
        &format!("app.last-launched-version={SPOTIFY_VERSION}\napp.user-touched=1\n"),
        "changed seeded prefs must survive apply failure",
    );
    s.run(&["--skip-packages"])
        .ok("retry after preserved seed")
        .contains("Spicetify: applied (matching backup and applied applications)");
}

#[test]
fn spicetify_updates_prefs_version_preserving_lines() {
    let s = preinstall_all_sb();
    let prefs = s.write_home(
        ".config/spotify/prefs",
        "app.some-setting=keep\napp.last-launched-version=1.2.3\napp.other=also\n",
    );
    fs::set_permissions(&prefs, fs::Permissions::from_mode(0o640)).unwrap();
    s.run(&["--skip-packages"])
        .ok("prefs version update setup exit code")
        .contains("Spicetify: applied (matching backup and applied applications)");
    assert_eq_str(
        &read_text(&prefs),
        &format!(
            "app.some-setting=keep\napp.last-launched-version={SPOTIFY_VERSION}\napp.other=also\n"
        ),
        "prefs version update preserves other lines",
    );
    assert_eq!(s.mode(&prefs), 0o640, "prefs mode preserved on update");
}

#[test]
fn spicetify_missing_prefs_version_key_stays_pending() {
    let s = preinstall_all_sb();
    let prefs = s.write_home(".config/spotify/prefs", "other=keep\n");
    fs::set_permissions(&prefs, fs::Permissions::from_mode(0o600)).unwrap();
    let out = s.run(&["--skip-packages"]);
    out.ok("missing prefs key setup exit code")
        .contains("Spotify prefs has no app.last-launched-version entry; it was left unchanged")
        .contains("Spicetify: pending (Spotify prefs has no app.last-launched-version entry)");
    assert_eq_str(
        &read_text(&prefs),
        "other=keep\n",
        "prefs without version key must not be edited",
    );
    assert_eq!(s.mode(&prefs), 0o600, "prefs mode unchanged");
    let log = read_text(&s.pacman.join("spicetify.log"));
    assert_contains(&log, "spicetify -n config extensions adblock.js");
    assert!(
        !log.contains(" apply"),
        "apply must be skipped without prefs version"
    );
    let out = s.run(&["doctor"]);
    out.ok("doctor pending Spicetify exit code")
        .contains("Spicetify: pending (Spotify prefs has no app.last-launched-version entry)");
    assert_eq_str(
        &read_text(&prefs),
        "other=keep\n",
        "doctor must not edit prefs",
    );
    assert_eq!(s.mode(&prefs), 0o600, "doctor must not change prefs mode");
}

#[test]
fn spicetify_restores_stale_backup_for_applied_apps() {
    let s = preinstall_all_sb();
    let apps = s.spotify.join("Apps");
    fs::remove_file(apps.join("xpui.spa")).unwrap();
    fs::remove_file(apps.join("login.spa")).unwrap();
    s.mkdir(&apps.join("xpui"));
    s.mkdir(&apps.join("login"));
    s.write(&apps.join("xpui/index.js"), "applied xpui\n");
    s.write(&apps.join("login/index.html"), "applied login\n");
    let backup = s.path(".local/state/spicetify/Backup");
    s.write(&backup.join("xpui.spa"), "old backup xpui\n");
    s.write(&backup.join("login.spa"), "old backup login\n");
    s.write_home(
        ".config/spicetify/config-xpui.ini",
        "[Setting]\ncurrent_theme = old\n\n[Backup]\nversion = 1.0.0\nwith = 2.0.0\n",
    );
    let out = s.run(&["--skip-packages"]);
    out.ok("stale backup setup exit code")
        .contains("Spicetify: applied (matching backup and applied applications)");
    let log = read_text(&s.pacman.join("spicetify.log"));
    let restore_at = log
        .find("spicetify -n restore backup")
        .expect("restore backup command expected");
    let backup_apply_at = log
        .find("spicetify -n backup apply")
        .expect("backup apply command expected");
    assert!(
        restore_at < backup_apply_at,
        "restore must run before backup apply:\n{log}"
    );
    let config = s.read_home(".config/spicetify/config-xpui.ini");
    assert_contains(&config, &format!("version = {SPOTIFY_VERSION}"));
    assert_contains(&config, &format!("with = {SPICETIFY_VERSION}"));
    assert_contains(&config, "current_theme = Nocturne");
    assert_dir(&apps.join("xpui"));
    assert_absent(&apps.join("xpui.spa"));
    assert_file(&backup.join("xpui.spa"));
    assert_eq_str(
        &s.read_home(".config/spotify/prefs"),
        &format!("app.last-launched-version={SPOTIFY_VERSION}\n"),
        "prefs seeded before backup repair",
    );
}

#[test]
fn spicetify_handles_spotify_ownership_when_needed() {
    let s = preinstall_all_sb();
    s.install_chown_stub();
    fs::set_permissions(&s.spotify, fs::Permissions::from_mode(0o555)).unwrap();
    fs::set_permissions(s.spotify.join("Apps"), fs::Permissions::from_mode(0o555)).unwrap();
    let out = s.run(&["--skip-packages"]);
    out.ok("ownership repair setup exit code")
        .contains("Spotify files made writable:")
        .contains("Spicetify: applied (matching backup and applied applications)");
    let uid = id_value("-u");
    let gid = id_value("-g");
    let expected = format!("chown -R {uid}:{gid} {}", s.spotify.display());
    assert_contains(&read_text(&s.pacman.join("sudo.log")), &expected);
    assert_contains(
        &read_text(&s.pacman.join("chown.log")),
        &format!("-R {uid}:{gid} {}", s.spotify.display()),
    );

    let s = preinstall_all_sb();
    s.install_chown_stub();
    fs::set_permissions(&s.spotify, fs::Permissions::from_mode(0o555)).unwrap();
    fs::set_permissions(s.spotify.join("Apps"), fs::Permissions::from_mode(0o555)).unwrap();
    let out = s.run_env(&[("TEST_CHOWN_FAIL", "1")], &["--skip-packages"]);
    out.ok("ownership failure must not fail setup")
        .contains("Could not make")
        .contains("Spicetify setup will continue, but apply is pending")
        .contains("Spicetify: pending (Spotify files are not writable by the current user)");
    let log = read_text(&s.pacman.join("spicetify.log"));
    assert!(
        !log.contains(" apply"),
        "apply must be skipped when ownership fails"
    );
    fs::set_permissions(&s.spotify, fs::Permissions::from_mode(0o755)).unwrap();
    fs::set_permissions(s.spotify.join("Apps"), fs::Permissions::from_mode(0o755)).unwrap();
}

#[test]
fn spotify_wrapper_and_uninstall() {
    let s = preinstall_all_sb();
    s.mkdir(&s.path(".local/share/applications"));
    s.write_home(
        ".local/share/applications/spotify.desktop",
        "user launcher\n",
    );
    s.run(&["--skip-packages"]).ok("spotify setup exit code");
    let shim = s.path(".local/lib/nocturne/cef-noframe.so");
    assert_copy_of(
        &s.path(".local/bin/spotify"),
        &repo("data/integration/wrapper.sh"),
    );
    s.write(
        &s.stub("spotify"),
        "#!/usr/bin/env bash\nprintf 'preload=%s args=%s\\n' \"${LD_PRELOAD-}\" \"$*\"\n",
    );
    fs::set_permissions(s.stub("spotify"), fs::Permissions::from_mode(0o755)).unwrap();
    let run_wrapper = |extra_env: &[(&str, String)]| -> String {
        let mut cmd = std::process::Command::new(s.path(".local/bin/spotify"));
        cmd.arg("--uri=spotify:track:test")
            .env_clear()
            .env("HOME", &s.home)
            .env(
                "PATH",
                format!(
                    "{}:{}:{}",
                    s.path(".local/bin").display(),
                    s.stubs.display(),
                    s.sandbox_bin.display()
                ),
            );
        for (k, v) in extra_env {
            cmd.env(k, v);
        }
        let out = cmd.output().unwrap();
        format!(
            "{}{}",
            String::from_utf8_lossy(&out.stdout),
            String::from_utf8_lossy(&out.stderr)
        )
    };
    let out = run_wrapper(&[]);
    assert_contains(
        &out,
        &format!("preload={} args=--uri=spotify:track:test", shim.display()),
    );
    let out = run_wrapper(&[("LD_PRELOAD", shim.display().to_string())]);
    assert_contains(
        &out,
        &format!("preload={}:{} args=", shim.display(), shim.display()),
    );
    fs::remove_file(&shim).unwrap();
    let out = run_wrapper(&[]);
    assert_contains(&out, "preload= args=");
    s.run(&["uninstall"]).ok("spotify uninstall exit code");
    assert_absent(&s.path(".local/bin/spotify"));
    assert_absent(&shim);
    assert_eq_str(
        &s.read_home(".local/share/applications/spotify.desktop"),
        "user launcher\n",
        "backed-up launcher restored on uninstall",
    );
    fs::remove_file(s.path(".local/share/applications/spotify.desktop")).unwrap();
    s.run(&["--skip-packages"])
        .ok("spotify reinstall exit code");
    assert_copy_of(
        &s.path(".local/share/applications/spotify.desktop"),
        &repo("data/integration/spotify.desktop"),
    );
    s.run(&["uninstall"])
        .ok("spotify second uninstall exit code");
    assert_absent(&s.path(".local/share/applications/spotify.desktop"));
}

#[test]
fn spicetify_dry_run_and_missing() {
    let s = Sandbox::new();
    let out = s.run(&["--dry-run"]);
    out.ok("spicetify dry-run exit code");
    out.contains(&format!("[dry-run] download and install Spicetify extension adblock.js to {}/.config/spicetify/Extensions/adblock.js", s.home.display()));
    out.contains(&format!(
        "[dry-run] install Spicetify theme Nocturne to {}/.config/spicetify/Themes/Nocturne",
        s.home.display()
    ));
    out.contains(&format!(
        "[dry-run] compile Spotify no-titlebar shim to {}/.local/lib/nocturne/cef-noframe.so",
        s.home.display()
    ));
    out.contains(&format!("[dry-run] install Spotify launcher override at {}/.local/share/applications/spotify.desktop", s.home.display()));
    out.contains("[dry-run] spicetify -n config extensions adblock.js extensions spicy-lyrics.mjs current_theme Nocturne color_scheme Nocturne inject_css 1 inject_theme_js 0 replace_colors 1");
    out.contains(&format!(
        "[dry-run] seed Spotify prefs at {} with app.last-launched-version mode 600",
        s.path(".config/spotify/prefs").display()
    ));
    out.contains("[dry-run] spicetify -n backup apply");
    assert_absent(&s.path(".config"));
    assert_absent(&s.pacman.join("sudo.log"));
    assert_absent(&s.pacman.join("chown.log"));
    let out = s.run(&["--skip-packages"]);
    out.ok("missing spicetify should not fail skip-packages setup")
        .contains("spicetify is not installed; skipping Spicetify setup.");
    assert_absent(&s.path(".local/share/applications/spotify.desktop"));
    assert_absent(&s.path(".local/lib/nocturne/cef-noframe.so"));
}

#[test]
fn update_rejects_dirty_tree() {
    let s = Sandbox::new();
    let out = s.run_env(&[("TEST_GIT_DIRTY", "1")], &["--dry-run", "update"]);
    out.fail("update should reject a dirty worktree")
        .contains("Repository has uncommitted changes.");
    let log = s.pacman.join("git.log");
    let content = read_text(&log);
    assert!(
        !content.contains("pull --ff-only"),
        "update should not pull from a dirty worktree"
    );
}

fn validation_root(s: &Sandbox, name: &str) -> PathBuf {
    let root = s.path(name);
    s.write(&root.join("install.sh"), "#!/bin/sh\n");
    for pkg in [
        "niri",
        "noctalia",
        "kitty",
        "fish",
        "starship",
        "fastfetch",
        "btop",
        "opencode",
    ] {
        s.mkdir(&root.join("stow").join(pkg));
    }
    s.mkdir(&root.join("data/integration"));
    s.write(
        &root.join("data/packages.tsv"),
        &read_text(&repo_root().join("data/packages.tsv")),
    );
    s.write(&root.join("data/integration/wrapper.sh"), "wrapper\n");
    s.write(&root.join("data/integration/links.tsv"), "");
    root
}

#[test]
fn shell_block_state_hardening() {
    let s = Sandbox::new();
    let state = s.path(".local/state/nocturne");
    s.mkdir(&state);
    let bashrc = s.path(".bashrc");
    s.write(
        &bashrc,
        "keep\n# >>> nocturne source >>>\n. x\n# <<< nocturne source <<<\n",
    );
    s.write(
        &state.join("source-blocks.tsv"),
        ".bashrc\t0\t-\n../escape\t0\t-\n",
    );
    let out = s.run(&["--dry-run", "--skip-packages"]);
    out.fail("legacy shell block removal should reject traversal state entries")
        .contains("Invalid path in source block state: ../escape");
    assert_contains(&read_text(&bashrc), "# >>> nocturne source >>>");

    fs::remove_file(state.join("source-blocks.tsv")).unwrap();
    s.write(
        &bashrc,
        "keep\n# >>> nocturne path >>>\nexport PATH=x\n# <<< nocturne path <<<\n",
    );
    s.write(
        &state.join("path-blocks.tsv"),
        ".bashrc\t0\t-\n.local/bin/nocturne\t0\t-\n",
    );
    let out = s.run(&["--dry-run", "--skip-packages"]);
    out.fail("legacy PATH block removal should reject unexpected state targets")
        .contains("Unexpected target in PATH block state: .local/bin/nocturne");
    assert_contains(&read_text(&bashrc), "# >>> nocturne path >>>");
}

#[test]
fn integration_and_input_validation() {
    let mut s = Sandbox::new();
    let root = validation_root(&s, "integration-invalid");
    let links = root.join("data/integration/links.tsv");
    s.write(&s.path("outside-asset"), "outside\n");
    symlink(
        s.path("outside-asset"),
        root.join("data/integration/escape.conf"),
    )
    .unwrap();
    s.set_root(&root);
    let cases = [
        ("niri\t.config/systemd/user/x.conf\n", "Malformed integration map row"),
        ("niri\t../escape\tdata/integration/wrapper.sh\n", "Invalid integration path: ../escape"),
        ("niri\t.config/x\t../../outside\n", "Invalid integration asset path: ../../outside"),
        (
            "niri\t.config/x\tdata/integration/escape.conf\n",
            "Integration asset escapes repository: data/integration/escape.conf",
        ),
        (
            "niri\t.config/x\tdata/integration/wrapper.sh\nniri\t.config/x\tdata/integration/wrapper.sh\n",
            "Duplicate managed path in integration map: .config/x",
        ),
    ];
    for (content, expected) in cases {
        s.write(&links, content);
        let out = s.run(&["--dry-run", "--skip-packages"]);
        out.fail(&format!("invalid integration map should fail: {expected}"))
            .contains(expected);
    }

    let legacy_root = validation_root(&s, "legacy-root");
    let legacy_source = legacy_root.join("stow/niri/.config/niri/config.kdl");
    s.write(&legacy_source, "fixture\n");
    s.write(
        &legacy_root.join("data/integration/legacy.tsv"),
        "niri\t.config/niri/config.kdl\nbad row\n",
    );
    let legacy_link = s.path(".config/niri/config.kdl");
    s.mkdir(legacy_link.parent().unwrap());
    s.link(&legacy_source, &legacy_link);
    s.set_root(&legacy_root);
    let out = s.run(&["--dry-run", "--skip-packages"]);
    out.fail("legacy map should reject malformed rows")
        .contains("Malformed legacy map row: bad row");
    assert_symlink(&legacy_link);

    s.run_env(&[("DRY_RUN", "2")], &["--dry-run"])
        .fail("DRY_RUN should reject invalid values")
        .contains("DRY_RUN must be 0 or 1: 2");
    s.run_env(&[("SKIP_PACKAGES", "yes")], &["--dry-run"])
        .fail("SKIP_PACKAGES should reject invalid values")
        .contains("SKIP_PACKAGES must be 0 or 1: yes");
    s.run_env(&[("XDG_STATE_HOME", "relative/state")], &["doctor"])
        .fail("XDG_STATE_HOME should be absolute")
        .contains("XDG_STATE_HOME must be an absolute path: relative/state");
    s.run_env(&[("XDG_STATE_HOME", "/tmp/../state")], &["doctor"])
        .fail("XDG_STATE_HOME should reject dot segments")
        .contains("XDG_STATE_HOME must not contain dot path segments: /tmp/../state");
}

#[test]
fn profiles_and_theme_hardening() {
    let s = Sandbox::new();
    s.write_home(
        ".config/nocturne/install.conf",
        "[profile good]\nbackup_retention=5\n[profile bad name]\n",
    );
    let out = s.run(&["profile", "list"]);
    out.ok("profile list exit code")
        .contains("good")
        .not_contains("bad name");
    s.run(&["profile", "show", "../evil"])
        .fail("profile show should reject unsafe profile names")
        .contains("Invalid profile name: ../evil");

    s.mkdir(&s.path(".local"));
    s.mkdir(&s.path("theme-external"));
    s.link(&s.path("theme-external"), &s.path(".local/state"));
    let out = s.run(&["theme", "set", "nocturne-crimson", "dark"]);
    out.fail("theme set should reject a symlinked state parent")
        .contains("Theme state path contains a symlink");
    assert_absent(&s.path("theme-external/nocturne"));
    fs::remove_file(s.path(".local/state")).unwrap();

    s.mkdir(&s.path(".local/state/nocturne/theme"));
    s.write(&s.path("external-state"), "secret\n");
    s.link(
        &s.path("external-state"),
        &s.path(".local/state/nocturne/theme/state"),
    );
    let out = s.run(&["theme", "show"]);
    out.ok("theme show with symlinked state exit code")
        .contains("Theme state is invalid")
        .not_contains("secret");
    let out = s.run(&["theme", "mode", "dark"]);
    out.ok("theme mode replacing symlinked state exit code")
        .contains("Ignoring invalid theme state");
    let state = s.path(".local/state/nocturne/theme/state");
    assert_not_symlink(&state);
    assert_contains(&read_text(&state), "profile=nocturne-crimson");
    assert_eq_str(
        &read_text(&s.path("external-state")),
        "secret\n",
        "external symlink target untouched",
    );
}

#[test]
fn aur_hardening() {
    assert!(!nocturne::packages::aur_helper_supported("sh"));
    assert!(nocturne::packages::aur_helper_supported("paru"));
    assert!(nocturne::packages::aur_helper_supported("yay"));
    let s = Sandbox::new();
    let out = s.run(&["--aur-helper", "yay", "--dry-run"]);
    out.fail("CLI should reject the removed AUR helper flag")
        .contains("unknown option: --aur-helper");
}

#[test]
fn spotify_noframe_build_failure() {
    let s = preinstall_all_sb();
    fs::remove_file(s.stub("gcc")).unwrap();
    let out = s.run(&["--skip-packages"]);
    out.fail("no-titlebar build should fail without a compiler")
        .contains("C compiler (gcc or cc) is required to build the Spotify no-titlebar shim.");
    assert_absent(&s.path(".local/lib/nocturne/cef-noframe.so"));

    let s = preinstall_all_sb();
    fs::write(s.stub("gcc"), "#!/bin/sh\nexit 1\n").unwrap();
    fs::set_permissions(s.stub("gcc"), fs::Permissions::from_mode(0o755)).unwrap();
    let out = s.run(&["--skip-packages"]);
    out.fail("no-titlebar build should fail when the compiler fails")
        .contains("Could not build Spotify no-titlebar shim.");
    let libdir = s.path(".local/lib/nocturne");
    assert_absent(&libdir.join("cef-noframe.so"));
    let leftovers = fs::read_dir(&libdir)
        .map(|it| {
            it.filter_map(Result::ok)
                .filter(|e| e.file_name().to_string_lossy().starts_with(".cef-noframe."))
                .count()
        })
        .unwrap_or(0);
    assert_eq!(
        leftovers, 0,
        "failed shim build should clean its staging file"
    );
}

#[test]
fn wallpaper_focus_build_failure() {
    let s = preinstall_all_sb();
    let isolated = s.path("isolated-bin");
    s.mkdir(&isolated);
    let exe = isolated.join("nocturne");
    fs::copy(bin_path(), &exe).unwrap();
    fs::set_permissions(&exe, fs::Permissions::from_mode(0o755)).unwrap();
    fs::remove_file(s.stub("rustc")).unwrap();
    let out = s.run_program(&exe, &[], &["--skip-packages"]);
    out.fail("wallpaper focus build should fail without a compiler")
        .contains("Rust compiler (rustc) is required to build the wallpaper focus daemon.");
    assert_absent(&s.path(".local/bin/nocturne-wallpaper-focus"));

    let s = preinstall_all_sb();
    let isolated = s.path("isolated-bin");
    s.mkdir(&isolated);
    let exe = isolated.join("nocturne");
    fs::copy(bin_path(), &exe).unwrap();
    fs::set_permissions(&exe, fs::Permissions::from_mode(0o755)).unwrap();
    fs::write(
        s.stub("rustc"),
        "#!/bin/sh\nif [ \"$1\" = --version ]; then echo rustc 1.99.1; exit 0; fi\nexit 1\n",
    )
    .unwrap();
    fs::set_permissions(s.stub("rustc"), fs::Permissions::from_mode(0o755)).unwrap();
    let out = s.run_program(&exe, &[], &["--skip-packages"]);
    out.fail("wallpaper focus build should fail when the compiler fails")
        .contains("Could not build wallpaper focus daemon.");
    let dir = s.path(".local/bin");
    assert_absent(&dir.join("nocturne-wallpaper-focus"));
    let leftovers = fs::read_dir(&dir)
        .map(|it| {
            it.filter_map(Result::ok)
                .filter(|e| {
                    e.file_name()
                        .to_string_lossy()
                        .starts_with(".nocturne-wallpaper-focus.")
                })
                .count()
        })
        .unwrap_or(0);
    assert_eq!(
        leftovers, 0,
        "failed wallpaper focus build should clean its staging file"
    );
}

#[test]
fn multilib_enables_commented_block_with_backup() {
    let s = preinstall_all_sb();
    let conf = s.pacman.join("pacman.conf");
    let original = "[options]\nArchitecture = auto\n\n[core]\nInclude = /etc/pacman.d/mirrorlist\n\n#[multilib]\n#Include = /etc/pacman.d/mirrorlist\n#SigLevel = PackageRequired\n";
    fs::write(&conf, original).unwrap();
    let out = s.run(&["--skip-packages"]);
    out.ok("multilib enable exit code")
        .contains("Multilib repository enabled.");
    assert_eq_str(
        &s.read(&conf),
        "[options]\nArchitecture = auto\n\n[core]\nInclude = /etc/pacman.d/mirrorlist\n\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\nSigLevel = PackageRequired\n",
        "multilib block enabled",
    );
    let backup = s.path(".local/state/nocturne/system-backups/pacman.conf");
    assert_eq_str(&s.read(&backup), original, "pacman.conf backup");
    assert_eq!(s.mode(&backup), 0o600, "backup mode");
    let sudo = read_text(&s.pacman.join("sudo.log"));
    assert_contains(&sudo, "install -o root -g root -m 644");
    assert_contains(&sudo, "mv -f");
    assert!(
        !fs::read_dir(&s.pacman).unwrap().any(|entry| entry
            .ok()
            .map(|entry| entry
                .file_name()
                .to_string_lossy()
                .contains(".pacman.conf.nocturne."))
            .unwrap_or(false)),
        "staged pacman.conf temporary file left behind"
    );
    assert_copy_of(
        &s.path(".config/nocturne/niri/config.kdl"),
        &repo("stow/niri/.config/nocturne/niri/config.kdl"),
    );
}

#[test]
fn multilib_appends_missing_block() {
    let s = preinstall_all_sb();
    let conf = s.pacman.join("pacman.conf");
    let original = "[options]\nArchitecture = auto\n[core]\nInclude = /etc/pacman.d/mirrorlist";
    fs::write(&conf, original).unwrap();
    s.run(&["--skip-packages"])
        .ok("missing multilib exit code")
        .contains("Multilib repository enabled.");
    assert_eq_str(
        &s.read(&conf),
        "[options]\nArchitecture = auto\n[core]\nInclude = /etc/pacman.d/mirrorlist\n\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n",
        "missing multilib block appended",
    );
    assert_eq_str(
        &s.read(&s.path(".local/state/nocturne/system-backups/pacman.conf")),
        original,
        "missing block backup",
    );
}

#[test]
fn multilib_active_config_is_untouched() {
    let s = preinstall_all_sb();
    let conf = s.pacman.join("pacman.conf");
    let original = read_text(&conf);
    let out = s.run(&["--skip-packages"]);
    out.ok("active multilib exit code")
        .contains("Multilib repository is enabled.");
    assert_eq_str(&s.read(&conf), &original, "active pacman.conf unchanged");
    assert_absent(&s.path(".local/state/nocturne/system-backups/pacman.conf"));
    let sudo = read_text(&s.pacman.join("sudo.log"));
    assert!(
        !sudo.contains("pacman.conf"),
        "active multilib must not call sudo for pacman.conf:\n{sudo}"
    );
}

#[test]
fn multilib_dry_run_prints_without_writing() {
    let s = Sandbox::new();
    let conf = s.pacman.join("pacman.conf");
    let original = "[options]\nArchitecture = auto\n\n[core]\nInclude = /etc/pacman.d/mirrorlist\n\n#[multilib]\n#Include = /etc/pacman.d/mirrorlist\n";
    fs::write(&conf, original).unwrap();
    let out = s.run(&["--dry-run"]);
    out.ok("multilib dry-run exit code")
        .contains("[dry-run] back up")
        .contains("[dry-run] sudo install -o root -g root -m 644")
        .contains("[dry-run] sudo mv -f");
    assert_eq_str(
        &s.read(&conf),
        original,
        "dry-run must not rewrite pacman.conf",
    );
    assert_absent(&s.path(".local/state/nocturne/system-backups/pacman.conf"));
    assert_absent(&s.pacman.join("sudo.log"));
}

#[test]
fn multilib_write_failure_aborts_before_dotfiles() {
    let mut s = Sandbox::new();
    let conf = s.path("missing-etc/pacman.conf");
    s.set_env("NOCTURNE_PACMAN_CONF", &conf.display().to_string());
    let out = s.run(&["--skip-packages"]);
    out.fail("multilib write failure setup")
        .contains("Multilib configuration failed. No dotfiles or user configuration were changed.");
    assert_absent(&s.path(".config/nocturne"));
    assert_absent(&s.path(".local/state/nocturne/theme"));
}

#[test]
fn multilib_skipped_without_pacman() {
    let s = Sandbox::new();
    fs::remove_file(s.stub("pacman")).unwrap();
    let conf = s.pacman.join("pacman.conf");
    let commented =
        "[options]\nArchitecture = auto\n\n#[multilib]\n#Include = /etc/pacman.d/mirrorlist\n";
    fs::write(&conf, commented).unwrap();
    let out = s.run(&["--skip-packages"]);
    out.ok("non-Arch multilib skip exit code")
        .contains("pacman not found; skipping multilib configuration.");
    assert_eq_str(
        &s.read(&conf),
        commented,
        "non-Arch leaves pacman.conf untouched",
    );
    assert_absent(&s.path(".local/state/nocturne/system-backups/pacman.conf"));
    assert_absent(&s.pacman.join("sudo.log"));
}

#[test]
fn gpu_intel_packages() {
    let s = preinstall_all_sb();
    s.add_gpu("0000:00:02.0", "8086", "1234");
    let out = s.run(&[]);
    out.ok("Intel GPU setup exit code")
        .contains("GPU: Intel GPU 0000:00:02.0")
        .contains("GPU status: ready");
    let args = pacman_install_args(&s);
    for pkg in [
        "mesa",
        "vulkan-intel",
        "lib32-mesa",
        "lib32-vulkan-intel",
        "linux-firmware-intel",
    ] {
        assert_pkg_once(&args, pkg);
    }
    for pkg in [
        "vulkan-radeon",
        "linux-firmware-amdgpu",
        "linux-firmware-radeon",
        "nvidia-utils",
        "nvidia-open",
    ] {
        assert_no_pkg(&args, pkg);
    }
}

#[test]
fn gpu_amd_packages() {
    let s = preinstall_all_sb();
    s.add_gpu("0000:00:02.0", "1002", "744c");
    let out = s.run(&[]);
    out.ok("AMD GPU setup exit code")
        .contains("GPU: AMD GPU 0000:00:02.0")
        .contains("GPU status: ready");
    let args = pacman_install_args(&s);
    for pkg in [
        "mesa",
        "vulkan-radeon",
        "lib32-mesa",
        "lib32-vulkan-radeon",
        "linux-firmware-amdgpu",
        "linux-firmware-radeon",
    ] {
        assert_pkg_once(&args, pkg);
    }
    for pkg in [
        "vulkan-intel",
        "linux-firmware-intel",
        "nvidia-utils",
        "nvidia-open",
    ] {
        assert_no_pkg(&args, pkg);
    }
}

#[test]
fn gpu_hybrid_deduplicates_packages() {
    let s = preinstall_all_sb();
    s.add_gpu("0000:00:02.0", "8086", "1234");
    s.add_gpu("0000:01:00.0", "10de", "1e02");
    let out = s.run(&[]);
    out.ok("hybrid GPU setup exit code").contains(
        "GPU: Intel GPU 0000:00:02.0, NVIDIA 10de:1e02 0000:01:00.0 [modern (nvidia-open)]",
    );
    let args = pacman_install_args(&s);
    for pkg in [
        "mesa",
        "vulkan-intel",
        "lib32-mesa",
        "lib32-vulkan-intel",
        "linux-firmware-intel",
        "nvidia-utils",
        "lib32-nvidia-utils",
        "linux-firmware-nvidia",
        "nvidia-open",
    ] {
        assert_pkg_once(&args, pkg);
    }
    for pkg in ["nvidia-open-lts", "nvidia-open-dkms"] {
        assert_no_pkg(&args, pkg);
    }
}

#[test]
fn nvidia_modern_kernel_packages() {
    type Case = (
        &'static str,
        Option<&'static str>,
        &'static str,
        &'static [&'static str],
        &'static [&'static str],
    );
    let cases: [Case; 3] = [
        (
            "6.12.1-arch1-1",
            Some("linux"),
            "linux",
            &["nvidia-open"],
            &[
                "nvidia-open-lts",
                "nvidia-open-dkms",
                "dkms",
                "linux-headers",
            ],
        ),
        (
            "6.12.1-1-lts",
            Some("linux-lts"),
            "linux-lts",
            &["nvidia-open-lts"],
            &[
                "nvidia-open",
                "nvidia-open-dkms",
                "dkms",
                "linux-lts-headers",
            ],
        ),
        (
            "6.12.1-zen1-1-zen",
            Some("linux-zen"),
            "linux-zen",
            &["nvidia-open-dkms", "dkms", "linux-zen-headers"],
            &["nvidia-open", "nvidia-open-lts", "linux-headers"],
        ),
    ];
    for (release, pkgbase, label, expected, absent) in cases {
        let mut s = preinstall_all_sb();
        s.set_kernel(release, pkgbase);
        s.add_gpu("0000:01:00.0", "10de", "1e02");
        let out = s.run(&[]);
        out.ok(&format!("NVIDIA {label} setup exit code"))
            .contains("GPU status: ready");
        let args = pacman_install_args(&s);
        for pkg in [
            "nvidia-utils",
            "lib32-nvidia-utils",
            "linux-firmware-nvidia",
        ] {
            assert_pkg_once(&args, pkg);
        }
        for pkg in expected {
            assert_pkg_once(&args, pkg);
        }
        for pkg in absent {
            assert_no_pkg(&args, pkg);
        }
    }
}

#[test]
fn nvidia_custom_kernel_without_headers_skips_driver() {
    let mut s = preinstall_all_sb();
    s.set_kernel("6.12.1-custom", Some("linux-custom"));
    s.add_gpu("0000:01:00.0", "10de", "1e02");
    let out = s.run(&[]);
    out.ok("custom kernel setup exit code")
        .contains("Cannot determine kernel headers for kernel 6.12.1-custom; NVIDIA driver skipped.")
        .contains("GPU status: pending (Cannot determine kernel headers for kernel 6.12.1-custom; NVIDIA driver skipped.)")
        .not_contains("GPU packages:");
    assert_no_pacman_install(&s);
    assert_copy_of(
        &s.path(".config/nocturne/niri/config.kdl"),
        &repo("stow/niri/.config/nocturne/niri/config.kdl"),
    );
}

#[test]
fn nvidia_preserves_existing_module() {
    let s = preinstall_all_sb();
    s.preinstall("nvidia-open");
    s.add_gpu("0000:01:00.0", "10de", "1e02");
    let out = s.run(&[]);
    out.ok("existing NVIDIA module setup exit code")
        .contains("Keeping installed NVIDIA kernel module package: nvidia-open")
        .contains("GPU status: ready");
    let args = pacman_install_args(&s);
    for pkg in [
        "nvidia-utils",
        "lib32-nvidia-utils",
        "linux-firmware-nvidia",
    ] {
        assert_pkg_once(&args, pkg);
    }
    for pkg in [
        "nvidia-open",
        "nvidia-open-lts",
        "nvidia-open-dkms",
        "dkms",
        "linux-headers",
    ] {
        assert_no_pkg(&args, pkg);
    }
}

#[test]
fn nvidia_legacy_generations_select_aur_stack() {
    for (device, branch) in [
        ("1b80", "580xx"),
        ("0fc6", "470xx"),
        ("0dc4", "390xx"),
        ("0191", "340xx"),
    ] {
        let s = preinstall_all_sb();
        s.install_fixture_stub("paru");
        s.add_gpu("0000:01:00.0", "10de", device);
        let expected =
            format!("nvidia-{branch}-dkms nvidia-{branch}-utils lib32-nvidia-{branch}-utils");
        let out = s.run(&[]);
        out.ok(&format!("legacy NVIDIA {branch} setup exit code"))
            .contains(&format!(
                "Legacy NVIDIA {branch} packages ready: {expected}"
            ))
            .contains(&format!("Legacy NVIDIA AUR: {expected}"))
            .contains("GPU status: ready");
        let args = pacman_install_args(&s);
        for pkg in ["dkms", "linux-headers"] {
            assert_pkg_once(&args, pkg);
        }
        let paru = read_text(&s.pacman.join("paru.log"));
        assert_contains(&paru, &format!("-S --needed --noconfirm {expected}"));
        assert_not_contains(&paru, "spicetify-cli");
    }
}

#[test]
fn nvidia_legacy_preserves_existing_module() {
    let s = preinstall_all_sb();
    s.install_fixture_stub("paru");
    s.preinstall("nvidia-470xx-dkms");
    s.add_gpu("0000:01:00.0", "10de", "0fc6");
    let out = s.run(&[]);
    out.ok("legacy existing module setup exit code")
        .contains("Keeping installed NVIDIA kernel module package: nvidia-470xx-dkms")
        .contains("Legacy NVIDIA 470xx packages ready: nvidia-470xx-utils lib32-nvidia-470xx-utils")
        .contains("GPU status: ready");
    assert_no_pacman_install(&s);
    let paru = read_text(&s.pacman.join("paru.log"));
    assert_contains(
        &paru,
        "-S --needed --noconfirm nvidia-470xx-utils lib32-nvidia-470xx-utils",
    );
    assert_not_contains(&paru, "nvidia-470xx-dkms");
}

#[test]
fn nvidia_legacy_aur_failure_is_pending_not_fatal() {
    let s = preinstall_all_sb();
    s.install_fixture_stub("paru");
    s.add_gpu("0000:01:00.0", "10de", "1b80");
    let out = s.run_env(&[("TEST_LEGACY_AUR_FAIL", "1")], &[]);
    out.ok("legacy AUR failure setup exit code")
        .contains("Legacy NVIDIA 580xx AUR packages failed to install")
        .contains("GPU status: pending (Legacy NVIDIA 580xx AUR packages failed to install");
    assert_copy_of(
        &s.path(".config/nocturne/niri/config.kdl"),
        &repo("stow/niri/.config/nocturne/niri/config.kdl"),
    );
    let doctor = s.run(&["doctor"]);
    doctor
        .ok("doctor after legacy AUR failure exit code")
        .contains("Legacy NVIDIA 580xx packages missing:");
}

#[test]
fn gpu_unknown_and_virtual_devices_warn_only() {
    let s = preinstall_all_sb();
    s.add_gpu("0000:00:02.0", "1af4", "1050");
    s.add_gpu("0000:01:00.0", "10de", "dead");
    s.add_gpu("0000:02:00.0", "9999", "beef");
    let out = s.run(&[]);
    out.ok("unknown GPU setup exit code")
        .contains("Virtual GPU detected (virtio)")
        .contains("Unknown NVIDIA GPU PCI ID 10de:dead")
        .contains("Unknown GPU vendor 9999:beef")
        .contains("GPU: virtio virtual GPU 0000:00:02.0, NVIDIA unknown device 10de:dead 0000:01:00.0, unknown GPU vendor 9999:beef 0000:02:00.0");
    assert_no_pacman_install(&s);
}

#[test]
fn gpu_installed_packages_skip_pacman() {
    let s = preinstall_all_sb();
    for pkg in [
        "mesa",
        "vulkan-intel",
        "lib32-mesa",
        "lib32-vulkan-intel",
        "linux-firmware-intel",
    ] {
        s.preinstall(pkg);
    }
    s.add_gpu("0000:00:02.0", "8086", "1234");
    let out = s.run(&[]);
    out.ok("preinstalled GPU setup exit code")
        .contains("All required packages are installed.")
        .contains("GPU: Intel GPU 0000:00:02.0");
    assert_no_pacman_install(&s);
}

#[test]
fn networkmanager_enabled_at_end_without_now() {
    let s = preinstall_all_sb();
    let out = s.run(&["--skip-packages"]);
    out.ok("NetworkManager setup exit code")
        .contains("NetworkManager service enabled.")
        .contains("NetworkManager: enabled (NetworkManager.service)");
    let systemctl = read_text(&s.pacman.join("systemctl.log"));
    assert_contains(&systemctl, "enable NetworkManager.service");
    assert_not_contains(&systemctl, "--now");
    assert!(
        read_text(&s.pacman.join("systemctl-enabled"))
            .lines()
            .any(|line| line == "NetworkManager.service"),
        "NetworkManager should be enabled"
    );
    let doctor = s.run(&["doctor"]);
    doctor
        .ok("doctor NetworkManager exit code")
        .contains("NetworkManager: enabled (NetworkManager.service)");
}

#[test]
fn networkmanager_already_enabled_is_idempotent() {
    let s = preinstall_all_sb();
    s.set_systemctl_enabled(&["NetworkManager.service"]);
    let out = s.run(&["--skip-packages"]);
    out.ok("already enabled NetworkManager exit code")
        .contains("NetworkManager service is already enabled.")
        .contains("NetworkManager: enabled (NetworkManager.service)");
    let systemctl = read_text(&s.pacman.join("systemctl.log"));
    assert_not_contains(&systemctl, "enable NetworkManager.service");
    assert_eq!(
        read_text(&s.pacman.join("systemctl-enabled"))
            .lines()
            .filter(|line| *line == "NetworkManager.service")
            .count(),
        1,
        "already enabled unit unchanged"
    );
}

#[test]
fn networkmanager_dry_run_prints_without_enabling() {
    let s = preinstall_all_sb();
    let out = s.run(&["--dry-run"]);
    out.ok("NetworkManager dry-run exit code")
        .contains("[dry-run] sudo systemctl enable NetworkManager.service");
    let systemctl = read_text(&s.pacman.join("systemctl.log"));
    assert_not_contains(&systemctl, "enable NetworkManager.service");
    assert!(
        !read_text(&s.pacman.join("systemctl-enabled"))
            .lines()
            .any(|line| line == "NetworkManager.service"),
        "dry-run leaves NetworkManager disabled"
    );
}

#[test]
fn networkmanager_skip_packages_requires_installed_package() {
    let s = Sandbox::new();
    let out = s.run(&["--skip-packages"]);
    out.ok("skip-packages without NetworkManager exit code")
        .contains("NetworkManager is not installed; skipping service enable.");
    assert!(
        !read_text(&s.pacman.join("systemctl-enabled"))
            .lines()
            .any(|line| line == "NetworkManager.service"),
        "missing package does not enable NetworkManager"
    );

    let s = Sandbox::new();
    s.preinstall("networkmanager");
    let out = s.run(&["--skip-packages"]);
    out.ok("skip-packages with NetworkManager exit code")
        .contains("NetworkManager service enabled.");
    assert!(
        read_text(&s.pacman.join("systemctl-enabled"))
            .lines()
            .any(|line| line == "NetworkManager.service"),
        "installed package enables NetworkManager"
    );
}

#[test]
fn networkmanager_systemctl_failure_warns_and_continues() {
    let s = preinstall_all_sb();
    let out = s.run_env(
        &[("TEST_SYSTEMCTL_NETWORK_FAIL", "1")],
        &["--skip-packages"],
    );
    out.ok("NetworkManager failure exit code")
        .contains("Could not enable NetworkManager service.")
        .contains("NetworkManager: not enabled (NetworkManager.service)");
    assert!(
        !read_text(&s.pacman.join("systemctl-enabled"))
            .lines()
            .any(|line| line == "NetworkManager.service"),
        "failed enable leaves unit disabled"
    );
    assert_copy_of(
        &s.path(".config/nocturne/niri/config.kdl"),
        &repo("stow/niri/.config/nocturne/niri/config.kdl"),
    );
}

#[test]
fn networkmanager_conflicting_services_block_enable() {
    for unit in nocturne::network::CONFLICTS {
        let s = preinstall_all_sb();
        s.set_systemctl_enabled(&[unit]);
        let out = s.run(&["--skip-packages"]);
        out.ok(&format!("conflict {unit} setup exit code"))
            .contains(&format!(
                "NetworkManager was not enabled because another network manager is enabled: {unit}."
            ))
            .contains(&format!("  sudo systemctl disable --now {unit}"))
            .contains("  sudo systemctl enable --now NetworkManager.service")
            .contains(&format!(
                "NetworkManager: not enabled (NetworkManager.service); conflicting enabled units: {unit}"
            ));
        let systemctl = read_text(&s.pacman.join("systemctl.log"));
        assert_not_contains(&systemctl, "enable NetworkManager.service");
        assert!(
            !read_text(&s.pacman.join("systemctl-enabled"))
                .lines()
                .any(|line| line == "NetworkManager.service"),
            "conflicting unit blocks NetworkManager enable"
        );
        let doctor = s.run(&["doctor"]);
        doctor
            .ok(&format!("conflict {unit} doctor exit code"))
            .contains("NetworkManager conflicts with enabled network services.")
            .contains(&format!("  sudo systemctl disable --now {unit}"));
    }
}
