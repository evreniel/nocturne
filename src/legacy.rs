use crate::fsutil::{
    create_temp_file, first_line, is_file_nolink, remove_path, resolve_path, sorted_entries,
    symlink_target,
};
use crate::output::{err, info};
use crate::paths::{dry_run, home, root, state_dir, valid_name_token, validate_rel_path};
use std::fs;
use std::path::{Path, PathBuf};

const RETIRED_COMPONENTS: [&str; 6] = ["alacritty", "ghostty", "foot", "wezterm", "bash", "zsh"];
const RETIRED_THEME_FILES: [&str; 4] = [
    "alacritty.toml",
    "ghostty-colors",
    "foot-colors.ini",
    "wezterm-colors.lua",
];

const PATH_BLOCK_START: &str = "# >>> nocturne path >>>";
const PATH_BLOCK_END: &str = "# <<< nocturne path <<<";
const SOURCE_BLOCK_START: &str = "# >>> nocturne source >>>";
const SOURCE_BLOCK_END: &str = "# <<< nocturne source <<<";

fn legacy_paths_match(link: &Path, component: &str, rel: &str) -> bool {
    let actual = resolve_path(link);
    let first = resolve_path(&root().join("stow").join(component).join(rel));
    let second = resolve_path(&root().join(component).join(rel));
    actual == first || actual == second
}

fn legacy_remove_link(path: &Path, component: &str, rel: &str) -> bool {
    if symlink_target(path).is_none() {
        return false;
    }
    if !legacy_paths_match(path, component, rel) {
        return false;
    }
    if dry_run() {
        info(&format!(
            "[dry-run] remove legacy Nocturne link: {}",
            path.display()
        ));
    } else if fs::remove_file(path).is_err() {
        return false;
    } else {
        info(&format!("Removed legacy Nocturne link: {}", path.display()));
    }
    true
}

fn legacy_remove_owned_link(path: &Path, expected: &Path) -> bool {
    if symlink_target(path).is_none() {
        return true;
    }
    let actual = resolve_path(path);
    let wanted = resolve_path(expected);
    if actual != wanted {
        return true;
    }
    if dry_run() {
        info(&format!(
            "[dry-run] remove legacy Nocturne link: {}",
            path.display()
        ));
    } else if fs::remove_file(path).is_err() {
        return false;
    } else {
        info(&format!("Removed legacy Nocturne link: {}", path.display()));
    }
    true
}

fn legacy_remove_cli() -> bool {
    let target = home().join(".local/bin/nocturne");
    legacy_remove_owned_link(&target, &root().join("bin/nocturne"))
        && legacy_remove_owned_link(&target, &root().join("cli/bin/nocturne"))
}

fn legacy_remove_retired_links() -> bool {
    let root_path = root();
    for cmd in ["alacritty", "ghostty", "foot", "wezterm"] {
        if !legacy_remove_owned_link(
            &home().join(format!(".local/bin/{cmd}")),
            &root_path.join("data/integration/wrapper.sh"),
        ) {
            return false;
        }
    }
    if !legacy_remove_owned_link(
        &home().join(".local/share/bash-completion/completions/nocturne"),
        &root_path.join("cli/completions/nocturne.bash"),
    ) {
        return false;
    }
    legacy_remove_owned_link(
        &home().join(".local/share/zsh/site-functions/_nocturne"),
        &root_path.join("cli/completions/_nocturne"),
    )
}

fn collect_dirs_depth_first(dir: &Path, out: &mut Vec<PathBuf>) {
    for entry in sorted_entries(dir) {
        if crate::fsutil::is_dir_nolink(&entry) {
            collect_dirs_depth_first(&entry, out);
        }
    }
    out.push(dir.to_path_buf());
}

fn legacy_prune_empty_tree(dir: &Path) {
    if !crate::fsutil::is_dir_nolink(dir) || dry_run() {
        return;
    }
    let mut dirs = Vec::new();
    collect_dirs_depth_first(dir, &mut dirs);
    for dir in dirs {
        let _ = fs::remove_dir(&dir);
    }
}

fn collect_symlinks(dir: &Path, out: &mut Vec<PathBuf>) {
    for entry in sorted_entries(dir) {
        if symlink_target(&entry).is_some() {
            out.push(entry);
        } else if crate::fsutil::is_dir_nolink(&entry) {
            collect_symlinks(&entry, out);
        }
    }
}

fn legacy_clean_retired_trees() {
    for comp in RETIRED_COMPONENTS {
        let dir = home().join(format!(".config/nocturne/{comp}"));
        if symlink_target(&dir).is_some() {
            let _ = legacy_remove_link(&dir, comp, &format!(".config/nocturne/{comp}"));
            continue;
        }
        if !crate::fsutil::is_dir_nolink(&dir) {
            continue;
        }
        let mut links = Vec::new();
        collect_symlinks(&dir, &mut links);
        for link in links {
            let rel = link
                .strip_prefix(home())
                .unwrap_or(&link)
                .to_string_lossy()
                .into_owned();
            let _ = legacy_remove_link(&link, comp, &rel);
        }
        legacy_prune_empty_tree(&dir);
    }
}

fn legacy_clean_retired_theme_files() -> bool {
    let dir = home().join(".local/state/nocturne/theme");
    if !crate::fsutil::is_dir_nolink(&dir) {
        return true;
    }
    for file in RETIRED_THEME_FILES {
        let target = dir.join(file);
        if !is_file_nolink(&target) {
            continue;
        }
        let header = first_line(&target).unwrap_or_default();
        if !header.contains("Generated by Nocturne theme:") {
            continue;
        }
        if dry_run() {
            info(&format!(
                "[dry-run] remove retired theme file: {}",
                target.display()
            ));
        } else if fs::remove_file(&target).is_err() {
            return false;
        } else {
            info(&format!("Removed retired theme file: {}", target.display()));
        }
    }
    true
}

pub fn legacy_migrate() -> bool {
    let file = root().join("data/integration/legacy.tsv");
    let Ok(content) = fs::read_to_string(&file) else {
        // shell: [[ -r $file ]] || return 0
        if !file.exists() {
            legacy_clean_retired_trees();
            let _ = legacy_remove_cli();
            let _ = legacy_remove_retired_links();
            let _ = legacy_clean_retired_theme_files();
            return legacy_shell_blocks_remove_all();
        }
        return false;
    };
    let mut entries: Vec<(String, String)> = Vec::new();
    for raw in content.lines() {
        let line = raw.trim_end_matches('\r');
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        if line.matches('\t').count() != 1 {
            err(&format!("Malformed legacy map row: {line}"));
            return false;
        }
        let mut fields = line.split('\t');
        let component = fields.next().unwrap_or("");
        let rel = fields.next().unwrap_or("");
        if !valid_name_token(component) || !validate_rel_path(rel) {
            err(&format!("Invalid legacy map entry: {component} {rel}"));
            return false;
        }
        entries.push((component.to_string(), rel.to_string()));
    }
    for (component, rel) in &entries {
        let mut removed = false;
        if let Some((parent, _)) = rel.rsplit_once('/') {
            if parent.starts_with(".config/") {
                if legacy_remove_link(&home().join(".config"), component, ".config") {
                    continue;
                }
                let parts: Vec<&str> = parent.split('/').collect();
                let mut prefix = String::from(".config");
                for part in parts.iter().skip(1) {
                    prefix.push('/');
                    prefix.push_str(part);
                    if legacy_remove_link(&home().join(&prefix), component, &prefix) {
                        removed = true;
                        break;
                    }
                }
            }
        }
        if removed {
            continue;
        }
        let _ = legacy_remove_link(&home().join(rel), component, rel);
    }
    legacy_clean_retired_trees();
    if !legacy_remove_cli() || !legacy_remove_retired_links() || !legacy_clean_retired_theme_files()
    {
        return false;
    }
    legacy_shell_blocks_remove_all()
}

fn stage_apply(target: &Path, block: &str, start: &str, end: &str) -> Result<PathBuf, String> {
    let parent = target.parent().unwrap_or(Path::new("."));
    let prefix = format!(
        ".{}.nocturne.",
        target
            .file_name()
            .map(|name| name.to_string_lossy().into_owned())
            .unwrap_or_default()
    );
    let (temp, file) = create_temp_file(parent, &prefix)
        .map_err(|_| "Could not create temporary rc file.".to_string())?;
    drop(file);
    let mut out = String::new();
    let mut skip = false;
    let mut found = false;
    if is_file_nolink(target) {
        let content = fs::read(target).map_err(|_| "Could not read rc file.".to_string())?;
        let mut lines: Vec<String> = content
            .split(|byte| *byte == b'\n')
            .map(|part| String::from_utf8_lossy(part).into_owned())
            .collect();
        if content.ends_with(b"\n") {
            lines.pop();
        }
        if content.is_empty() {
            lines.clear();
        }
        for line in lines {
            if line == start {
                if skip {
                    let _ = fs::remove_file(&temp);
                    return Err(format!(
                        "Incomplete Nocturne block markers in {}.",
                        target.display()
                    ));
                }
                out.push_str(block);
                out.push('\n');
                skip = true;
                found = true;
                continue;
            }
            if skip {
                if line == end {
                    skip = false;
                }
                continue;
            }
            if line == end {
                let _ = fs::remove_file(&temp);
                return Err(format!(
                    "Unexpected Nocturne block end marker in {}.",
                    target.display()
                ));
            }
            out.push_str(&line);
            out.push('\n');
        }
        if skip {
            let _ = fs::remove_file(&temp);
            return Err(format!(
                "Incomplete Nocturne block markers in {}.",
                target.display()
            ));
        }
        if !found {
            out.push_str(block);
            out.push('\n');
        }
    } else {
        out.push_str(block);
        out.push('\n');
    }
    if fs::write(&temp, out).is_err() {
        let _ = fs::remove_file(&temp);
        return Err("Could not write staged rc file.".to_string());
    }
    Ok(temp)
}

fn stage_remove(target: &Path, start: &str, end: &str) -> Result<Option<PathBuf>, String> {
    let parent = target.parent().unwrap_or(Path::new("."));
    let prefix = format!(
        ".{}.nocturne.",
        target
            .file_name()
            .map(|name| name.to_string_lossy().into_owned())
            .unwrap_or_default()
    );
    let (temp, file) = create_temp_file(parent, &prefix)
        .map_err(|_| "Could not create temporary rc file.".to_string())?;
    drop(file);
    let content = fs::read(target).map_err(|_| "Could not read rc file.".to_string())?;
    let mut lines: Vec<String> = content
        .split(|byte| *byte == b'\n')
        .map(|part| String::from_utf8_lossy(part).into_owned())
        .collect();
    if content.ends_with(b"\n") {
        lines.pop();
    }
    if content.is_empty() {
        lines.clear();
    }
    let mut out = String::new();
    let mut skip = false;
    let mut found = false;
    for line in lines {
        if line == start {
            if skip {
                let _ = fs::remove_file(&temp);
                return Err(format!(
                    "Incomplete Nocturne block markers in {}.",
                    target.display()
                ));
            }
            skip = true;
            found = true;
            continue;
        }
        if line == end {
            if !skip {
                let _ = fs::remove_file(&temp);
                return Err(format!(
                    "Unexpected Nocturne block end marker in {}.",
                    target.display()
                ));
            }
            skip = false;
            continue;
        }
        if skip {
            continue;
        }
        out.push_str(&line);
        out.push('\n');
    }
    if skip {
        let _ = fs::remove_file(&temp);
        return Err(format!(
            "Incomplete Nocturne block markers in {}.",
            target.display()
        ));
    }
    if !found {
        let _ = fs::remove_file(&temp);
        return Ok(None);
    }
    if fs::write(&temp, out).is_err() {
        let _ = fs::remove_file(&temp);
        return Err("Could not write staged rc file.".to_string());
    }
    Ok(Some(temp))
}

pub fn rc_block_stage_apply(
    target: &Path,
    block: &str,
    start: &str,
    end: &str,
) -> Result<PathBuf, String> {
    stage_apply(target, block, start, end)
}

pub fn rc_block_stage_remove(
    target: &Path,
    start: &str,
    end: &str,
) -> Result<Option<PathBuf>, String> {
    stage_remove(target, start, end)
}

struct BlockState {
    targets: Vec<PathBuf>,
    created: Vec<PathBuf>,
}

fn block_collect(state_file: &Path, kind: &str) -> Result<BlockState, ()> {
    let label = kind.to_lowercase();
    let mut targets: Vec<PathBuf> = Vec::new();
    let mut created: Vec<PathBuf> = Vec::new();
    if let Ok(content) = fs::read_to_string(state_file) {
        for raw in content.lines() {
            let line = raw.trim_end_matches('\r');
            if line.is_empty() {
                continue;
            }
            let mut fields = line.splitn(3, '\t');
            let rel = fields.next().unwrap_or("");
            let created_flag = fields.next().unwrap_or("");
            if rel.is_empty() {
                continue;
            }
            if !validate_rel_path(rel) {
                err(&format!("Invalid path in {label} block state: {rel}"));
                return Err(());
            }
            if kind == "PATH" {
                if !matches!(
                    rel,
                    ".bashrc" | ".zshrc" | ".config/fish/conf.d/nocturne-path.fish"
                ) {
                    err(&format!("Unexpected target in PATH block state: {rel}"));
                    return Err(());
                }
            } else if !matches!(rel, ".bashrc" | ".zshrc") {
                err(&format!("Unexpected target in {label} block state: {rel}"));
                return Err(());
            }
            let target = home().join(rel);
            if !targets.contains(&target) {
                targets.push(target.clone());
            }
            if created_flag == "1" && !created.contains(&target) {
                created.push(target);
            }
        }
    }
    let mut defaults = vec![".bashrc", ".zshrc"];
    if kind == "PATH" {
        defaults.push(".config/fish/conf.d/nocturne-path.fish");
    }
    for rel in defaults {
        let target = home().join(rel);
        if !targets.contains(&target) {
            targets.push(target);
        }
    }
    Ok(BlockState { targets, created })
}

fn has_non_space(content: &[u8]) -> bool {
    content.iter().any(|byte| !byte.is_ascii_whitespace())
}

fn block_remove_file(target: &Path, start: &str, end: &str, created_targets: &[PathBuf]) -> bool {
    if !is_file_nolink(target) {
        return true;
    }
    let Ok(content) = fs::read(target) else {
        return true;
    };
    let has_marker = content
        .split(|byte| *byte == b'\n')
        .any(|line| line == start.as_bytes());
    if !has_marker {
        return true;
    }
    if dry_run() {
        info(&format!(
            "[dry-run] remove legacy shell block from {}",
            target.display()
        ));
        return true;
    }
    let temp = match stage_remove(target, start, end) {
        Ok(Some(temp)) => temp,
        Ok(None) => return true,
        Err(message) => {
            err(&message);
            return false;
        }
    };
    let empty = fs::read(&temp)
        .map(|bytes| !has_non_space(&bytes))
        .unwrap_or(false);
    let created = created_targets.iter().any(|item| item == target);
    let fish_path = target.ends_with(".config/fish/conf.d/nocturne-path.fish");
    if empty && (created || fish_path) {
        let _ = fs::remove_file(&temp);
        if fs::remove_file(target).is_err() {
            return false;
        }
    } else {
        if let Ok(mode) = crate::fsutil::file_mode(target) {
            let _ = crate::fsutil::chmod(&temp, mode);
        }
        if fs::rename(&temp, target).is_err() {
            let _ = fs::remove_file(&temp);
            return false;
        }
    }
    info(&format!(
        "Removed legacy shell block from {}",
        target.display()
    ));
    true
}

pub fn legacy_shell_blocks_remove_all() -> bool {
    let state_base = state_dir();
    let path_state = state_base.join("path-blocks.tsv");
    let source_state = state_base.join("source-blocks.tsv");
    let Ok(path_blocks) = block_collect(&path_state, "PATH") else {
        return false;
    };
    let Ok(source_blocks) = block_collect(&source_state, "SOURCE") else {
        return false;
    };
    let mut created = path_blocks.created.clone();
    created.extend(source_blocks.created.iter().cloned());
    for target in &path_blocks.targets {
        if !block_remove_file(target, PATH_BLOCK_START, PATH_BLOCK_END, &created) {
            return false;
        }
    }
    for target in &source_blocks.targets {
        if !block_remove_file(target, SOURCE_BLOCK_START, SOURCE_BLOCK_END, &created) {
            return false;
        }
    }
    if !dry_run() {
        let _ = fs::remove_file(&path_state);
        let _ = fs::remove_file(&source_state);
        let _ = remove_path(&state_base.join("shell-backups"));
        let _ = fs::remove_dir(home().join(".config/fish/conf.d"));
    }
    true
}
