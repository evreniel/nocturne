mod common;

use common::*;
use nocturne::backup;
use nocturne::paths;
use std::fs;

#[test]
fn backup_failure_handling() {
    let s = Sandbox::new();
    std::env::set_var("HOME", &s.home);
    std::env::set_var("XDG_STATE_HOME", s.path(".local/state"));
    std::env::set_var("NOCTURNE_ROOT", repo_root());
    paths::init_runtime(false, false, 10);

    s.write_home(".config/one", "precious\n");
    backup::pending_reset();
    backup::pending_add(".config/one", "file", "");
    backup::pending_add(".config/missing", "file", "");
    assert!(
        backup::backup_pending_conflicts().is_none(),
        "backup should fail when a pending entry is missing"
    );
    assert_eq!(
        s.read_home(".config/one"),
        "precious\n",
        "existing file restored after reversed backup failure"
    );
    let backups = s.path(".local/state/nocturne/backups");
    let leftovers = fs::read_dir(&backups).map(|it| it.count()).unwrap_or(0);
    assert_eq!(leftovers, 0, "snapshot after reversed backup failure");

    backup::pending_reset();
    backup::pending_add(".config/one", "file", "");
    let snap = backups.join("test-snap");
    s.write(&snap.join(".config/one"), "preserved\n");
    s.write_home(".config/one", "occupied\n");
    assert!(
        !backup::move_pending_entries_back(&snap, 1),
        "reversal should fail when the destination is occupied"
    );
    assert_eq!(s.read_home(".config/one"), "occupied\n");
    assert_eq!(
        read_text(&snap.join(".config/one")),
        "preserved\n",
        "snapshot entry retained after failed reversal"
    );
    s.write(&snap.join("manifest.tsv"), "");
    assert!(
        !backup::snapshot_cleanup_empty(&snap),
        "snapshot with retained content should not be removed"
    );
    assert_file(&snap.join(".config/one"));
    fs::remove_dir_all(&snap).unwrap();

    for name in [
        "20260101-000001",
        "20260102-000001-pre-restore",
        "20260103-000001-pre-restore-1",
    ] {
        s.write(&backups.join(name).join("manifest.tsv"), "");
    }
    let latest = backup::latest_normal().expect("expected a normal snapshot");
    assert_eq!(
        latest,
        backups.join("20260101-000001"),
        "latest normal snapshot"
    );
}
