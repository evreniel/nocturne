mod common;

use common::*;
use nocturne::paths;
use nocturne::profiles;
use std::fs;

#[test]
fn profiles_hardening() {
    let s = Sandbox::new();
    std::env::set_var("HOME", &s.home);
    std::env::set_var("XDG_STATE_HOME", s.path(".local/state"));
    std::env::set_var("NOCTURNE_ROOT", repo_root());
    paths::init_runtime(false, false, 10);

    let file = s.path(".config/nocturne/install.conf");
    s.write(&file, "[profile crlf]\r\nbackup_retention=5\r\n");
    assert_eq!(profiles::profile_read("crlf"), Ok(5), "valid CRLF profile");

    s.write(
        &file,
        "[profile p]\nbackup_retention=5\nbackup_retention=6\n",
    );
    assert_eq!(profiles::profile_read("p"), Err(2), "duplicate profile key");

    s.write(&file, "[profile p]\nunknown_key=1\n");
    assert_eq!(
        profiles::profile_read("p"),
        Err(2),
        "unsupported profile key"
    );

    s.write(&file, "[profile p]\nbackup_retention=0\n");
    assert_eq!(
        profiles::profile_read("p"),
        Err(2),
        "invalid profile retention"
    );

    s.write(
        &file,
        "[profile p]\nbackup_retention=5\n[profile p]\nbackup_retention=6\n",
    );
    assert_eq!(
        profiles::profile_read("p"),
        Err(2),
        "duplicate profile header"
    );

    s.write(&file, "[profile p]\nnot-a-pair\n");
    assert_eq!(
        profiles::profile_read("p"),
        Err(2),
        "malformed profile line"
    );

    s.write(&file, "[profile crlf]\r\nbackup_retention=5\r\n");
    paths::retention_set("5");
    assert!(
        profiles::profile_save("fresh"),
        "profile save should succeed"
    );
    let content = fs::read_to_string(&file).unwrap();
    assert!(
        !content.contains('\r'),
        "profile rewrite should strip CR characters"
    );
    assert_contains(&content, "[profile crlf]");
    assert_contains(&content, "[profile fresh]");
    assert_contains(&content, "backup_retention=5");
    assert!(
        !content.contains("packages="),
        "profile rewrite should drop legacy package fields"
    );
}
