mod common;

use common::*;
use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::Path;
use std::process::Command;

fn repo(rel: &str) -> std::path::PathBuf {
    repo_root().join(rel)
}

fn user_name() -> String {
    let out = Command::new("id").arg("-un").output().unwrap();
    String::from_utf8_lossy(&out.stdout).trim().to_string()
}

#[test]
fn fresh_minimal_arch() {
    let mut s = Sandbox::new();
    s.set_env("TEST_FONTS", "0");
    s.preinstall_aur();
    let out = s.run(&[]);
    out.ok("setup exit code").contains("Packages ready.");
    assert_file(&s.pacman.join("sudo.log"));
    assert_file(&s.pacman.join("pacman_calls.log"));
    let calls = read_text(&s.pacman.join("pacman_calls.log"));
    let install_line = calls.lines().find(|l| l.contains("-Syu")).unwrap();
    assert_contains(install_line, "-Syu --needed --noconfirm");
    for pkg in [
        "niri",
        "noctalia",
        "kitty",
        "fish",
        "fastfetch",
        "nano",
        "opencode",
        "vkd3d",
        "noto-fonts",
        "rustup",
    ] {
        assert_contains(install_line, pkg);
    }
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
            ".config/nocturne/noctalia/assets/shark.svg",
            "stow/noctalia/.config/nocturne/noctalia/assets/shark.svg",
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
            ".config/nocturne/fastfetch/config.jsonc",
            "stow/fastfetch/.config/nocturne/fastfetch/config.jsonc",
        ),
        (
            ".config/nocturne/fastfetch/ellen-joe.ans",
            "stow/fastfetch/.config/nocturne/fastfetch/ellen-joe.ans",
        ),
        (
            ".config/nocturne/btop/btop.conf",
            "stow/btop/.config/nocturne/btop/btop.conf",
        ),
        (
            ".config/fish/conf.d/nocturne.fish",
            "data/integration/fish-nocturne.fish",
        ),
        (
            ".config/systemd/user/niri.service.d/nocturne.conf",
            "data/integration/niri.service.conf",
        ),
        (
            ".config/uwsm/env-niri.d/nocturne",
            "data/integration/uwsm-niri-env.sh",
        ),
        (".local/bin/noctalia", "data/integration/wrapper.sh"),
        (".local/bin/kitty", "data/integration/wrapper.sh"),
        (".local/bin/starship", "data/integration/wrapper.sh"),
        (".local/bin/fastfetch", "data/integration/wrapper.sh"),
        (".local/bin/btop", "data/integration/wrapper.sh"),
        (".local/bin/htop", "data/integration/wrapper.sh"),
        (
            ".local/share/fish/completions/nocturne.fish",
            "cli/completions/nocturne.fish",
        ),
        (
            ".config/nocturne/noctalia/palettes/NocturneCrimson.json",
            "stow/noctalia/.config/nocturne/noctalia/palettes/NocturneCrimson.json",
        ),
    ] {
        assert_copy_of(&s.path(target), &repo(source));
    }
    let uwsm = s.read_home(".config/uwsm/env-niri.d/nocturne");
    assert_contains(
        &uwsm,
        r#"export NIRI_CONFIG="${HOME}/.config/nocturne/niri/config.kdl""#,
    );
    assert_contains(
        &uwsm,
        r#"export NOCTALIA_CONFIG_HOME="${HOME}/.config/nocturne""#,
    );
    assert_contains(
        &uwsm,
        r#"export KITTY_CONFIG_DIRECTORY="${HOME}/.config/nocturne/kitty""#,
    );
    assert_contains(&uwsm, r#"export TERMINAL="kitty""#);
    assert_contains(
        &s.read_home(".config/gtk-3.0/gtk.css"),
        r#"@import "thunar.css";"#,
    );
    assert_contains(
        &s.read_home(".config/gtk-4.0/gtk.css"),
        "@define-color accent_color #EA5367;",
    );
    let focus = s.path(".local/bin/nocturne-wallpaper-focus");
    assert_file(&focus);
    assert_executable(&focus);
    assert!(elf_magic(&focus), "wallpaper focus ELF magic");
    assert!(
        !fs::read_dir(s.path(".local/bin")).unwrap().any(|e| {
            e.ok()
                .map(|e| {
                    e.file_name()
                        .to_string_lossy()
                        .starts_with(".nocturne-wallpaper-focus.")
                })
                .unwrap_or(false)
        }),
        "wallpaper focus staging file left behind"
    );
    assert_contains(
        &s.read_home(".config/nocturne/niri/config.kdl"),
        "nocturne-wallpaper-focus",
    );
    assert_file(&s.path(".local/bin/nocturne"));
    assert_not_symlink(&s.path(".local/bin/nocturne"));
    assert_contains(
        &s.read_home(".config/systemd/user/niri.service.d/nocturne.conf"),
        "NIRI_CONFIG=%h/.config/nocturne/niri/config.kdl",
    );
    assert_contains(
        &s.read_home(".config/systemd/user/niri.service.d/nocturne.conf"),
        "NOCTALIA_CONFIG_HOME=%h/.config/nocturne",
    );
    assert_contains(
        &s.read_home(".config/systemd/user/niri.service.d/nocturne.conf"),
        "KITTY_CONFIG_DIRECTORY=%h/.config/nocturne/kitty",
    );
    assert_contains(
        &s.read_home(".config/systemd/user/niri.service.d/nocturne.conf"),
        "TERMINAL=kitty",
    );
    for absent in [
        ".local/bin/alacritty",
        ".local/bin/ghostty",
        ".local/bin/foot",
        ".local/bin/wezterm",
        ".config/niri",
        ".config/noctalia",
        ".config/alacritty",
        ".config/kitty",
        ".config/fish/config.fish",
        ".local/state/nocturne/backups",
        ".local/state/nocturne/theme/nvim.lua",
        ".local/state/nocturne/theme/vim.vim",
        ".local/state/nocturne/theme/alacritty.toml",
        ".local/state/nocturne/theme/ghostty-colors",
        ".local/state/nocturne/theme/foot-colors.ini",
        ".local/state/nocturne/theme/wezterm-colors.lua",
    ] {
        assert_absent(&s.path(absent));
    }
    assert_file(&s.pacman.join("systemctl.log"));
    assert_file(&s.path(".local/state/nocturne/theme/state"));
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/state"),
        "profile=nocturne-crimson",
    );
    for file in [
        "niri-colors.kdl",
        "kitty-colors.conf",
        "gtk.css",
        "thunar.css",
        "nocturne.theme",
        "htoprc",
    ] {
        assert_file(&s.path(&format!(".local/state/nocturne/theme/{file}")));
    }
    let fish = s.stub("fish");
    assert_eq_str(
        s.read_home(".local/state/nocturne/default-shell.tsv")
            .trim_end(),
        &format!("/usr/bin/bash\t{}", fish.display()),
        "saved login shell state",
    );
    let login_shell = read_text(&s.pacman.join("login-shell"));
    assert_eq_str(
        login_shell.trim_end(),
        fish.to_string_lossy().as_ref(),
        "applied login shell",
    );
    assert_contains(
        &read_text(&s.pacman.join("chsh.log")),
        &format!("-s {} {}", fish.display(), user_name()),
    );
    out.contains(&format!(
        "Login shell: {} (fish: {})",
        fish.display(),
        fish.display()
    ));
    assert_file(&s.path(".local/state/nocturne/managed-files.tsv"));
    assert_eq_str(
        s.read_home(".local/state/nocturne/root").trim_end(),
        repo_root().to_string_lossy().as_ref(),
        "install root state",
    );
    let cli_out = Command::new(s.path(".local/bin/nocturne"))
        .arg("help")
        .env_clear()
        .env("HOME", &s.home)
        .env("XDG_STATE_HOME", s.path(".local/state"))
        .env("PATH", &s.sandbox_bin)
        .output()
        .unwrap();
    let cli_text = format!(
        "{}{}",
        String::from_utf8_lossy(&cli_out.stdout),
        String::from_utf8_lossy(&cli_out.stderr)
    );
    assert_contains(&cli_text, "Usage: ./install.sh");
}

#[test]
fn default_wallpaper_install_and_sync() {
    let s = Sandbox::new();
    s.preinstall_all();
    let wallpapers = s.path("Pictures/Wallpapers");
    s.mkdir(&wallpapers);
    s.mkdir(&s.path(".local/state/noctalia"));
    s.write(&wallpapers.join("Ellen.png"), "old wallpaper\n");
    s.write_home(
        ".local/state/noctalia/settings.toml",
        r#"config_version = 20

[theme]
mode = "dark"

[wallpaper.default]
path = "/tmp/old.png"

[wallpaper.last]
path = "/tmp/old.png"

[wallpaper.monitors.eDP-1]
path = "/tmp/old.png"
enabled = true

[[wallpaper.favorite]]
path = "/tmp/old.png"

[other]
path = "/tmp/keep.png"
"#,
    );
    let out = s.run_env(&[("TEST_NOCTALIA_RUNNING", "1")], &["--skip-packages"]);
    out.ok("setup exit code");
    assert_file(&wallpapers.join("Ellen.png"));
    assert_copy_of(
        &wallpapers.join("Ellen.png"),
        &repo("data/wallpapers/Ellen.png"),
    );
    assert_eq!(
        s.mode(&wallpapers.join("Ellen.png")),
        0o644,
        "wallpaper mode"
    );
    out.contains(&format!(
        "Default wallpaper installed: {}",
        wallpapers.join("Ellen.png").display()
    ));
    assert_contains(
        &s.read_home(".config/nocturne/noctalia/config.toml"),
        r#"path = "~/Pictures/Wallpapers/Ellen.png""#,
    );
    assert_contains(
        &read_text(&s.pacman.join("noctalia.log")),
        &format!("wallpaper-set {}", wallpapers.join("Ellen.png").display()),
    );
    assert_file(&wallpapers.join("Ellen.mp4"));
    assert_copy_of(
        &wallpapers.join("Ellen.mp4"),
        &repo("data/wallpapers/Ellen.mp4"),
    );
    assert_eq!(
        s.mode(&wallpapers.join("Ellen.mp4")),
        0o644,
        "animated wallpaper mode"
    );
    out.contains(&format!(
        "Animated wallpaper installed: {}",
        wallpapers.join("Ellen.mp4").display()
    ));
    let assignments = s.path(".local/state/noctalia/mpvpaper/assignments.json");
    assert_file(&assignments);
    assert_eq!(s.mode(&assignments), 0o644, "mpvpaper assignment mode");
    let assignments_text = read_text(&assignments);
    assert_contains(
        &assignments_text,
        &format!(
            "\"*\": \"{}/Pictures/Wallpapers/Ellen.mp4\"",
            s.home.display()
        ),
    );
    assert_contains(&assignments_text, "\"lastAssignments\": {");
    assert_contains(&assignments_text, "\"launchedAsSystemd\": {}");
    out.contains(&format!(
        "mpvpaper animated wallpaper assigned: {}",
        wallpapers.join("Ellen.mp4").display()
    ));
    let settings = s.read_home(".local/state/noctalia/settings.toml");
    assert!(
        !settings.contains("/tmp/old.png"),
        "saved wallpaper overrides should be cleared"
    );
    assert!(
        !settings.contains("mode = \"dark\""),
        "shipped theme overrides should be cleared"
    );
    assert_contains(&settings, "config_version = 20");
    assert_contains(&settings, "enabled = true");
    assert_contains(&settings, "path = \"/tmp/keep.png\"");
    s.write_home(
        ".local/state/noctalia/settings.toml",
        r#"[wallpaper.default]
path = "/tmp/offline.png"

[shell]
show_on_start = true
"#,
    );
    let out = s.run(&["--skip-packages"]);
    out.ok("offline setup exit code")
        .contains("default wallpaper applies on the next start");
    let settings = s.read_home(".local/state/noctalia/settings.toml");
    assert!(
        !settings.contains("/tmp/offline.png"),
        "offline setup should clear saved wallpaper overrides"
    );
    assert_contains(&settings, "show_on_start = true");
}

#[test]
fn noctalia_state_overrides_cleared_on_setup() {
    let s = Sandbox::new();
    s.preinstall_all();
    s.mkdir(&s.path(".local/state/noctalia"));
    s.write_home(
        ".local/state/noctalia/settings.toml",
        r#"config_version = 20

[bar.default]
background_opacity = 0.5
thickness = 40

[widget.clock]
format = "{:%H:%M}"
tooltip_format = "old"

[widget.workspaces]
style = "regular"

[dock]
background_opacity = 0.5
active_monitor_only = true

[plugin_settings."noctalia/mpvpaper"]
auto_pause = "always"
unrelated = true

[lockscreen]
transition = ["fade"]
blurred_desktop = false
fingerprint = false

[lockscreen_widgets]
enabled = false
schema_version = 2
widget_order = [ "lockscreen-login-box@eDP-1" ]

[lockscreen_widgets.widget."lockscreen-login-box@eDP-1".settings]
background_opacity = 0.88
background_radius = 12.0
layout = "compact"

[theme]
mode = "light"
community_palette = "Oxocarbon"

[shell]
show_on_start = true
"#,
    );
    let file = s.path(".local/state/noctalia/settings.toml");
    fs::set_permissions(&file, fs::Permissions::from_mode(0o600)).unwrap();
    let out = s.run_env(&[("TEST_NOCTALIA_RUNNING", "1")], &["--skip-packages"]);
    out.ok("setup exit code");
    let settings = s.read_home(".local/state/noctalia/settings.toml");
    for absent in [
        "background_opacity = 0.5",
        "thickness = 40",
        "format = \"{:%H:%M}\"",
        "tooltip_format = \"old\"",
        "style = \"regular\"",
        "mode = \"light\"",
        "auto_pause = \"always\"",
        "transition = [\"fade\"]",
        "blurred_desktop = false",
        "fingerprint = false",
        "enabled = false",
        "widget_order = [ \"lockscreen-login-box@eDP-1\" ]",
        "background_opacity = 0.88",
        "background_radius = 12.0",
        "layout = \"compact\"",
    ] {
        assert!(
            !settings.contains(absent),
            "shipped override should be cleared: {absent}"
        );
    }
    assert_contains(&settings, "config_version = 20");
    assert_contains(&settings, "active_monitor_only = true");
    assert_contains(&settings, "unrelated = true");
    assert_contains(&settings, "community_palette = \"Oxocarbon\"");
    assert_contains(&settings, "show_on_start = true");
    assert_eq!(s.mode(&file), 0o600, "settings mode preserved");
    assert_contains(&read_text(&s.pacman.join("noctalia.log")), "config-reload");
}

#[test]
fn all_installed_skips_pacman() {
    let s = Sandbox::new();
    s.preinstall_all();
    let out = s.run(&[]);
    out.ok("setup exit code");
    assert_no_install_call(&s);
    assert_contains(
        &read_text(&s.pacman.join("sudo.log")),
        "systemctl enable sddm.service",
    );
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
    ] {
        assert_copy_of(&s.path(target), &repo(source));
    }
}

#[test]
fn backup_idempotent_uninstall_restore() {
    let s = Sandbox::new();
    s.preinstall_all();
    for rel in [
        ".config/nocturne/niri",
        ".config/nocturne/noctalia",
        ".config/nocturne/kitty",
        ".config/niri",
    ] {
        s.mkdir(&s.path(rel));
    }
    s.write_home(".config/nocturne/niri/config.kdl", "old niri\n");
    s.write_home(".config/nocturne/noctalia/config.toml", "old noctalia\n");
    s.write_home(".config/nocturne/kitty/kitty.conf", "old kitty\n");
    s.write_home(".config/nocturne/niri/extra.conf", "keep\n");
    s.write_home(".config/niri/config.kdl", "native niri\n");
    s.run(&[]).ok("setup exit code");
    let backup_root = s.path(".local/state/nocturne/backups");
    let snap = single_snapshot(&s);
    assert_file(&snap.join("manifest.tsv"));
    assert_file(&snap.join(".config/nocturne/niri/config.kdl"));
    assert_file(&snap.join(".config/nocturne/noctalia/config.toml"));
    assert_file(&snap.join(".config/nocturne/kitty/kitty.conf"));
    assert_contains(
        &read_text(&snap.join(".config/nocturne/niri/config.kdl")),
        "old niri",
    );
    assert_contains(
        &read_text(&snap.join(".config/nocturne/kitty/kitty.conf")),
        "old kitty",
    );
    assert_copy_of(
        &s.path(".config/nocturne/niri/config.kdl"),
        &repo("stow/niri/.config/nocturne/niri/config.kdl"),
    );
    assert_copy_of(
        &s.path(".config/nocturne/kitty/kitty.conf"),
        &repo("stow/kitty/.config/nocturne/kitty/kitty.conf"),
    );
    assert_file(&s.path(".config/nocturne/niri/extra.conf"));
    assert_contains(&s.read_home(".config/niri/config.kdl"), "native niri");
    s.run(&[]).ok("second setup exit code");
    assert_eq!(
        count_dirs(&backup_root),
        1,
        "backup snapshot count after rerun"
    );
    s.run(&["uninstall"]).ok("uninstall exit code");
    for absent in [
        ".config/nocturne/niri/config.kdl",
        ".config/nocturne/noctalia",
        ".config/nocturne/kitty/kitty.conf",
        ".local/bin/noctalia",
        ".local/bin/kitty",
        ".local/bin/starship",
        ".local/bin/btop",
        ".local/bin/htop",
        ".local/bin/nocturne-wallpaper-focus",
        ".config/systemd/user/niri.service.d/nocturne.conf",
    ] {
        assert_absent(&s.path(absent));
    }
    assert_file(&s.path(".config/nocturne/niri/extra.conf"));
    assert_contains(&s.read_home(".config/niri/config.kdl"), "native niri");
    s.run(&["restore"]).ok("restore exit code");
    assert_file(&s.path(".config/nocturne/niri/config.kdl"));
    assert_not_symlink(&s.path(".config/nocturne/niri/config.kdl"));
    assert_contains(&s.read_home(".config/nocturne/niri/config.kdl"), "old niri");
    assert_contains(
        &s.read_home(".config/nocturne/noctalia/config.toml"),
        "old noctalia",
    );
    assert_contains(
        &s.read_home(".config/nocturne/kitty/kitty.conf"),
        "old kitty",
    );
    assert_file(&s.path(".config/nocturne/niri/extra.conf"));
    assert_contains(&s.read_home(".config/niri/config.kdl"), "native niri");
}

#[test]
fn stale_and_folded_symlinks() {
    let s = Sandbox::new();
    s.preinstall_all();
    s.mkdir(&s.path(".config/nocturne/niri"));
    s.mkdir(&s.path(".config/noctalia"));
    s.link(
        Path::new("/tmp/foreign-nocturne-niri"),
        &s.path(".config/nocturne/niri/config.kdl"),
    );
    s.link(
        &repo("stow/noctalia/.config/nocturne/noctalia"),
        &s.path(".config/nocturne/noctalia"),
    );
    s.write_home(".config/noctalia/config.toml", "native noctalia\n");
    s.run(&[]).ok("setup exit code");
    assert_dir(&s.path(".config/nocturne/noctalia"));
    assert_not_symlink(&s.path(".config/nocturne/noctalia"));
    assert_copy_of(
        &s.path(".config/nocturne/niri/config.kdl"),
        &repo("stow/niri/.config/nocturne/niri/config.kdl"),
    );
    assert_copy_of(
        &s.path(".config/nocturne/noctalia/config.toml"),
        &repo("stow/noctalia/.config/nocturne/noctalia/config.toml"),
    );
    assert_contains(
        &s.read_home(".config/noctalia/config.toml"),
        "native noctalia",
    );
    let snap = single_snapshot(&s);
    assert_contains(
        &read_text(&snap.join("manifest.tsv")),
        "/tmp/foreign-nocturne-niri",
    );
    assert_symlink(&snap.join(".config/nocturne/noctalia"));
}

#[test]
fn current_repo_symlinks_migrate_to_copies() {
    let s = Sandbox::new();
    s.preinstall_all();
    for rel in [
        ".config/nocturne/niri",
        ".config/nocturne/fastfetch",
        ".local/bin",
    ] {
        s.mkdir(&s.path(rel));
    }
    s.link(
        &repo("stow/niri/.config/nocturne/niri/config.kdl"),
        &s.path(".config/nocturne/niri/config.kdl"),
    );
    s.link(
        &repo("stow/fastfetch/.config/nocturne/fastfetch/config.jsonc"),
        &s.path(".config/nocturne/fastfetch/config.jsonc"),
    );
    s.link(
        &repo("stow/fastfetch/.config/nocturne/fastfetch/ellen-joe.ans"),
        &s.path(".config/nocturne/fastfetch/ellen-joe.ans"),
    );
    s.link(
        &repo("data/integration/wrapper.sh"),
        &s.path(".local/bin/kitty"),
    );
    s.run(&["--skip-packages"]).ok("migration exit code");
    for (target, source) in [
        (
            ".config/nocturne/niri/config.kdl",
            "stow/niri/.config/nocturne/niri/config.kdl",
        ),
        (
            ".config/nocturne/fastfetch/config.jsonc",
            "stow/fastfetch/.config/nocturne/fastfetch/config.jsonc",
        ),
        (
            ".config/nocturne/fastfetch/ellen-joe.ans",
            "stow/fastfetch/.config/nocturne/fastfetch/ellen-joe.ans",
        ),
        (".local/bin/kitty", "data/integration/wrapper.sh"),
    ] {
        assert_copy_of(&s.path(target), &repo(source));
    }
    let snap = single_snapshot(&s);
    assert_symlink(&snap.join(".config/nocturne/niri/config.kdl"));
    assert_symlink(&snap.join(".local/bin/kitty"));
    s.run(&["--skip-packages"]).ok("idempotent rerun exit code");
    assert_eq!(
        count_dirs(&s.path(".local/state/nocturne/backups")),
        1,
        "idempotent rerun creates no new backups"
    );
}

#[test]
fn uninstall_preserves_modified_files() {
    let s = Sandbox::new();
    s.preinstall_all();
    s.run(&["--skip-packages"]).ok("setup exit code");
    let kitty = s.path(".config/nocturne/kitty/kitty.conf");
    let mut content = fs::read_to_string(&kitty).unwrap();
    content.push_str("\n# user edit\n");
    fs::write(&kitty, content).unwrap();
    s.run(&["uninstall"]).ok("uninstall exit code");
    assert_contains(
        &s.read_home(".config/nocturne/kitty/kitty.conf"),
        "# user edit",
    );
    for absent in [
        ".config/nocturne/niri/config.kdl",
        ".local/bin/fastfetch",
        ".local/state/nocturne/managed-files.tsv",
        ".local/state/nocturne/root",
    ] {
        assert_absent(&s.path(absent));
    }
}

#[test]
fn legacy_layout_symlinks_migrate() {
    let s = Sandbox::new();
    s.preinstall_all();
    let theme_dir = s.path(".local/state/nocturne/theme");
    for rel in [
        ".config/niri",
        ".config/alacritty",
        ".config/fish",
        ".config/kitty",
        ".local/bin",
        ".local/share/bash-completion/completions",
        ".local/share/zsh/site-functions",
        ".config/nocturne/alacritty",
        ".local/state/nocturne/theme",
    ] {
        s.mkdir(&s.path(rel));
    }
    let links = [
        (
            "stow/niri/.config/niri/config.kdl",
            ".config/niri/config.kdl",
        ),
        ("stow/noctalia/.config/noctalia", ".config/noctalia"),
        (
            "alacritty/.config/alacritty/alacritty.toml",
            ".config/alacritty/alacritty.toml",
        ),
        ("bin/nocturne", ".local/bin/nocturne"),
        ("data/integration/wrapper.sh", ".local/bin/alacritty"),
        ("data/integration/wrapper.sh", ".local/bin/ghostty"),
        (
            "cli/completions/nocturne.bash",
            ".local/share/bash-completion/completions/nocturne",
        ),
        (
            "cli/completions/_nocturne",
            ".local/share/zsh/site-functions/_nocturne",
        ),
        ("stow/bash/.bashrc", ".bashrc"),
        (
            "stow/fish/.config/fish/config.fish",
            ".config/fish/config.fish",
        ),
        (
            "stow/kitty/.config/kitty/kitty.conf",
            ".config/kitty/kitty.conf",
        ),
        (
            "stow/alacritty/.config/nocturne/alacritty/alacritty.toml",
            ".config/nocturne/alacritty/alacritty.toml",
        ),
    ];
    for (source, link) in links {
        s.link(&repo(source), &s.path(link));
    }
    s.write_home(".config/niri/native.conf", "native niri\n");
    s.write(
        &theme_dir.join("alacritty.toml"),
        "# Generated by Nocturne theme: nocturne-crimson (dark).\nbackground = \"#0B0E13\"\n",
    );
    s.write(
        &theme_dir.join("ghostty-colors"),
        "user owned terminal theme\n",
    );
    let out = s.run(&["--skip-packages"]);
    out.ok("legacy layout migration exit code");
    out.not_contains("Existing configs to back up before installing");
    for absent in [
        ".config/niri/config.kdl",
        ".config/noctalia",
        ".config/alacritty/alacritty.toml",
        ".config/fish/config.fish",
        ".config/kitty/kitty.conf",
        ".config/nocturne/alacritty/alacritty.toml",
        ".config/nocturne/alacritty",
        ".bashrc",
        ".local/bin/alacritty",
        ".local/bin/ghostty",
        ".local/share/bash-completion/completions/nocturne",
        ".local/share/zsh/site-functions/_nocturne",
        ".local/state/nocturne/theme/alacritty.toml",
        ".local/state/nocturne/backups",
        ".local/state/nocturne/shell-backups",
    ] {
        assert_absent(&s.path(absent));
    }
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/ghostty-colors"),
        "user owned terminal theme",
    );
    assert_file(&s.path(".config/niri/native.conf"));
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
        (".local/bin/kitty", "data/integration/wrapper.sh"),
    ] {
        assert_copy_of(&s.path(target), &repo(source));
    }
    assert_file(&s.path(".local/bin/nocturne"));
}

#[test]
fn validation_failure_rolls_back() {
    let s = Sandbox::new();
    s.preinstall_all();
    s.mkdir(&s.path(".config/nocturne/niri"));
    s.mkdir(&s.path(".config/niri"));
    s.write_home(".config/nocturne/niri/config.kdl", "old niri\n");
    s.write_home(".config/niri/config.kdl", "native niri\n");
    let out = s.run_env(&[("TEST_NIRI_FAIL", "1")], &[]);
    out.fail("setup should fail when niri validation fails");
    assert_file(&s.path(".config/nocturne/niri/config.kdl"));
    assert_not_symlink(&s.path(".config/nocturne/niri/config.kdl"));
    assert_contains(&s.read_home(".config/nocturne/niri/config.kdl"), "old niri");
    assert_contains(&s.read_home(".config/niri/config.kdl"), "native niri");
    for absent in [
        ".config/nocturne/noctalia",
        ".local/bin/noctalia",
        ".local/bin/kitty",
        ".local/bin/starship",
        ".local/bin/nocturne",
        ".config/fish/conf.d/nocturne.fish",
        ".config/systemd/user/niri.service.d/nocturne.conf",
        ".local/state/nocturne/default-shell.tsv",
        ".pacman/chsh.log",
    ] {
        let path = if absent == ".pacman/chsh.log" {
            s.pacman.join("chsh.log")
        } else {
            s.path(absent)
        };
        assert_absent(&path);
    }
    assert_eq_str(
        read_text(&s.pacman.join("login-shell")).trim_end(),
        "/usr/bin/bash",
        "login shell unchanged after rollback",
    );
    let remaining = fs::read_dir(s.path(".local/state/nocturne/backups"))
        .map(|it| it.filter_map(Result::ok).count())
        .unwrap_or(0);
    assert_eq!(remaining, 0, "leftover backup entries after rollback");
}

#[test]
fn restore_preserves_current_files() {
    let s = Sandbox::new();
    s.preinstall_all();
    s.mkdir(&s.path(".config/nocturne/niri"));
    s.write_home(".config/nocturne/niri/config.kdl", "old niri\n");
    s.run(&[]).ok("setup exit code");
    let niri = s.path(".config/nocturne/niri/config.kdl");
    fs::remove_file(&niri).unwrap();
    s.write_home(".config/nocturne/niri/config.kdl", "new current\n");
    s.run(&["restore"]).ok("restore exit code");
    assert_contains(&s.read_home(".config/nocturne/niri/config.kdl"), "old niri");
    let pre = find_dir(&s.path(".local/state/nocturne/backups"), |name| {
        name.ends_with("-pre-restore")
    })
    .expect("expected a pre-restore snapshot");
    assert_file(&pre.join(".config/nocturne/niri/config.kdl"));
    assert_contains(
        &read_text(&pre.join(".config/nocturne/niri/config.kdl")),
        "new current",
    );
}

#[test]
fn restore_without_snapshot_fails() {
    let s = Sandbox::new();
    s.preinstall_all();
    let out = s.run(&["restore"]);
    out.fail("restore should fail without snapshots")
        .contains("No backup snapshots");
}

#[test]
fn dry_run_makes_no_changes() {
    let mut s = Sandbox::new();
    s.set_env("TEST_FONTS", "0");
    let out = s.run(&["--dry-run"]);
    out.ok("dry-run exit code")
        .contains("[dry-run]")
        .contains("pacman -Syu");
    assert_no_install_call(&s);
    for absent in [
        ".pacman/sudo.log",
        ".config",
        ".local/state/nocturne/theme",
        "Pictures",
    ] {
        let path = if absent == ".pacman/sudo.log" {
            s.pacman.join("sudo.log")
        } else {
            s.path(absent)
        };
        assert_absent(&path);
    }
    out.contains(&format!(
        "[dry-run] install default wallpaper to {}",
        s.path("Pictures/Wallpapers/Ellen.png").display()
    ));
    out.contains(&format!(
        "[dry-run] install animated wallpaper to {}",
        s.path("Pictures/Wallpapers/Ellen.mp4").display()
    ));
    out.contains(&format!(
        "[dry-run] write mpvpaper default assignment for {}",
        s.path("Pictures/Wallpapers/Ellen.mp4").display()
    ));
    out.contains("[dry-run] replace global OpenCode skills with 27 mandatory skills");
    assert_absent(&s.stub("niri"));
    assert_absent(&s.stub("fastfetch"));
}

#[test]
fn custom_xdg_config_home_rejected() {
    let mut s = Sandbox::new();
    s.preinstall_all();
    s.set_env(
        "TEST_XDG_CONFIG_HOME",
        &s.path("custom-config").display().to_string(),
    );
    let out = s.run(&[]);
    out.fail("setup should reject a custom XDG_CONFIG_HOME")
        .contains("XDG_CONFIG_HOME");
    for absent in [
        "custom-config",
        ".config/nocturne",
        ".config/niri",
        ".config/noctalia",
    ] {
        assert_absent(&s.path(absent));
    }
}

#[test]
fn non_arch_fallback_with_commands() {
    let s = Sandbox::new();
    fs::remove_file(s.stub("pacman")).unwrap();
    for pkg in ["niri", "noctalia", "kitty", "fish", "fastfetch", "starship"] {
        s.preinstall(pkg);
    }
    let out = s.run(&[]);
    out.ok("non-Arch setup exit code")
        .contains("pacman not found");
    assert_copy_of(
        &s.path(".config/nocturne/niri/config.kdl"),
        &repo("stow/niri/.config/nocturne/niri/config.kdl"),
    );
}

#[test]
fn non_arch_missing_core_fails() {
    let s = Sandbox::new();
    fs::remove_file(s.stub("pacman")).unwrap();
    let out = s.run(&[]);
    out.fail("non-Arch setup should fail without core commands")
        .contains("Missing required commands");
    assert_absent(&s.path(".config/nocturne"));
}

#[test]
fn skip_packages_installs_dotfiles() {
    let s = Sandbox::new();
    let out = s.run(&["--skip-packages"]);
    out.ok("skip-packages exit code");
    assert_no_install_call(&s);
    assert_absent(&s.pacman.join("sudo.log"));
    assert_copy_of(
        &s.path(".config/nocturne/niri/config.kdl"),
        &repo("stow/niri/.config/nocturne/niri/config.kdl"),
    );
}

#[test]
fn skip_packages_installs_fastfetch_without_stow() {
    let s = Sandbox::new();
    let out = s.run(&["--skip-packages"]);
    out.ok("skip-packages exit code without stow");
    assert_absent(&s.stub("stow"));
    assert_copy_of(
        &s.path(".config/nocturne/fastfetch/config.jsonc"),
        &repo("stow/fastfetch/.config/nocturne/fastfetch/config.jsonc"),
    );
    assert_copy_of(
        &s.path(".config/nocturne/fastfetch/ellen-joe.ans"),
        &repo("stow/fastfetch/.config/nocturne/fastfetch/ellen-joe.ans"),
    );
    assert_copy_of(
        &s.path(".local/bin/fastfetch"),
        &repo("data/integration/wrapper.sh"),
    );
}

#[test]
fn doctor_is_read_only() {
    let s = Sandbox::new();
    s.preinstall_all();
    s.mkdir(&s.path(".config/nocturne/niri"));
    s.write_home(".config/nocturne/niri/config.kdl", "existing\n");
    let out = s.run(&["doctor"]);
    out.ok("doctor exit code")
        .contains("System")
        .contains("Hardware")
        .contains("Packages")
        .contains("Dotfiles")
        .contains("Theme")
        .contains("Spicetify")
        .contains("not installed");
    assert_not_symlink(&s.path(".config/nocturne/niri/config.kdl"));
    assert_contains(&s.read_home(".config/nocturne/niri/config.kdl"), "existing");
    assert_absent(&s.path(".local/state/nocturne/backups"));
    assert_absent(&s.pacman.join("sudo.log"));
    assert_absent(&s.pacman.join("chown.log"));
    let systemctl = read_text(&s.pacman.join("systemctl.log"));
    for line in systemctl.lines() {
        assert!(
            line.starts_with("is-enabled "),
            "doctor must not change service state: {line}"
        );
    }
    assert_contains(&systemctl, "is-enabled NetworkManager.service");
    if s.pacman.join("spicetify.log").exists() {
        let log = read_text(&s.pacman.join("spicetify.log"));
        assert!(
            !log.contains(" apply"),
            "doctor must not apply Spicetify: {log}"
        );
        assert!(
            !log.contains("config"),
            "doctor must not configure Spicetify: {log}"
        );
    }
}

#[test]
fn theme_set_syncs_noctalia() {
    let mut s = Sandbox::new();
    s.preinstall_all();
    s.set_env("TEST_NOCTALIA_RUNNING", "1");
    let out = s.run(&[]);
    out.ok("setup exit code");
    assert_file(&s.pacman.join("noctalia.log"));
    let log = read_text(&s.pacman.join("noctalia.log"));
    assert_contains(&log, "color-scheme-set custom NocturneCrimson");
    assert_contains(&log, "theme-mode-set dark");
    out.contains("Noctalia theme applied: NocturneCrimson, mode dark.");
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/niri-colors.kdl"),
        "active-color \"#EA5367B3\"",
    );
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/kitty-colors.conf"),
        "background #0B0E13",
    );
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
        &s.read_home(".local/state/nocturne/theme/kitty-colors.conf"),
        "color1 #F05A68",
    );
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/kitty-colors.conf"),
        "active_tab_background #141922",
    );
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/nocturne.theme"),
        "theme[hi_fg]=\"#EA5367\"",
    );
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/htoprc"),
        "color_highlight=#EA5367",
    );
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/htoprc"),
        "color_background=#0B0E13",
    );
    s.write_home(
        ".local/state/nocturne/theme/nvim.lua",
        "-- Generated by Nocturne theme: nocturne-crimson (dark).\n",
    );
    s.write_home(".local/state/nocturne/theme/vim.vim", "user file\n");
    let htop = theme_dir.join("htoprc");
    let htop_text = read_text(&htop).replace("sort_key=46", "sort_key=99");
    fs::write(&htop, htop_text).unwrap();
    fs::write(s.pacman.join("noctalia.log"), "").unwrap();
    let out = s.run(&["theme", "set", "nocturne-monochrome", "light"]);
    out.ok("theme set exit code");
    out.contains("Theme set to nocturne-monochrome (light, resolved light).");
    out.contains("Noctalia palette updated: NocturneMonochrome, mode light.");
    assert_eq_str(
        s.read_home(".local/state/nocturne/theme/state").trim_end(),
        "profile=nocturne-monochrome\nmode=light\nresolved=light",
        "theme state",
    );
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/niri-colors.kdl"),
        "active-color \"#2B3038B3\"",
    );
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/kitty-colors.conf"),
        "background #F2F1EE",
    );
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/kitty-colors.conf"),
        "foreground #15171A",
    );
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/nocturne.theme"),
        "theme[hi_fg]=\"#2B3038\"",
    );
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/htoprc"),
        "color_highlight=#2B3038",
    );
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/htoprc"),
        "sort_key=99",
    );
    assert_absent(&theme_dir.join("nvim.lua"));
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/vim.vim"),
        "user file",
    );
    let log = read_text(&s.pacman.join("noctalia.log"));
    assert_contains(&log, "color-scheme-set custom NocturneMonochrome");
    assert_contains(&log, "theme-mode-set light");
    fs::write(s.pacman.join("noctalia.log"), "").unwrap();
    let out = s.run(&[]);
    out.ok("second setup exit code");
    out.contains("Resetting theme to default nocturne-crimson (dark).");
    assert_eq_str(
        s.read_home(".local/state/nocturne/theme/state").trim_end(),
        "profile=nocturne-crimson\nmode=dark\nresolved=dark",
        "setup resets theme to default",
    );
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/niri-colors.kdl"),
        "active-color \"#EA5367B3\"",
    );
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/kitty-colors.conf"),
        "background #0B0E13",
    );
    let log = read_text(&s.pacman.join("noctalia.log"));
    assert_contains(&log, "color-scheme-set custom NocturneCrimson");
    assert_contains(&log, "theme-mode-set dark");
    out.contains("Noctalia theme applied: NocturneCrimson, mode dark.");
}

#[test]
fn theme_auto_mode() {
    let mut s = Sandbox::new();
    s.preinstall_all();
    s.set_env("TEST_NOCTALIA_RUNNING", "1");
    s.set_env("TEST_NOCTALIA_RESOLVED", "light");
    let out = s.run(&["theme", "set", "nocturne-crimson", "auto"]);
    out.ok("theme auto exit code");
    out.contains("Theme set to nocturne-crimson (auto, resolved light).");
    out.contains("Noctalia palette updated: NocturneCrimson, mode auto.");
    out.contains("Auto mode: Noctalia follows its day/night schedule.");
    assert_eq_str(
        s.read_home(".local/state/nocturne/theme/state").trim_end(),
        "profile=nocturne-crimson\nmode=auto\nresolved=light",
        "auto state",
    );
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/kitty-colors.conf"),
        "background #F4EFE8",
    );
    let log = read_text(&s.pacman.join("noctalia.log"));
    assert_contains(&log, "color-scheme-set custom NocturneCrimson");
    assert_contains(&log, "theme-mode-set auto");
    assert_contains(&log, "theme-mode-get");
    let out = s.run(&["theme", "preview"]);
    out.ok("preview auto exit code")
        .contains("resolved light")
        .contains("#F4EFE8");
    s.install_fixture_stub("date");
    s.unset_env("TEST_NOCTALIA_RUNNING");
    let out = s.run(&["theme", "mode", "auto"]);
    out.ok("auto fallback exit code")
        .contains("Noctalia is not running; auto uses the local fallback (dark)");
    assert_eq_str(
        s.read_home(".local/state/nocturne/theme/state").trim_end(),
        "profile=nocturne-crimson\nmode=auto\nresolved=dark",
        "auto fallback state",
    );
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/kitty-colors.conf"),
        "background #0B0E13",
    );
}

#[test]
fn theme_preview_list_help() {
    let s = Sandbox::new();
    s.preinstall_all();
    let out = s.run(&["theme", "list"]);
    out.ok("list exit code")
        .contains("nocturne-crimson")
        .contains("nocturne-monochrome")
        .contains("Modes: dark, light, auto");
    let out = s.run(&["theme", "preview", "nocturne-crimson", "dark"]);
    out.ok("preview exit code")
        .contains("Nocturne Crimson (nocturne-crimson, resolved dark)")
        .contains("#EA5367")
        .contains("#0B0E13");
    out.not_contains("\x1b[48;2;");
    let out = s.run_env(
        &[("NO_COLOR", "")],
        &["theme", "preview", "nocturne-monochrome", "light"],
    );
    out.ok("color preview exit code")
        .contains("\x1b[48;2;43;48;56m")
        .contains("#2B3038");
    let out = s.run(&["theme", "help"]);
    out.ok("theme help exit code")
        .contains("Usage: ./install.sh theme");
    s.run(&["theme", "preview", "bogus", "dark"])
        .fail("unknown profile should fail")
        .contains("Unknown theme profile: bogus");
    s.run(&["theme", "preview", "nocturne-crimson", "solar"])
        .fail("unknown mode should fail")
        .contains("Unknown theme mode: solar");
    let out = s.run(&["theme"]);
    out.ok("theme show default exit code")
        .contains("No saved theme state")
        .contains("Profile: nocturne-crimson (Nocturne Crimson)");
}

#[test]
fn theme_argument_errors() {
    let s = Sandbox::new();
    s.preinstall_all();
    s.run(&["--skip-packages", "theme", "list"])
        .fail("--skip-packages should not apply to theme")
        .contains("--skip-packages only applies to setup");
    s.run(&["theme", "set"])
        .fail("theme set without profile should fail")
        .contains("Usage: ./install.sh theme set");
    s.run(&["theme", "mode"])
        .fail("theme mode without argument should fail")
        .contains("Usage: ./install.sh theme mode");
    s.run(&["theme", "show", "extra"])
        .fail("theme show extra should fail")
        .contains("theme show takes no arguments");
    s.run(&["theme", "bogus"])
        .fail("unknown theme subcommand should fail")
        .contains("Unknown theme command: bogus");
    s.run(&["theme", "set", "nocturne-crimson", "solar"])
        .fail("theme set unknown mode should fail")
        .contains("Unknown theme mode: solar");
}

#[test]
fn theme_rollback_and_invalid_state() {
    let s = Sandbox::new();
    s.preinstall_all();
    s.run(&["theme", "set", "nocturne-crimson", "dark"])
        .ok("initial theme set");
    let theme_dir = s.path(".local/state/nocturne/theme");
    let before_state = s.read_home(".local/state/nocturne/theme/state");
    let before_niri = s.read_home(".local/state/nocturne/theme/niri-colors.kdl");
    let before_kitty = s.read_home(".local/state/nocturne/theme/kitty-colors.conf");
    let out = s.run_env(
        &[("TEST_NIRI_FAIL", "1")],
        &["theme", "set", "nocturne-monochrome", "light"],
    );
    out.fail("theme set should fail when niri validation fails")
        .contains("Generated Niri colors failed validation");
    assert_eq_str(
        &s.read_home(".local/state/nocturne/theme/state"),
        &before_state,
        "state unchanged after failed validation",
    );
    assert_eq_str(
        &s.read_home(".local/state/nocturne/theme/niri-colors.kdl"),
        &before_niri,
        "niri colors unchanged after failed validation",
    );
    assert_eq_str(
        &s.read_home(".local/state/nocturne/theme/kitty-colors.conf"),
        &before_kitty,
        "kitty colors unchanged after failed validation",
    );
    let leftovers = fs::read_dir(&theme_dir)
        .unwrap()
        .filter_map(Result::ok)
        .filter(|e| e.file_name().to_string_lossy().starts_with(".render."))
        .count();
    assert_eq!(leftovers, 0, "no temporary render directories left behind");
    let out = s.run(&["theme", "mode", "light"]);
    out.ok("theme mode light")
        .contains("Noctalia is not running; only generated theme files were updated");
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/state"),
        "mode=light",
    );
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/state"),
        "resolved=light",
    );
    assert_contains(
        &s.read_home(".local/state/nocturne/theme/kitty-colors.conf"),
        "background #F4EFE8",
    );
    s.write_home(
        ".local/state/nocturne/theme/state",
        "profile=nocturne-crimson\nmode=wrong\nresolved=light\n",
    );
    let out = s.run(&["theme", "show"]);
    out.ok("show with invalid state")
        .contains("Theme state is invalid")
        .contains("Profile: nocturne-crimson (Nocturne Crimson)");
    let out = s.run(&["theme", "mode", "dark"]);
    out.ok("mode after invalid state falls back to default profile")
        .contains("Ignoring invalid theme state; using default profile nocturne-crimson.");
    assert_eq_str(
        s.read_home(".local/state/nocturne/theme/state").trim_end(),
        "profile=nocturne-crimson\nmode=dark\nresolved=dark",
        "state repaired",
    );
}

#[test]
fn theme_dry_run_and_set_failure() {
    let mut s = Sandbox::new();
    s.preinstall_all();
    s.set_env("TEST_NOCTALIA_RUNNING", "1");
    let out = s.run(&["--dry-run", "theme", "set", "nocturne-monochrome", "light"]);
    out.ok("theme dry-run exit code")
        .contains("[dry-run] write")
        .contains("theme would be set to nocturne-monochrome (light, resolved light)");
    assert_absent(&s.path(".local/state/nocturne/theme"));
    assert_absent(&s.pacman.join("noctalia.log"));
    let out = s.run_env(
        &[("TEST_NOCTALIA_SET_FAIL", "1")],
        &["theme", "set", "nocturne-monochrome", "light"],
    );
    out.ok("theme set should succeed when Noctalia set fails");
    out.contains("Could not update the Noctalia runtime palette.");
    out.contains("Noctalia runtime was not updated; generated theme files are ready.");
    assert_eq_str(
        s.read_home(".local/state/nocturne/theme/state").trim_end(),
        "profile=nocturne-monochrome\nmode=light\nresolved=light",
        "state saved despite IPC failure",
    );
}
