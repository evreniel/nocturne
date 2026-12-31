mod common;

use common::*;
use nocturne::legacy;
use std::fs;

const START: &str = "# >>> nocturne path >>>";
const END: &str = "# <<< nocturne path <<<";
const BLOCK: &str = "# >>> nocturne path >>>\nblock\n# <<< nocturne path <<<";

#[test]
fn rc_block_hardening() {
    let s = Sandbox::new();
    let work = s.path("blocks");
    s.mkdir(&work);

    let file = work.join("incomplete-apply");
    let original = "keep\n# >>> nocturne path >>>\nstale\n";
    s.write(&file, original);
    let err = legacy::rc_block_stage_apply(&file, BLOCK, START, END).unwrap_err();
    assert_eq!(
        err,
        format!("Incomplete Nocturne block markers in {}.", file.display())
    );
    assert_eq!(read_text(&file), original, "file after incomplete apply");

    let file = work.join("incomplete-remove");
    s.write(&file, original);
    let err = legacy::rc_block_stage_remove(&file, START, END).unwrap_err();
    assert_eq!(
        err,
        format!("Incomplete Nocturne block markers in {}.", file.display())
    );
    assert_eq!(read_text(&file), original, "file after incomplete remove");

    let file = work.join("unexpected-end");
    let original = "keep\n# <<< nocturne path <<<\n";
    s.write(&file, original);
    let err = legacy::rc_block_stage_apply(&file, BLOCK, START, END).unwrap_err();
    assert_eq!(
        err,
        format!(
            "Unexpected Nocturne block end marker in {}.",
            file.display()
        )
    );
    assert_eq!(read_text(&file), original, "file after unexpected end");

    let temps = fs::read_dir(&work)
        .unwrap()
        .filter_map(Result::ok)
        .filter(|entry| entry.file_name().to_string_lossy().contains(".nocturne."))
        .count();
    assert_eq!(temps, 0, "rc block temporary files");
}
