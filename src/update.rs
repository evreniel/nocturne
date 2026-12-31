use crate::output::{die, info, ok, section};
use crate::paths::{dry_run, root};
use crate::process::{capture_stdout, command_exists, current_uid, run_inherit};
use crate::profiles::profile_read;

pub fn update_command() {
    if current_uid() == 0 {
        die("Do not run update as root. Run it as your user.");
    }
    if !command_exists("git") {
        die("git is required for ./install.sh update.");
    }
    let root_path = root();
    let root_str = root_path.to_string_lossy().into_owned();
    if capture_stdout(
        "git",
        &["-C", &root_str, "rev-parse", "--is-inside-work-tree"],
    )
    .is_none()
    {
        die(&format!(
            "{root_str} is not a git checkout; update from your package source instead."
        ));
    }
    section("Update");
    let Some(dirty) = capture_stdout("git", &["-C", &root_str, "status", "--porcelain"]) else {
        die(&format!("Could not read repository status for {root_str}."));
    };
    if !dirty.is_empty() {
        die("Repository has uncommitted changes. Commit, stash, or remove them before update.");
    }
    info(&format!("Checking {root_str} for fast-forward updates."));
    if dry_run() {
        info(&format!("[dry-run] git -C {root_str} pull --ff-only"));
        info("[dry-run] reapply dotfiles, wrapper, and theme with --skip-packages");
        return;
    }
    if !run_inherit("git", &["-C", &root_str, "pull", "--ff-only"]) {
        die("git pull --ff-only failed. Nothing was reapplied.");
    }
    ok("Repository updated.");
    let mut args: Vec<String> = vec!["--skip-packages".into()];
    if profile_read("default").is_ok() {
        args.push("--profile".into());
        args.push("default".into());
    }
    info("Reapplying configuration without package changes.");
    let Ok(exe) = std::env::current_exe() else {
        die("Could not locate the running nocturne binary.");
    };
    let exe_str = exe.to_string_lossy().into_owned();
    if !run_inherit(&exe_str, &args) {
        std::process::exit(1);
    }
}
