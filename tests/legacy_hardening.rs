mod common;

use common::*;
use nocturne::legacy;
use nocturne::paths;
use std::os::unix::fs::symlink;

#[test]
fn legacy_map_validation() {
    let s = Sandbox::new();
    let root = s.path("legacy-root");
    let stow = root.join("stow/niri/.config/niri/config.kdl");
    s.write(&root.join("install.sh"), "#!/bin/sh\n");
    s.write(&stow, "fixture\n");
    s.write(
        &root.join("data/integration/legacy.tsv"),
        "niri\t.config/niri/config.kdl\nbad row\n",
    );
    let link = s.home.join(".config/niri/config.kdl");
    s.mkdir(link.parent().unwrap());
    symlink(&stow, &link).unwrap();

    std::env::set_var("HOME", &s.home);
    std::env::set_var("XDG_STATE_HOME", s.path(".local/state"));
    std::env::set_var("NOCTURNE_ROOT", &root);
    paths::init_runtime(false, false, 10);

    assert!(
        !legacy::legacy_migrate(),
        "legacy map should reject malformed rows"
    );
    assert_symlink(&link);

    s.write(
        &root.join("data/integration/legacy.tsv"),
        "niri\t.config/niri/config.kdl\n",
    );
    assert!(legacy::legacy_migrate(), "valid legacy map should migrate");
    assert_absent(&link);
}
