use crate::backup::{
    move_pending_entries, move_pending_entries_back, next_snapshot_path, pending_add,
    pending_contains, pending_count, pending_reset, prune_backups, snapshot_cleanup_empty,
    write_pending_manifest,
};
use crate::fsutil::{
    copy_tree, is_dir_nolink, is_file_nolink, is_writable, lexists, remove_path, symlink_target,
};
use crate::managed::{
    check_target_writability, managed_paths, managed_state_clear, print_conflict_summary,
    prune_empty_dirs,
};
use crate::output::{die, err, info, ok, section, warn};
use crate::paths::{
    backup_root, check_xdg_config_home, dry_run, home, retention, valid_name_token,
    validate_rel_path,
};
use std::fs;
use std::path::{Path, PathBuf};

#[derive(Debug, Clone)]
pub struct RestoreEntry {
    pub kind: String,
    pub rel: String,
    pub extra: String,
}

fn snapshot_entry_matches_kind(snap: &Path, rel: &str, kind: &str) -> bool {
    let parts: Vec<&str> = rel.split('/').collect();
    let mut prefix = String::new();
    for (index, segment) in parts.iter().enumerate() {
        if index > 0 {
            prefix.push('/');
        }
        prefix.push_str(segment);
        if prefix == rel {
            break;
        }
        if !is_dir_nolink(&snap.join(&prefix)) {
            return false;
        }
    }
    let path = snap.join(rel);
    match kind {
        "file" => is_file_nolink(&path),
        "dir" => is_dir_nolink(&path),
        "symlink" => symlink_target(&path).is_some(),
        _ => false,
    }
}

pub fn load_restore_snapshot(snap: &Path) -> Vec<RestoreEntry> {
    let manifest = snap.join("manifest.tsv");
    let metadata = fs::symlink_metadata(&manifest);
    let valid = metadata
        .map(|meta| meta.file_type().is_file() && crate::fsutil::is_readable(&manifest))
        .unwrap_or(false);
    if !valid {
        die(&format!(
            "Snapshot manifest is missing or unsafe: {}",
            manifest.display()
        ));
    }
    let content =
        fs::read_to_string(&manifest).unwrap_or_else(|_| die("Could not read snapshot manifest."));
    let mut entries: Vec<RestoreEntry> = Vec::new();
    for raw in content.lines() {
        let line = raw.trim_end_matches('\r');
        if line.matches('\t').count() != 2 {
            die(&format!(
                "Malformed entry in manifest (expected 3 tab-separated fields): {line}"
            ));
        }
        let mut fields = line.split('\t');
        let kind = fields.next().unwrap_or("");
        let rel = fields.next().unwrap_or("");
        let extra = fields.next().unwrap_or("");
        if kind.is_empty() || rel.is_empty() || extra.is_empty() {
            die(&format!("Empty field in manifest entry: {line}"));
        }
        match kind {
            "file" | "dir" => {
                if extra != "-" {
                    die(&format!(
                        "Invalid extra field for {kind} manifest entry: {line}"
                    ));
                }
            }
            "symlink" => {
                if extra.chars().any(|ch| ch.is_control()) {
                    die(&format!("Invalid symlink target in manifest entry: {rel}"));
                }
            }
            _ => die(&format!("Invalid entry type in manifest: {kind}")),
        }
        if !validate_rel_path(rel) {
            die(&format!("Invalid path in manifest: {rel}"));
        }
        if entries.iter().any(|item| item.rel == rel) {
            die(&format!("Duplicate path in manifest: {rel}"));
        }
        if !snapshot_entry_matches_kind(snap, rel, kind) {
            die(&format!(
                "Snapshot entry does not match its manifest type: {}/{} ({} )",
                snap.display(),
                rel,
                kind
            ));
        }
        entries.push(RestoreEntry {
            kind: kind.to_string(),
            rel: rel.to_string(),
            extra: extra.to_string(),
        });
    }
    if entries.is_empty() {
        die(&format!(
            "Snapshot manifest is empty: {}",
            manifest.display()
        ));
    }
    entries
}

pub fn resolve_snapshot(requested: Option<&str>) -> PathBuf {
    if let Some(requested) = requested.filter(|value| !value.is_empty()) {
        let candidate = if requested.contains('/') {
            PathBuf::from(requested)
        } else {
            if !valid_name_token(requested) {
                die(&format!("Invalid backup snapshot name: {requested}"));
            }
            backup_root().join(requested)
        };
        if !is_dir_nolink(backup_root()) {
            die(&format!("Backup snapshot not found: {requested}"));
        }
        let root_real = fs::canonicalize(backup_root())
            .unwrap_or_else(|_| die(&format!("Cannot resolve {}", backup_root().display())));
        let candidate_real = match fs::canonicalize(&candidate) {
            Ok(path) => path,
            Err(_) => {
                let parent = candidate
                    .parent()
                    .and_then(|value| fs::canonicalize(value).ok());
                match (parent, candidate.file_name()) {
                    (Some(parent), Some(name)) => parent.join(name),
                    _ => die(&format!("Backup snapshot not found: {requested}")),
                }
            }
        };
        let rel = match candidate_real.strip_prefix(&root_real) {
            Ok(value) => value.to_string_lossy().into_owned(),
            Err(_) => String::new(),
        };
        if rel.is_empty()
            || rel.contains('/')
            || symlink_target(&candidate).is_some()
            || !is_dir_nolink(&candidate)
            || !is_file_nolink(&candidate.join("manifest.tsv"))
        {
            die(&format!(
                "Backup snapshot must be a snapshot directory inside {}: {requested}",
                backup_root().display()
            ));
        }
        return backup_root().join(rel);
    }
    if let Some(latest) = crate::backup::latest_normal() {
        return latest;
    }
    die(&format!(
        "No backup snapshots found in {}.",
        backup_root().display()
    ));
}

fn restore_config_targets_valid() {
    if !is_writable(home()) {
        die(&format!(
            "{} is not writable. Fix permissions and rerun restore.",
            home().display()
        ));
    }
    for rel in [".config", ".local"] {
        let path = home().join(rel);
        let bad = symlink_target(&path).is_some()
            || (lexists(&path) && !is_dir_nolink(&path))
            || (is_dir_nolink(&path) && !is_writable(&path));
        if bad {
            die(&format!(
                "{} must be a writable real directory. Fix it before restoring.",
                path.display()
            ));
        }
    }
}

fn scan_restore_displacements(entries: &[RestoreEntry]) {
    pending_reset();
    for entry in entries {
        let rel = &entry.rel;
        let target = home().join(rel);
        let mut skip_leaf = false;
        if let Some(parent) = rel.rsplit_once('/').map(|(value, _)| value) {
            let mut prefix = String::new();
            for segment in parent.split('/') {
                if !prefix.is_empty() {
                    prefix.push('/');
                }
                prefix.push_str(segment);
                let ancestor = home().join(&prefix);
                if prefix == ".config" || prefix == ".local" {
                    if symlink_target(&ancestor).is_some()
                        || (lexists(&ancestor) && !is_dir_nolink(&ancestor))
                    {
                        die(&format!(
                            "{} is not a real directory. Fix it before restoring.",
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
            pending_add(rel, "file", "-");
        }
    }
}

pub fn restore_dotfiles(requested: Option<&str>) -> bool {
    section("Restore");
    check_xdg_config_home();
    let _ = managed_paths();
    let snap = resolve_snapshot(requested);
    let entries = load_restore_snapshot(&snap);
    info(&format!("Snapshot: {}", snap.display()));

    if dry_run() {
        for entry in &entries {
            let target = home().join(&entry.rel);
            if lexists(&target) {
                info(&format!(
                    "[dry-run] back up current {}, then restore snapshot/{}",
                    target.display(),
                    entry.rel
                ));
            } else {
                info(&format!(
                    "[dry-run] restore snapshot/{} -> {}",
                    entry.rel,
                    target.display()
                ));
            }
        }
        return true;
    }

    restore_config_targets_valid();
    scan_restore_displacements(&entries);
    check_target_writability();

    let mut pre_snap: Option<PathBuf> = None;
    if pending_count() > 0 {
        info("Current files at restore targets will be preserved:");
        print_conflict_summary();
        let snap_path = next_snapshot_path("-pre-restore");
        if !write_pending_manifest(&snap_path) {
            let _ = fs::remove_file(snap_path.join("manifest.tsv"));
            let _ = fs::remove_dir(&snap_path);
            die("Could not write the pre-restore manifest.");
        }
        if !move_pending_entries(&snap_path) {
            die(&format!(
                "Could not move current files into the pre-restore backup. Snapshot kept at {}",
                snap_path.display()
            ));
        }
        ok(&format!(
            "Current files backed up to {}",
            snap_path.display()
        ));
        pre_snap = Some(snap_path);
    }

    let mut copied = 0usize;
    for entry in &entries {
        let source = snap.join(&entry.rel);
        let dest = home().join(&entry.rel);
        if let Some(parent) = dest.parent() {
            if fs::create_dir_all(parent).is_err() {
                break;
            }
        }
        if copy_tree(&source, &dest).is_err() {
            break;
        }
        copied += 1;
    }

    if copied != entries.len() {
        err(&format!(
            "Restore failed after {copied} of {} entries. Rolling back.",
            entries.len()
        ));
        for index in (0..copied).rev() {
            let target = home().join(&entries[index].rel);
            let _ = remove_path(&target);
        }
        prune_empty_dirs();
        if let Some(pre) = pre_snap.as_ref() {
            if move_pending_entries_back(pre, pending_count()) {
                if snapshot_cleanup_empty(pre) {
                    info("Current files restored from pre-restore backup.");
                } else {
                    err(&format!(
                        "Current files restored. Pre-restore backup kept at {}",
                        pre.display()
                    ));
                }
            } else {
                err(&format!(
                    "Could not restore current files. Pre-restore backup kept at {}",
                    pre.display()
                ));
            }
        }
        return false;
    }

    managed_state_clear();
    ok(&format!(
        "Restored {} entry/entries from {}",
        entries.len(),
        snap.display()
    ));
    if let Some(pre) = pre_snap.as_ref() {
        info(&format!(
            "Previous files at those paths are kept at {}",
            pre.display()
        ));
    }
    let mut protected = vec![snap];
    if let Some(pre) = pre_snap {
        protected.push(pre);
    }
    if !prune_backups(retention() as usize, &protected) {
        warn("Could not rotate old backup snapshots.");
    }
    true
}
