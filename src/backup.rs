use crate::fsutil::{
    is_dir_nolink, is_file_nolink, lexists, remove_path, sorted_entries, timestamp,
};
use crate::output::{err, info, warn};
use crate::paths::{backup_root, dry_run, retention};
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::{Mutex, OnceLock};

#[derive(Debug, Clone)]
pub struct PendingEntry {
    pub rel: String,
    pub kind: String,
    pub extra: String,
}

static PENDING: OnceLock<Mutex<Vec<PendingEntry>>> = OnceLock::new();
static SNAPSHOT_DIR: OnceLock<Mutex<Option<PathBuf>>> = OnceLock::new();

fn pending() -> &'static Mutex<Vec<PendingEntry>> {
    PENDING.get_or_init(|| Mutex::new(Vec::new()))
}

pub fn pending_reset() {
    pending().lock().unwrap().clear();
}

pub fn pending_contains(rel: &str) -> bool {
    pending().lock().unwrap().iter().any(|item| item.rel == rel)
}

pub fn pending_add(rel: &str, kind: &str, extra: &str) {
    if !crate::paths::validate_rel_path(rel) {
        crate::output::die(&format!("Invalid pending path: {rel}"));
    }
    if !matches!(kind, "file" | "dir" | "symlink") {
        crate::output::die(&format!("Invalid pending entry type: {kind}"));
    }
    let extra = if extra.is_empty() { "-" } else { extra };
    pending().lock().unwrap().push(PendingEntry {
        rel: rel.to_string(),
        kind: kind.to_string(),
        extra: extra.to_string(),
    });
}

pub fn pending_entries() -> Vec<PendingEntry> {
    pending().lock().unwrap().clone()
}

pub fn pending_count() -> usize {
    pending().lock().unwrap().len()
}

pub fn set_snapshot_dir(value: Option<PathBuf>) {
    *SNAPSHOT_DIR
        .get_or_init(|| Mutex::new(None))
        .lock()
        .unwrap() = value;
}

pub fn snapshot_dir() -> Option<PathBuf> {
    SNAPSHOT_DIR
        .get_or_init(|| Mutex::new(None))
        .lock()
        .unwrap()
        .clone()
}

fn extra_safe(extra: &str) -> String {
    let cleaned: String = extra
        .chars()
        .map(|ch| {
            if matches!(ch, '\t' | '\n' | '\r') {
                ' '
            } else {
                ch
            }
        })
        .collect();
    if cleaned.is_empty() {
        "-".to_string()
    } else {
        cleaned
    }
}

pub fn snapshots_sorted() -> Vec<PathBuf> {
    let root = backup_root();
    if !is_dir_nolink(root) {
        return Vec::new();
    }
    let mut result = Vec::new();
    for entry in sorted_entries(root) {
        if !is_dir_nolink(&entry) {
            continue;
        }
        let manifest = entry.join("manifest.tsv");
        if is_file_nolink(&manifest) && crate::fsutil::is_readable(&manifest) {
            result.push(entry);
        }
    }
    result.sort_by(|a, b| {
        a.file_name()
            .unwrap_or_default()
            .as_encoded_bytes()
            .cmp(b.file_name().unwrap_or_default().as_encoded_bytes())
    });
    result
}

pub fn latest_normal() -> Option<PathBuf> {
    let mut latest = None;
    for dir in snapshots_sorted() {
        let base = dir
            .file_name()
            .unwrap_or_default()
            .to_string_lossy()
            .into_owned();
        if base.ends_with("-pre-restore") {
            continue;
        }
        if let Some(index) = base.rfind("-pre-restore-") {
            let suffix = &base[index + "-pre-restore-".len()..];
            if !suffix.is_empty() && suffix.bytes().all(|byte| byte.is_ascii_digit()) {
                continue;
            }
        }
        latest = Some(dir);
    }
    latest
}

pub fn next_snapshot_path(suffix: &str) -> PathBuf {
    let stamp = timestamp();
    let base = backup_root().join(format!("{stamp}{suffix}"));
    let mut candidate = base.clone();
    let mut n = 1;
    while lexists(&candidate) {
        candidate = PathBuf::from(format!("{}-{n}", base.display()));
        n += 1;
    }
    candidate
}

pub fn snapshot_cleanup_empty(snap: &Path) -> bool {
    let root = backup_root();
    if !snap.starts_with(root) || snap == root || snap.parent() != Some(root) {
        return false;
    }
    if !is_dir_nolink(snap) {
        return false;
    }
    remove_empty_dirs_recursive(snap);
    let manifest = snap.join("manifest.tsv");
    for entry in sorted_entries(snap) {
        if entry == manifest {
            continue;
        }
        return false;
    }
    if lexists(&manifest) && fs::remove_file(&manifest).is_err() {
        return false;
    }
    fs::remove_dir(snap).is_ok()
}

fn remove_empty_dirs_recursive(dir: &Path) {
    for entry in sorted_entries(dir) {
        if is_dir_nolink(&entry) {
            remove_empty_dirs_recursive(&entry);
            let _ = fs::remove_dir(&entry);
        }
    }
}

pub fn write_pending_manifest(snap: &Path) -> bool {
    let root = backup_root();
    if !snap.starts_with(root) || snap == root || snap.parent() != Some(root) {
        return false;
    }
    let entries = pending_entries();
    for entry in &entries {
        if !crate::paths::validate_rel_path(&entry.rel) {
            return false;
        }
        if !matches!(entry.kind.as_str(), "file" | "dir" | "symlink") {
            return false;
        }
    }
    if fs::create_dir_all(snap).is_err() {
        return false;
    }
    let mut content = String::new();
    for entry in &entries {
        content.push_str(&entry.kind);
        content.push('\t');
        content.push_str(&entry.rel);
        content.push('\t');
        content.push_str(&extra_safe(&entry.extra));
        content.push('\n');
    }
    if crate::fsutil::atomic_write(&snap.join("manifest.tsv"), content.as_bytes(), 0o644).is_err() {
        return false;
    }
    true
}

pub fn move_pending_entries_back(snap: &Path, limit: usize) -> bool {
    let entries = pending_entries();
    for entry in entries.iter().take(limit).rev() {
        if !crate::paths::validate_rel_path(&entry.rel) {
            return false;
        }
        let source = snap.join(&entry.rel);
        let dest = crate::paths::home().join(&entry.rel);
        if lexists(&source) {
            let parent = dest.parent().unwrap_or(Path::new("/"));
            if fs::create_dir_all(parent).is_err() {
                return false;
            }
            if lexists(&dest) || fs::rename(&source, &dest).is_err() {
                return false;
            }
        }
    }
    true
}

pub fn move_pending_entries(snap: &Path) -> bool {
    let entries = pending_entries();
    let mut moved = 0usize;
    for (index, entry) in entries.iter().enumerate() {
        let source = crate::paths::home().join(&entry.rel);
        let dest = snap.join(&entry.rel);
        let parent = dest.parent().unwrap_or(Path::new("/"));
        if !crate::paths::validate_rel_path(&entry.rel)
            || fs::create_dir_all(parent).is_err()
            || !lexists(&source)
            || lexists(&dest)
            || fs::rename(&source, &dest).is_err()
        {
            if !move_pending_entries_back(snap, moved) {
                crate::output::err(
                    "Could not move every conflicting entry; changes were reversed.",
                );
            }
            return false;
        }
        moved = index + 1;
    }
    true
}

pub fn backup_pending_conflicts() -> Option<PathBuf> {
    let snap = next_snapshot_path("");
    if !write_pending_manifest(&snap) {
        let _ = snapshot_cleanup_empty(&snap);
        return None;
    }
    if !move_pending_entries(&snap) {
        if snapshot_cleanup_empty(&snap) {
            err("Could not move every conflicting entry; changes were reversed.");
        } else {
            err(&format!(
                "Could not move every conflicting entry. Snapshot kept at {}",
                snap.display()
            ));
        }
        return None;
    }
    Some(snap)
}

pub fn prune_backups(keep: usize, protected: &[PathBuf]) -> bool {
    if keep == 0 {
        err(&format!(
            "Backup retention must be a positive integer: {keep}"
        ));
        return false;
    }
    let snaps = snapshots_sorted();
    if snaps.len() <= keep {
        return true;
    }
    let cutoff = snaps.len() - keep;
    for snap in snaps.iter().take(cutoff) {
        if protected.iter().any(|item| item == snap) {
            continue;
        }
        let root = backup_root();
        if !snap.starts_with(root) || snap == root {
            continue;
        }
        if !is_dir_nolink(snap) || !is_file_nolink(&snap.join("manifest.tsv")) {
            continue;
        }
        if dry_run() {
            info(&format!(
                "[dry-run] prune backup snapshot {}",
                snap.display()
            ));
        } else if remove_path(snap).is_err() {
            err(&format!(
                "Could not prune backup snapshot: {}",
                snap.display()
            ));
            return false;
        } else {
            info(&format!("Pruned backup snapshot: {}", snap.display()));
        }
    }
    true
}

pub fn prune_command(keep_arg: Option<&str>) -> bool {
    let keep = keep_arg.unwrap_or("").to_string();
    let keep = if keep.is_empty() {
        retention().to_string()
    } else {
        keep
    };
    if keep_arg.is_some() && !crate::paths::valid_retention(&keep) {
        err(&format!(
            "Backup retention must be a positive integer: {keep}"
        ));
        return false;
    }
    crate::output::section("Prune Backups");
    info(&format!("Retention: latest {keep} snapshot(s)."));
    let count: usize = keep.parse().unwrap_or(10);
    if !prune_backups(count, &[]) {
        return false;
    }
    crate::output::ok("Backup rotation complete.");
    true
}

pub fn warn_if_rotate_failed(ok: bool) {
    if !ok {
        warn("Could not rotate old backup snapshots.");
    }
}
