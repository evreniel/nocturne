mod common;

use common::*;
use nocturne::paths;
use nocturne::theme;
use std::os::unix::fs::symlink;

#[test]
fn theme_hardening() {
    let s = Sandbox::new();
    std::env::set_var("HOME", &s.home);
    std::env::set_var("XDG_STATE_HOME", s.path(".local/state"));
    std::env::set_var("NOCTURNE_ROOT", repo_root());
    paths::init_runtime(false, false, 10);

    assert!(
        !theme::write_state_files("nocturne-crimson", "dark", "light"),
        "theme write should reject mismatched resolved modes"
    );
    assert_absent(&s.path(".local/state/nocturne/theme"));

    let dup = s.path("dup.theme");
    s.write(&dup, "primary=#112233\nprimary=#445566\n");
    assert!(theme::load_tokens(&dup).is_none(), "duplicate theme tokens");

    let real = s.path("token-real");
    s.write(&real, "primary=#112233\n");
    let link = s.path("token-link");
    symlink(&real, &link).unwrap();
    assert!(theme::load_tokens(&link).is_none(), "symlinked token file");

    let state = s.path(".local/state/nocturne/theme/state");
    s.write(
        &state,
        "profile=nocturne-crimson\nprofile=nocturne-crimson\nmode=dark\n",
    );
    assert_eq!(theme::read_state().code, 2, "duplicate theme state keys");
}
