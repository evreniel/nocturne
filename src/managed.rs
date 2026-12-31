use crate::backup::{
    backup_pending_conflicts, move_pending_entries_back, pending_add, pending_contains,
    pending_count, pending_entries, pending_reset, prune_backups, set_snapshot_dir,
    snapshot_cleanup_empty,
};
use crate::fsutil::{
    atomic_copy, atomic_write, file_sha256, files_equal, is_dir_nolink, is_file_nolink,
    is_writable, lexists, remove_path, resolve_path, symlink_target, walk_files_sorted,
};
use crate::output::{die, err, info, ok, section, warn};
use crate::paths::{
    check_xdg_config_home, dry_run, home, retention, root, state_dir, valid_name_token,
    validate_rel_path,
};
use std::collections::HashSet;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::OnceLock;

pub const DOTFILES_PACKAGES: [&str; 8] = [
    "niri",
    "noctalia",
    "kitty",
    "fish",
    "starship",
    "fastfetch",
    "btop",
    "opencode",
];

pub struct ManagedPaths {
    pub rels: Vec<String>,
    pub sources: Vec<PathBuf>,
    pub extras: HashSet<String>,
    pub integrations: Vec<String>,
}

static MANAGED: OnceLock<ManagedPaths> = OnceLock::new();
static REMOVED_COUNT: AtomicUsize = AtomicUsize::new(0);
static INSTALLED_CHANGED: OnceLock<std::sync::Mutex<Vec<String>>> = OnceLock::new();

fn installed_changed() -> &'static std::sync::Mutex<Vec<String>> {
    INSTALLED_CHANGED.get_or_init(|| std::sync::Mutex::new(Vec::new()))
}

pub fn removed_count() -> usize {
    REMOVED_COUNT.load(Ordering::SeqCst)
}

pub fn managed_paths() -> &'static ManagedPaths {
    MANAGED.get_or_init(load_managed_paths)
}

fn append_managed(rels: &mut Vec<String>, sources: &mut Vec<PathBuf>, rel: &str, source: PathBuf) {
    if !validate_rel_path(rel) {
        die(&format!("Refusing unsafe managed path: {rel}"));
    }
    rels.push(rel.to_string());
    sources.push(source);
}

fn load_managed_paths() -> ManagedPaths {
    let mut rels = Vec::new();
    let mut sources = Vec::new();
    let mut extras = HashSet::new();
    let mut integrations = Vec::new();
    let root_path = root();

    for pkg in DOTFILES_PACKAGES {
        if !valid_name_token(pkg) {
            die(&format!("Invalid dotfile package name: {pkg}"));
        }
        let dir = root_path.join("stow").join(pkg);
        if !is_dir_nolink(&dir) {
            die(&format!("Missing package directory: {}", dir.display()));
        }
        for path in walk_files_sorted(&dir) {
            if !is_file_nolink(&path) {
                continue;
            }
            let rel = path
                .strip_prefix(&dir)
                .unwrap_or(&path)
                .to_string_lossy()
                .into_owned();
            append_managed(&mut rels, &mut sources, &rel, path);
        }
    }

    let add_extra = |rel: &str,
                     source: PathBuf,
                     extras: &mut HashSet<String>,
                     rels: &mut Vec<String>,
                     sources: &mut Vec<PathBuf>| {
        if !source.exists() {
            return;
        }
        append_managed(rels, sources, rel, source);
        extras.insert(rel.to_string());
    };
    if let Ok(exe) = std::env::current_exe() {
        add_extra(
            ".local/bin/nocturne",
            exe,
            &mut extras,
            &mut rels,
            &mut sources,
        );
    }
    add_extra(
        ".local/bin/htop",
        root_path.join("data/integration/wrapper.sh"),
        &mut extras,
        &mut rels,
        &mut sources,
    );
    add_extra(
        ".local/bin/spotify",
        root_path.join("data/integration/wrapper.sh"),
        &mut extras,
        &mut rels,
        &mut sources,
    );
    add_extra(
        ".local/share/fish/completions/nocturne.fish",
        root_path.join("cli/completions/nocturne.fish"),
        &mut extras,
        &mut rels,
        &mut sources,
    );

    let map = root_path.join("data/integration/links.tsv");
    let content = fs::read_to_string(&map)
        .unwrap_or_else(|_| die(&format!("Integration map not found: {}", map.display())));
    let root_real = fs::canonicalize(root_path)
        .unwrap_or_else(|_| die(&format!("Cannot resolve {}", root_path.display())));
    for raw in content.lines() {
        let line = raw.trim_end_matches('\r');
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        if line.matches('\t').count() != 2 {
            die(&format!("Malformed integration map row: {line}"));
        }
        let mut fields = line.split('\t');
        let component = fields.next().unwrap_or("");
        let rel = fields.next().unwrap_or("");
        let source = fields.next().unwrap_or("");
        if !valid_name_token(component) {
            die(&format!("Invalid integration component: {component}"));
        }
        if !validate_rel_path(rel) {
            die(&format!("Invalid integration path: {rel}"));
        }
        if !validate_rel_path(source) {
            die(&format!("Invalid integration asset path: {source}"));
        }
        if !DOTFILES_PACKAGES.contains(&component) {
            continue;
        }
        let source_path = root_path.join(source);
        if !source_path.exists() {
            die(&format!(
                "Missing integration asset: {}",
                source_path.display()
            ));
        }
        let source_real = fs::canonicalize(&source_path).unwrap_or_else(|_| {
            die(&format!(
                "Cannot resolve integration asset: {}",
                source_path.display()
            ))
        });
        if !source_real.starts_with(&root_real) || !is_file_nolink(&source_real) {
            die(&format!("Integration asset escapes repository: {source}"));
        }
        if rels.iter().any(|item| item == rel) {
            die(&format!("Duplicate managed path in integration map: {rel}"));
        }
        append_managed(&mut rels, &mut sources, rel, source_real);
        extras.insert(rel.to_string());
        integrations.push(rel.to_string());
    }

    if rels.is_empty() {
        die("No files found in the dotfile components.");
    }
    ManagedPaths {
        rels,
        sources,
        extras,
        integrations,
    }
}

pub fn managed_source_for(rel: &str) -> Option<&'static Path> {
    let paths = managed_paths();
    paths
        .rels
        .iter()
        .position(|item| item == rel)
        .map(|index| paths.sources[index].as_path())
}

pub fn is_repo_link(link: &Path) -> bool {
    if !lexists(link) || symlink_target(link).is_none() {
        return false;
    }
    let resolved = resolve_path(link);
    let root_real = resolve_path(root());
    resolved.starts_with(&root_real)
}

pub fn is_link_to_dir(link: &Path, dir: &Path) -> bool {
    if symlink_target(link).is_none() {
        return false;
    }
    resolve_path(link) == resolve_path(dir)
}

fn state_file() -> PathBuf {
    state_dir().join("managed-files.tsv")
}

fn install_root_file() -> PathBuf {
    state_dir().join("root")
}

pub fn managed_state_hash(rel: &str) -> Option<String> {
    let file = state_file();
    if !is_file_nolink(&file) {
        return None;
    }
    let content = fs::read_to_string(file).ok()?;
    for line in content.lines() {
        let (key, hash) = line.split_once('\t')?;
        if key == rel {
            return Some(hash.to_string());
        }
    }
    None
}

pub fn managed_file_owned(rel: &str, target: &Path) -> bool {
    if !is_file_nolink(target) {
        return false;
    }
    let Some(source) = managed_source_for(rel) else {
        return false;
    };
    if files_equal(target, source) {
        return true;
    }
    let Some(stored) = managed_state_hash(rel) else {
        return false;
    };
    file_sha256(target)
        .map(|current| current == stored)
        .unwrap_or(false)
}

fn managed_parents_real(rel: &str) -> bool {
    let Some((parent, _)) = rel.rsplit_once('/') else {
        return true;
    };
    let mut prefix = String::new();
    for segment in parent.split('/') {
        if !prefix.is_empty() {
            prefix.push('/');
        }
        prefix.push_str(segment);
        if lexists(&home().join(&prefix)) && symlink_target(&home().join(&prefix)).is_some() {
            return false;
        }
    }
    true
}

fn write_state_file(dest: &Path, content: &str) -> bool {
    if fs::create_dir_all(state_dir()).is_err() {
        return false;
    }
    atomic_write(dest, content.as_bytes(), 0o644).is_ok()
}

pub fn managed_write_state() -> bool {
    if dry_run() {
        return true;
    }
    let paths = managed_paths();
    let mut content = String::new();
    for (rel, source) in paths.rels.iter().zip(paths.sources.iter()) {
        let Ok(hash) = file_sha256(source) else {
            return false;
        };
        content.push_str(rel);
        content.push('\t');
        content.push_str(&hash);
        content.push('\n');
    }
    if !write_state_file(&state_file(), &content) {
        return false;
    }
    write_state_file(&install_root_file(), &format!("{}\n", root().display()))
}

pub fn managed_state_clear() {
    if dry_run() {
        return;
    }
    let _ = fs::remove_file(state_file());
}

pub fn managed_root_clear() {
    if dry_run() {
        return;
    }
    let _ = fs::remove_file(install_root_file());
}

fn parent_rel(rel: &str) -> Option<&str> {
    rel.rsplit_once('/').map(|(parent, _)| parent)
}

pub fn check_target_writability() {
    if !is_writable(home()) {
        die(&format!("{} is not writable.", home().display()));
    }
    for rel in [".config", ".local"] {
        let path = home().join(rel);
        if symlink_target(&path).is_some() || (lexists(&path) && !is_dir_nolink(&path)) {
            die(&format!("{} must be a real directory.", path.display()));
        }
        if is_dir_nolink(&path) && !is_writable(&path) {
            die(&format!("{} is not writable.", path.display()));
        }
    }
    if pending_count() > 0 {
        for entry in pending_entries() {
            let path = home().join(&entry.rel);
            let parent = path.parent().unwrap_or(Path::new("/"));
            if !is_writable(parent) {
                die(&format!(
                    "Cannot move {}: parent directory is not writable.",
                    path.display()
                ));
            }
        }
    }
    for rel in &managed_paths().rels {
        let path = home().join(rel);
        let parent = path.parent().unwrap_or(Path::new("/"));
        if is_dir_nolink(parent) && !is_writable(parent) {
            die(&format!(
                "Cannot install {}: parent directory is not writable.",
                path.display()
            ));
        }
    }
    if pending_count() > 0 {
        let mut check = crate::paths::backup_root().to_path_buf();
        while !lexists(&check) && check != Path::new("/") && check != Path::new(".") {
            check = check.parent().unwrap_or(Path::new("/")).to_path_buf();
        }
        if !is_writable(&check) {
            die(&format!(
                "Backup location is not writable: {}",
                check.display()
            ));
        }
    }
}

pub fn scan_setup_conflicts() {
    pending_reset();
    let paths = managed_paths();
    for rel in &paths.rels {
        let target = home().join(rel);
        let mut skip_leaf = false;
        if let Some(parent) = parent_rel(rel) {
            let mut prefix = String::new();
            for segment in parent.split('/') {
                if !prefix.is_empty() {
                    prefix.push('/');
                }
                prefix.push_str(segment);
                let ancestor = home().join(&prefix);
                if prefix == ".config" || prefix == ".local" {
                    if symlink_target(&ancestor).is_some() {
                        die(&format!(
                            "{} is a symlink. Move it to a real directory before running Nocturne.",
                            ancestor.display()
                        ));
                    } else if lexists(&ancestor) && !is_dir_nolink(&ancestor) {
                        die(&format!(
                            "{} exists but is not a directory.",
                            ancestor.display()
                        ));
                    } else if !lexists(&ancestor) {
                        break;
                    }
                    continue;
                }
                if pending_contains(&prefix) {
                    skip_leaf = true;
                    break;
                }
                if let Some(link) = symlink_target(&ancestor) {
                    pending_add(&prefix, "symlink", &link.to_string_lossy());
                    skip_leaf = true;
                    break;
                } else if is_dir_nolink(&ancestor) {
                    continue;
                } else if lexists(&ancestor) {
                    pending_add(&prefix, "file", "-");
                    skip_leaf = true;
                    break;
                } else {
                    break;
                }
            }
        }
        if skip_leaf {
            continue;
        }
        if let Some(link) = symlink_target(&target) {
            pending_add(rel, "symlink", &link.to_string_lossy());
        } else if is_dir_nolink(&target) {
            pending_add(rel, "dir", "-");
        } else if lexists(&target) {
            let Some(source) = managed_source_for(rel) else {
                return;
            };
            if is_file_nolink(&target) && files_equal(&target, source) {
                continue;
            }
            pending_add(rel, "file", "-");
        }
    }
}

pub fn print_conflict_summary() {
    for entry in pending_entries() {
        let path = home().join(&entry.rel);
        if entry.kind == "symlink" {
            info(&format!(
                "conflict: {} (symlink -> {})",
                path.display(),
                entry.extra
            ));
        } else if entry.kind == "dir" {
            info(&format!("conflict: {} (directory)", path.display()));
        } else {
            info(&format!("conflict: {}", path.display()));
        }
    }
}

pub fn ensure_parent_dirs() -> bool {
    for rel in &managed_paths().rels {
        let parent = home()
            .join(rel)
            .parent()
            .unwrap_or(Path::new("/"))
            .to_path_buf();
        if dry_run() {
            info(&format!("[dry-run] mkdir -p {}", parent.display()));
        } else if fs::create_dir_all(&parent).is_err() {
            return false;
        }
    }
    true
}

pub fn install_managed_files() -> bool {
    installed_changed().lock().unwrap().clear();
    let paths = managed_paths();
    for (index, rel) in paths.rels.iter().enumerate() {
        let target = home().join(rel);
        let source = &paths.sources[index];
        if is_file_nolink(&target) && files_equal(&target, source) {
            continue;
        }
        if dry_run() {
            info(&format!("[dry-run] install {}", target.display()));
            continue;
        }
        if atomic_copy(source, &target, None).is_err() {
            return false;
        }
        installed_changed().lock().unwrap().push(rel.clone());
    }
    true
}

pub fn verify_managed_files() -> bool {
    let paths = managed_paths();
    for (rel, source) in paths.rels.iter().zip(paths.sources.iter()) {
        let target = home().join(rel);
        if !is_file_nolink(&target) {
            err(&format!(
                "Expected installed file is missing or not a regular file: {}",
                target.display()
            ));
            return false;
        }
        if !files_equal(&target, source) {
            err(&format!(
                "Installed file does not match the managed source: {}",
                target.display()
            ));
            return false;
        }
    }
    true
}

pub fn rollback_installed_files() -> bool {
    for rel in installed_changed().lock().unwrap().iter() {
        let target = home().join(rel);
        let Some(source) = managed_source_for(rel) else {
            continue;
        };
        if is_file_nolink(&target)
            && files_equal(&target, source)
            && !dry_run()
            && fs::remove_file(&target).is_err()
        {
            return false;
        }
    }
    true
}

fn remove_folded_component_links(verbose: bool) -> bool {
    let root = root();
    for pkg in DOTFILES_PACKAGES {
        let pairs = [
            (
                format!(".config/nocturne/{pkg}"),
                root.join("stow")
                    .join(pkg)
                    .join(".config/nocturne")
                    .join(pkg),
            ),
            (
                format!(".config/{pkg}"),
                root.join("stow").join(pkg).join(".config").join(pkg),
            ),
        ];
        for (rel, source_dir) in pairs {
            let target = home().join(&rel);
            if is_link_to_dir(&target, &source_dir) {
                if dry_run() {
                    if verbose {
                        info(&format!("[dry-run] remove {}", target.display()));
                    }
                } else if fs::remove_file(&target).is_err() {
                    return false;
                }
                REMOVED_COUNT.fetch_add(1, Ordering::SeqCst);
            }
        }
    }
    true
}

pub fn remove_managed_files(verbose: bool) -> bool {
    REMOVED_COUNT.store(0, Ordering::SeqCst);
    if !remove_folded_component_links(verbose) {
        return false;
    }
    let paths = managed_paths();
    for rel in &paths.rels {
        let target = home().join(rel);
        if !managed_parents_real(rel) {
            continue;
        }
        if symlink_target(&target).is_some() {
            if !is_repo_link(&target) {
                continue;
            }
        } else if !managed_file_owned(rel, &target) {
            continue;
        }
        if dry_run() {
            if verbose {
                info(&format!("[dry-run] remove {}", target.display()));
            }
        } else if let Err(error) = remove_path(&target) {
            let _ = error;
            return false;
        }
        REMOVED_COUNT.fetch_add(1, Ordering::SeqCst);
    }
    true
}

pub fn prune_empty_dirs() {
    for rel in &managed_paths().rels {
        let Some(mut parent) = parent_rel(rel).map(|value| value.to_string()) else {
            continue;
        };
        while parent.starts_with(".config/") || parent.starts_with(".local/") {
            let path = home().join(&parent);
            if fs::remove_dir(&path).is_err() {
                break;
            }
            match parent.rsplit_once('/') {
                Some((head, _)) if !head.is_empty() => parent = head.to_string(),
                _ => break,
            }
        }
    }
}

pub fn rollback_setup(snap: Option<&Path>) {
    info("Rolling back changes...");
    if !rollback_installed_files() {
        err("Could not remove installed files during rollback.");
    }
    prune_empty_dirs();
    if let Some(snap) = snap {
        if is_dir_nolink(snap) {
            if move_pending_entries_back(snap, pending_count()) {
                if snapshot_cleanup_empty(snap) {
                    info("Previous configs restored from backup.");
                } else {
                    err(&format!(
                        "Previous configs restored from backup. Backup kept at {}",
                        snap.display()
                    ));
                }
            } else {
                err(&format!(
                    "Could not restore every backup entry. Backup kept at {}",
                    snap.display()
                ));
            }
        }
    }
}

pub fn validate_installed_configs() -> bool {
    let mut failed = false;
    let niri_config = home().join(".config/nocturne/niri/config.kdl");
    let noctalia_config = home().join(".config/nocturne/noctalia/config.toml");
    if is_file_nolink(&niri_config) {
        if crate::process::command_exists("niri") {
            match crate::process::capture_stdout_lossy(
                "niri",
                &[
                    "validate".to_string(),
                    "-c".to_string(),
                    niri_config.to_string_lossy().into_owned(),
                ],
            ) {
                Some((true, _, _)) => ok("niri config is valid."),
                Some((false, stdout, stderr)) => {
                    err("niri validate failed:");
                    eprint!("{stdout}{stderr}");
                    failed = true;
                }
                None => {
                    err("niri validate failed:");
                    failed = true;
                }
            }
        } else {
            warn("niri not found; skipping config validation.");
        }
    }
    if is_file_nolink(&noctalia_config) {
        if crate::process::command_exists("noctalia") {
            match crate::process::capture_stdout_lossy(
                "noctalia",
                &[
                    "config".to_string(),
                    "validate".to_string(),
                    noctalia_config.to_string_lossy().into_owned(),
                ],
            ) {
                Some((true, _, _)) => ok("noctalia config is valid."),
                Some((false, stdout, stderr)) => {
                    err("noctalia config validation failed:");
                    eprint!("{stdout}{stderr}");
                    failed = true;
                }
                None => {
                    err("noctalia config validation failed:");
                    failed = true;
                }
            }
        } else {
            warn("noctalia not found; skipping config validation.");
        }
    }
    !failed
}

pub fn print_next_steps() {
    info(&format!(
        "Configs installed into {}/.config/nocturne.",
        home().display()
    ));
    if std::env::var_os("NIRI_SOCKET").is_some() {
        info("Inside a Niri session: Noctalia hot reloads. Restart the session for startup or Niri config changes.");
    } else if std::env::var_os("WAYLAND_DISPLAY").is_some() {
        info("Log out of the current session, choose Niri, and log in.");
    } else if crate::process::command_exists("uwsm") {
        info("Start Niri from a TTY with: uwsm start niri-session");
    } else {
        info("Start Niri from a TTY with: niri-session");
    }
}

pub fn setup_dotfiles() {
    section("Dotfiles");
    check_xdg_config_home();
    let paths = managed_paths();
    if !crate::legacy::legacy_migrate() {
        die("Could not remove legacy Nocturne links.");
    }
    scan_setup_conflicts();
    check_target_writability();

    if pending_count() > 0 {
        info("Existing configs to back up before installing:");
        print_conflict_summary();
    } else {
        info("No conflicting files found.");
    }

    if dry_run() {
        if pending_count() > 0 {
            info(&format!(
                "[dry-run] backup snapshot under {}/<timestamp>",
                crate::paths::backup_root().display()
            ));
        }
        ensure_parent_dirs();
        install_managed_files();
        info("[dry-run] validate installed configs with niri and noctalia");
        return;
    }

    set_snapshot_dir(None);
    let mut snapshot: Option<PathBuf> = None;
    if pending_count() > 0 {
        snapshot = backup_pending_conflicts();
        if snapshot.is_none() {
            die("Could not back up existing configs. Nothing was installed.");
        }
        let snap = snapshot.clone().unwrap();
        ok(&format!("Backed up existing configs to {}", snap.display()));
        set_snapshot_dir(Some(snap));
    }

    if !ensure_parent_dirs() {
        rollback_setup(snapshot.as_deref());
        die("Could not create config directories.");
    }
    if !install_managed_files() {
        rollback_setup(snapshot.as_deref());
        die("Could not install managed configs. Previous configs were restored.");
    }
    if !verify_managed_files() {
        rollback_setup(snapshot.as_deref());
        die("Installed files did not match the expected content. Previous configs were restored.");
    }
    if !validate_installed_configs() {
        rollback_setup(snapshot.as_deref());
        die("Config validation failed. Previous configs were restored.");
    }
    if !managed_write_state() {
        rollback_setup(snapshot.as_deref());
        die("Could not record the installed file state. Previous configs were restored.");
    }
    if let Some(snap) = snapshot.as_ref() {
        if pending_count() > 0 && !prune_backups(retention() as usize, std::slice::from_ref(snap)) {
            warn("Could not rotate old backup snapshots.");
        }
    }
    let _ = paths;
    ok("Dotfiles installed.");
    print_next_steps();
}

pub fn uninstall_dotfiles() {
    section("Uninstall");
    check_xdg_config_home();
    let _ = managed_paths();
    if !crate::legacy::legacy_migrate() {
        die("Could not remove legacy Nocturne links.");
    }

    if dry_run() {
        info(&format!(
            "[dry-run] remove Nocturne managed files from {}",
            home().display()
        ));
        remove_managed_files(true);
        let _ = crate::spicetify::spotify_noframe_remove();
        let _ = crate::wallpaper::wallpaper_focus_remove();
        crate::theme::gtk_theme_remove();
        let _ = crate::sddm::sddm_remove();
        let _ = crate::shell::default_shell_restore();
        return;
    }

    if !remove_managed_files(false) {
        die("Could not remove some managed files.");
    }
    let count = removed_count();
    if count == 0 {
        info("No Nocturne managed files found.");
    } else {
        prune_empty_dirs();
        ok(&format!("Removed {count} Nocturne managed file(s)."));
    }
    managed_state_clear();
    managed_root_clear();
    if !crate::spicetify::spotify_noframe_remove() {
        warn("Could not fully remove the Spotify launcher override or no-titlebar shim.");
    }
    if !crate::wallpaper::wallpaper_focus_remove() {
        warn("Could not remove the wallpaper focus daemon.");
    }
    crate::theme::gtk_theme_remove();
    if !crate::sddm::sddm_remove() {
        warn("Could not fully remove the Nocturne SDDM theme or restore its backup.");
    }
    if !crate::shell::default_shell_restore() {
        warn("Could not restore the login shell.");
    }
    info(&format!(
        "User files and backups in {} were left untouched.",
        crate::paths::backup_root().display()
    ));
}
