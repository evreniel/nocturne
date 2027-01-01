#![allow(dead_code)]

use std::collections::{BTreeMap, HashSet};
use std::env;
use std::fs;
use std::os::unix::fs::{symlink, PermissionsExt};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicUsize, Ordering};

const BLOCKED: &[&str] = &[
    "pacman",
    "sudo",
    "doas",
    "stow",
    "niri",
    "noctalia",
    "alacritty",
    "uwsm",
    "xwayland-satellite",
    "playerctl",
    "wpctl",
    "pipewire",
    "pipewire-pulse",
    "systemctl",
    "fc-list",
    "sddm",
    "thunar",
    "chsh",
    "getent",
    "paru",
    "yay",
    "kitty",
    "ghostty",
    "foot",
    "wezterm",
    "zed",
    "zeditor",
    "code",
    "code-oss",
    "codium",
    "vscodium",
    "nvim",
    "neovim",
    "vim",
    "helix",
    "hx",
    "emacs",
    "sublime_text",
    "subl",
    "zsh",
    "fish",
    "nano",
    "starship",
    "btop",
    "htop",
    "fastfetch",
    "fzf",
    "zoxide",
    "lua",
    "luac",
    "feroxbuster",
    "ffuf",
    "mpvpaper",
    "vkd3d",
    "suricata",
    "opencode",
    "npm",
    "npx",
    "curl",
    "spicetify",
    "spotify",
    "gcc",
    "cc",
    "clang",
    "rustc",
    "rustup",
    "cargo",
    "actionlint",
    "android-studio",
    "composer",
    "cppcheck",
    "direnv",
    "git-filter-repo",
    "gitleaks",
    "lazygit",
    "php",
    "python",
    "shellcheck",
    "syft",
    "trivy",
    "zip",
];

pub const KERNEL_RELEASE: &str = "6.12.1-arch1-1";
pub const SPOTIFY_VERSION: &str = "1.3.12.2781.g1dd5c2566d12";
pub const SPICETIFY_VERSION: &str = "2.46.7";

static NEXT: AtomicUsize = AtomicUsize::new(1);

pub fn fixture_root() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures")
}

pub fn repo_root() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
}

pub fn bin_path() -> &'static str {
    env!("CARGO_BIN_EXE_nocturne")
}

pub struct Out {
    pub code: i32,
    pub text: String,
}

pub struct Sandbox {
    pub base: PathBuf,
    pub home: PathBuf,
    pub stubs: PathBuf,
    pub templates: PathBuf,
    pub pacman: PathBuf,
    pub sandbox_bin: PathBuf,
    pub spotify: PathBuf,
    pub pci: PathBuf,
    pub modules: PathBuf,
    env: BTreeMap<String, String>,
    root_override: Option<PathBuf>,
}

impl Sandbox {
    pub fn new() -> Self {
        let id = NEXT.fetch_add(1, Ordering::SeqCst);
        let base = PathBuf::from(format!(
            "{}/nocturne-rs-test-{}-{id}",
            env::temp_dir().display(),
            std::process::id()
        ));
        let _ = fs::remove_dir_all(&base);
        let home = base.join("home");
        let stubs = base.join("stubs");
        let templates = base.join("templates");
        let pacman = base.join("pacman");
        let sandbox_bin = base.join("sandbox-bin");
        let spotify = base.join("spotify");
        let pci = base.join("pci");
        let modules = base.join("modules");
        for dir in [
            &home,
            &stubs,
            &templates,
            &pacman,
            &sandbox_bin,
            &spotify,
            &pci,
            &modules,
        ] {
            fs::create_dir_all(dir).unwrap();
        }
        make_symlink_farm(&sandbox_bin);
        let fixtures = fixture_root();
        for dir in ["stubs", "templates"] {
            for entry in fs::read_dir(fixtures.join(dir)).unwrap() {
                let entry = entry.unwrap();
                let name = entry.file_name();
                if dir == "stubs"
                    && matches!(name.to_string_lossy().as_ref(), "date" | "yay" | "paru")
                {
                    continue;
                }
                let dest = match dir {
                    "stubs" => stubs.join(&name),
                    _ => templates.join(&name),
                };
                fs::copy(entry.path(), &dest).unwrap();
                set_exec(&dest);
            }
        }
        fs::write(pacman.join("login-shell"), "/usr/bin/bash\n").unwrap();
        fs::write(pacman.join("installed"), "").unwrap();
        fs::write(
            pacman.join("versions"),
            format!("spotify 1:1.3.12.2781-1\nspicetify-cli {SPICETIFY_VERSION}-2\n"),
        )
        .unwrap();
        fs::write(pacman.join("systemctl-enabled"), "").unwrap();
        fs::write(
            pacman.join("pacman.conf"),
            "[options]\nArchitecture = auto\n\n[core]\nInclude = /etc/pacman.d/mirrorlist\n\n[extra]\nInclude = /etc/pacman.d/mirrorlist\n\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n",
        )
        .unwrap();
        fs::create_dir_all(modules.join(KERNEL_RELEASE)).unwrap();
        fs::write(modules.join(KERNEL_RELEASE).join("pkgbase"), "linux\n").unwrap();
        fs::create_dir_all(spotify.join("Apps")).unwrap();
        fs::write(spotify.join("Apps/xpui.spa"), "stock xpui\n").unwrap();
        fs::write(spotify.join("Apps/login.spa"), "stock login\n").unwrap();
        let spotify_bin = spotify.join("spotify");
        fs::write(
            &spotify_bin,
            format!(
                "#!/usr/bin/env bash\nprintf 'Spotify version %s, Copyright (c) 2026, Spotify Ltd\\n' \"${{TEST_SPOTIFY_VERSION:-{SPOTIFY_VERSION}}}\"\n"
            ),
        )
        .unwrap();
        set_exec(&spotify_bin);
        Self {
            base,
            home,
            stubs,
            templates,
            pacman,
            sandbox_bin,
            spotify,
            pci,
            modules,
            env: BTreeMap::new(),
            root_override: None,
        }
    }

    pub fn set_env(&mut self, key: &str, value: &str) {
        self.env.insert(key.to_string(), value.to_string());
    }

    pub fn unset_env(&mut self, key: &str) {
        self.env.remove(key);
    }

    pub fn set_root(&mut self, root: &Path) {
        self.root_override = Some(root.to_path_buf());
    }

    pub fn set_systemctl_enabled(&self, units: &[&str]) {
        let mut content = String::new();
        for unit in units {
            content.push_str(unit);
            content.push('\n');
        }
        fs::write(self.pacman.join("systemctl-enabled"), content).unwrap();
    }

    pub fn add_gpu(&self, bdf: &str, vendor: &str, device: &str) {
        let dir = self.pci.join(bdf);
        fs::create_dir_all(&dir).unwrap();
        fs::write(dir.join("vendor"), format!("0x{vendor}\n")).unwrap();
        fs::write(dir.join("device"), format!("0x{device}\n")).unwrap();
        fs::write(dir.join("class"), "0x030000\n").unwrap();
    }

    pub fn set_kernel(&mut self, release: &str, pkgbase: Option<&str>) {
        self.set_env("NOCTURNE_KERNEL_RELEASE", release);
        if let Some(pkgbase) = pkgbase {
            let dir = self.modules.join(release);
            fs::create_dir_all(&dir).unwrap();
            fs::write(dir.join("pkgbase"), format!("{pkgbase}\n")).unwrap();
        }
    }

    pub fn install_chown_stub(&self) {
        let path = self.stub("chown");
        let script = "#!/usr/bin/env bash\nstate=${TEST_PACMAN_STATE:?}\nprintf '%s\\n' \"$*\" >>\"$state/chown.log\"\nif [[ ${TEST_CHOWN_FAIL:-0} == 1 ]]; then\n    printf 'chown: simulated failure\\n' >&2\n    exit 1\nfi\n/usr/bin/chown \"$@\" || exit $?\nargs=(\"$@\")\nlast=\"${args[${#args[@]}-1]}\"\nif [[ -d $last ]]; then\n    chmod -R u+rwX \"$last\"\nfi\n";
        fs::write(&path, script).unwrap();
        set_exec(&path);
    }

    pub fn path(&self, rel: &str) -> PathBuf {
        self.home.join(rel)
    }

    pub fn stub(&self, name: &str) -> PathBuf {
        self.stubs.join(name)
    }

    pub fn write(&self, path: &Path, content: &str) {
        if let Some(parent) = path.parent() {
            fs::create_dir_all(parent).unwrap();
        }
        fs::write(path, content).unwrap();
    }

    pub fn write_home(&self, rel: &str, content: &str) -> PathBuf {
        let path = self.path(rel);
        self.write(&path, content);
        path
    }

    pub fn mkdir(&self, path: &Path) {
        fs::create_dir_all(path).unwrap();
    }

    pub fn link(&self, target: &Path, link: &Path) {
        if let Some(parent) = link.parent() {
            fs::create_dir_all(parent).unwrap();
        }
        let _ = fs::remove_file(link);
        symlink(target, link).unwrap();
    }

    pub fn read(&self, path: &Path) -> String {
        fs::read_to_string(path).unwrap_or_else(|error| {
            panic!("could not read {}: {error}", path.display());
        })
    }

    pub fn read_home(&self, rel: &str) -> String {
        self.read(&self.path(rel))
    }

    pub fn mode(&self, path: &Path) -> u32 {
        fs::metadata(path).unwrap().permissions().mode() & 0o777
    }

    pub fn install_fixture_stub(&self, name: &str) {
        let dest = self.stub(name);
        fs::copy(fixture_root().join("stubs").join(name), &dest).unwrap();
        set_exec(&dest);
    }

    pub fn install_stub(&self, cmd: &str) {
        if cmd.is_empty() {
            return;
        }
        let dest = self.stub(cmd);
        if dest.exists() || fs::symlink_metadata(&dest).is_ok() {
            return;
        }
        fs::copy(self.templates.join(cmd), &dest).unwrap();
        set_exec(&dest);
    }

    pub fn preinstall(&self, pkg: &str) {
        let installed = self.pacman.join("installed");
        let mut content = fs::read_to_string(&installed).unwrap_or_default();
        if !content.lines().any(|line| line == pkg) {
            if !content.is_empty() && !content.ends_with('\n') {
                content.push('\n');
            }
            content.push_str(pkg);
            content.push('\n');
            fs::write(&installed, content).unwrap();
        }
        let cmd = command_for_package(pkg);
        if !cmd.is_empty() {
            self.install_stub(&cmd);
        }
    }

    pub fn preinstall_official(&self) {
        for pkg in core_packages().into_iter().chain(official_packages()) {
            self.preinstall(&pkg);
        }
    }

    pub fn preinstall_aur(&self) {
        for pkg in packages(true) {
            self.preinstall(&pkg);
        }
    }

    pub fn preinstall_all(&self) {
        self.preinstall_official();
        self.preinstall_aur();
    }

    pub fn run(&self, args: &[&str]) -> Out {
        self.run_env(&[], args)
    }

    pub fn run_env(&self, overrides: &[(&str, &str)], args: &[&str]) -> Out {
        self.run_program(Path::new(bin_path()), overrides, args)
    }

    pub fn run_program(&self, program: &Path, overrides: &[(&str, &str)], args: &[&str]) -> Out {
        let mut env_map: BTreeMap<String, String> = BTreeMap::new();
        let defaults: Vec<(&str, String)> = vec![
            ("HOME", self.home.display().to_string()),
            (
                "XDG_STATE_HOME",
                self.home.join(".local/state").display().to_string(),
            ),
            (
                "PATH",
                format!("{}:{}", self.stubs.display(), self.sandbox_bin.display()),
            ),
            ("TEST_PACMAN_STATE", self.pacman.display().to_string()),
            ("TEST_STUB_DIR", self.stubs.display().to_string()),
            ("TEST_TEMPLATES", self.templates.display().to_string()),
            ("TEST_FONTS", "1".into()),
            ("TEST_NIRI_FAIL", "0".into()),
            ("TEST_NOCTALIA_FAIL", "0".into()),
            ("TEST_NOCTALIA_RUNNING", "0".into()),
            ("TEST_NOCTALIA_SET_FAIL", "0".into()),
            ("TEST_NOCTALIA_PALETTE", "NocturneCrimson".into()),
            ("TEST_NOCTALIA_RESOLVED", "dark".into()),
            ("TEST_GIT_PULL_FAIL", "0".into()),
            ("TEST_GIT_DIRTY", "0".into()),
            ("TEST_SYSTEMCTL_FAIL", "0".into()),
            ("TEST_SYSTEMCTL_NETWORK_FAIL", "0".into()),
            ("TEST_CHOWN_FAIL", "0".into()),
            ("TEST_CHSH_FAIL", "0".into()),
            ("TEST_NPM_FAIL", "0".into()),
            ("TEST_CURL_FAIL", "0".into()),
            ("TEST_SKILLS_FAIL", "0".into()),
            ("TEST_OPENCODE_PLUGIN_FAIL", "0".into()),
            ("TEST_SPICETIFY_FAIL", "0".into()),
            ("TEST_SPICETIFY_DOWNLOAD_FAIL", "0".into()),
            ("TEST_SPICETIFY_RESTORE_FAIL", "0".into()),
            ("TEST_SPOTIFY_VERSION", SPOTIFY_VERSION.into()),
            ("TEST_SPICETIFY_VERSION", SPICETIFY_VERSION.into()),
            ("TEST_LEGACY_AUR_FAIL", "0".into()),
            ("SHELL", String::new()),
            ("NOCTURNE_BACKUP_RETENTION", String::new()),
            (
                "NOCTURNE_SDDM_THEME_DIR",
                self.home
                    .join(".test-sddm/themes/nocturne")
                    .display()
                    .to_string(),
            ),
            (
                "NOCTURNE_SDDM_CONFIG_DIR",
                self.home
                    .join(".test-sddm/sddm.conf.d")
                    .display()
                    .to_string(),
            ),
            (
                "NOCTURNE_PACMAN_CONF",
                self.pacman.join("pacman.conf").display().to_string(),
            ),
            ("NOCTURNE_PCI_SYSFS", self.pci.display().to_string()),
            ("NOCTURNE_MODULES_DIR", self.modules.display().to_string()),
            ("NOCTURNE_KERNEL_RELEASE", KERNEL_RELEASE.into()),
            ("NOCTURNE_SPOTIFY_DIR", self.spotify.display().to_string()),
            ("LC_ALL", "C".into()),
            ("NO_COLOR", "1".into()),
            (
                "NOCTURNE_ROOT",
                self.root_override
                    .clone()
                    .unwrap_or_else(repo_root)
                    .display()
                    .to_string(),
            ),
        ];
        for (key, value) in defaults {
            env_map.insert(key.to_string(), value);
        }
        for (key, value) in &self.env {
            if value.is_empty() && key == "NO_COLOR" {
                env_map.remove(key);
            } else {
                env_map.insert(key.clone(), value.clone());
            }
        }
        for (key, value) in overrides {
            if *key == "NO_COLOR" && value.is_empty() {
                env_map.remove(*key);
            } else {
                env_map.insert((*key).to_string(), (*value).to_string());
            }
        }
        if let Some(value) = self.env.get("TEST_XDG_CONFIG_HOME") {
            env_map.insert("XDG_CONFIG_HOME".into(), value.clone());
        }
        if let Some(value) = self.env.get("XDG_CONFIG_HOME") {
            env_map.insert("XDG_CONFIG_HOME".into(), value.clone());
        }
        let output = Command::new(program)
            .args(args)
            .env_clear()
            .envs(env_map)
            .stdin(Stdio::null())
            .output()
            .unwrap();
        let mut text = String::from_utf8_lossy(&output.stdout).into_owned();
        text.push_str(&String::from_utf8_lossy(&output.stderr));
        let code = output.status.code().unwrap_or(1);
        Out { code, text }
    }

    pub fn run_installer(&self, args: &[&str]) -> Out {
        self.run(args)
    }
}

impl Drop for Sandbox {
    fn drop(&mut self) {
        if env::var_os("NOCTURNE_KEEP_TEST").is_none() {
            let _ = fs::remove_dir_all(&self.base);
        }
    }
}

impl Out {
    pub fn ok(&self, label: &str) -> &Self {
        assert!(
            self.code == 0,
            "{label}: expected success, got {}\n{}",
            self.code,
            self.text
        );
        self
    }

    pub fn fail(&self, label: &str) -> &Self {
        assert!(
            self.code != 0,
            "{label}: expected failure, got success\n{}",
            self.text
        );
        self
    }

    pub fn contains(&self, needle: &str) -> &Self {
        assert!(
            self.text.contains(needle),
            "expected output to contain [{needle}]\n{}",
            self.text
        );
        self
    }

    pub fn not_contains(&self, needle: &str) -> &Self {
        assert!(
            !self.text.contains(needle),
            "expected output not to contain [{needle}]\n{}",
            self.text
        );
        self
    }
}

fn set_exec(path: &Path) {
    let mut perms = fs::metadata(path).unwrap().permissions();
    perms.set_mode(0o755);
    fs::set_permissions(path, perms).unwrap();
}

fn make_symlink_farm(dest: &Path) {
    let blocked: HashSet<&str> = BLOCKED.iter().copied().collect();
    let mut entries: Vec<_> = fs::read_dir("/usr/bin")
        .unwrap()
        .filter_map(Result::ok)
        .collect();
    entries.sort_by_key(|entry| entry.file_name());
    for entry in entries {
        let name = entry.file_name();
        let name_str = name.to_string_lossy();
        if blocked.contains(name_str.as_ref()) {
            continue;
        }
        let link = dest.join(&name);
        if fs::symlink_metadata(&link).is_ok() {
            continue;
        }
        symlink(entry.path(), &link).unwrap();
    }
}

fn packages(aur_only: bool) -> Vec<String> {
    let content = fs::read_to_string(repo_root().join("data/packages.tsv")).unwrap();
    let mut out = Vec::new();
    for line in content.lines() {
        let line = line.trim_end_matches('\r');
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        let mut fields = line.split('\t');
        let Some(name) = fields.next() else { continue };
        let Some(group) = fields.next() else { continue };
        if aur_only {
            if group == "aur" {
                out.push(name.to_string());
            }
        } else if matches!(group, "desktop" | "dev" | "security") {
            out.push(name.to_string());
        }
    }
    out
}

pub fn aur_packages() -> Vec<String> {
    packages(true)
}

pub fn official_packages() -> Vec<String> {
    packages(false)
}

pub fn core_packages() -> Vec<String> {
    let content = fs::read_to_string(repo_root().join("data/packages.tsv")).unwrap();
    let mut out = Vec::new();
    for line in content.lines() {
        let line = line.trim_end_matches('\r');
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        let mut fields = line.split('\t');
        if let (Some(name), Some("core")) = (fields.next(), fields.next()) {
            out.push(name.to_string());
        }
    }
    out
}

pub fn command_for_package(pkg: &str) -> String {
    match pkg {
        "niri" => "niri",
        "noctalia" => "noctalia",
        "uwsm" => "uwsm",
        "sddm" => "sddm",
        "thunar" => "thunar",
        "xwayland-satellite" => "xwayland-satellite",
        "pipewire" => "pipewire",
        "pipewire-pulse" => "pipewire-pulse",
        "wireplumber" => "wpctl",
        "playerctl" => "playerctl",
        "kitty" => "kitty",
        "fish" => "fish",
        "starship" => "starship",
        "btop" => "btop",
        "htop" => "htop",
        "fastfetch" => "fastfetch",
        "nano" => "nano",
        "opencode" => "opencode",
        "zed" => "zeditor",
        "spicetify-cli" => "spicetify",
        "code" => "code",
        "vscodium-bin" => "codium",
        "neovim" => "nvim",
        "helix" => "hx",
        "vim" => "vim",
        "emacs" => "emacs",
        "sublime-text-4" => "subl",
        _ => "",
    }
    .to_string()
}

pub fn assert_contains(haystack: &str, needle: &str) {
    assert!(
        haystack.contains(needle),
        "expected output to contain [{needle}], got:\n{haystack}"
    );
}

pub fn assert_not_contains(haystack: &str, needle: &str) {
    assert!(
        !haystack.contains(needle),
        "expected output not to contain [{needle}], got:\n{haystack}"
    );
}

pub fn assert_eq_str(actual: &str, expected: &str, label: &str) {
    assert_eq!(actual, expected, "{label}");
}

pub fn assert_file(path: &Path) {
    assert!(
        fs::symlink_metadata(path)
            .map(|m| m.file_type().is_file())
            .unwrap_or(false),
        "expected file: {}",
        path.display()
    );
}

pub fn assert_dir(path: &Path) {
    assert!(
        fs::symlink_metadata(path)
            .map(|m| m.file_type().is_dir())
            .unwrap_or(false),
        "expected directory: {}",
        path.display()
    );
}

pub fn assert_absent(path: &Path) {
    assert!(
        fs::symlink_metadata(path).is_err(),
        "expected absent: {}",
        path.display()
    );
}

pub fn assert_symlink(path: &Path) {
    assert!(
        fs::symlink_metadata(path)
            .map(|m| m.file_type().is_symlink())
            .unwrap_or(false),
        "expected symlink: {}",
        path.display()
    );
}

pub fn assert_not_symlink(path: &Path) {
    assert!(
        fs::symlink_metadata(path)
            .map(|m| !m.file_type().is_symlink())
            .unwrap_or(false),
        "expected non-symlink: {}",
        path.display()
    );
}

pub fn assert_executable(path: &Path) {
    let mode = fs::metadata(path).unwrap().permissions().mode();
    assert!(mode & 0o111 != 0, "expected executable: {}", path.display());
}

pub fn assert_copy_of(target: &Path, source: &Path) {
    assert_file(target);
    assert_not_symlink(target);
    assert!(
        fs::read(target).ok() == fs::read(source).ok(),
        "file {} does not match {}",
        target.display(),
        source.display()
    );
}

pub fn read_text(path: &Path) -> String {
    fs::read_to_string(path).unwrap_or_else(|e| panic!("read {}: {e}", path.display()))
}

pub fn count_dirs(path: &Path) -> usize {
    fs::read_dir(path)
        .map(|it| {
            it.filter_map(Result::ok)
                .filter(|e| e.file_type().map(|t| t.is_dir()).unwrap_or(false))
                .count()
        })
        .unwrap_or(0)
}

pub fn find_dir(path: &Path, predicate: impl Fn(&str) -> bool) -> Option<PathBuf> {
    let mut entries: Vec<_> = fs::read_dir(path)
        .ok()?
        .filter_map(Result::ok)
        .filter(|e| e.file_type().map(|t| t.is_dir()).unwrap_or(false))
        .collect();
    entries.sort_by_key(|e| e.file_name());
    entries
        .into_iter()
        .map(|e| e.path())
        .find(|p| predicate(&p.file_name().unwrap().to_string_lossy()))
}

pub fn single_snapshot(sandbox: &Sandbox) -> PathBuf {
    let root = sandbox.path(".local/state/nocturne/backups");
    let mut dirs: Vec<_> = fs::read_dir(&root)
        .unwrap()
        .filter_map(Result::ok)
        .filter(|e| e.file_type().map(|t| t.is_dir()).unwrap_or(false))
        .map(|e| e.path())
        .collect();
    dirs.sort();
    assert!(
        !dirs.is_empty(),
        "expected a snapshot in {}",
        root.display()
    );
    dirs[0].clone()
}

pub fn elf_magic(path: &Path) -> bool {
    fs::read(path)
        .map(|bytes| bytes.starts_with(&[0x7f, b'E', b'L', b'F']))
        .unwrap_or(false)
}

pub fn assert_no_install_call(sandbox: &Sandbox) {
    let log = sandbox.pacman.join("pacman_calls.log");
    if let Ok(content) = fs::read_to_string(&log) {
        assert!(
            !content.contains("-Syu"),
            "unexpected pacman install call: {content}"
        );
    }
}
