use crate::fsutil::{
    atomic_copy, atomic_write, copy_tree, create_temp_file, file_mode, is_dir_nolink,
    is_file_nolink, lexists, remove_path, resolve_path, sorted_entries, symlink_target, timestamp,
};
use crate::json::Json;
use crate::output::{err, info, ok, section};
use crate::paths::{dry_run, home, root, state_dir};
use crate::process::{command_exists, run_inherit, run_quiet, run_with_env};
use std::env;
use std::fs;
use std::path::{Path, PathBuf};

pub const SKILLS_SECURITY: [&str; 16] = [
    "audit-context-building",
    "differential-review",
    "c-review",
    "rust-review",
    "fp-check",
    "variant-analysis",
    "vulnerability-triage-brocards",
    "cvss-scoring",
    "sharp-edges",
    "supply-chain-risk-auditor",
    "semgrep",
    "semgrep-rule-creator",
    "semgrep-rule-variant-creator",
    "sarif-parsing",
    "codeql",
    "gh-cli",
];
pub const SKILLS_OBSIDIAN: [&str; 6] = [
    "obsidian-markdown",
    "obsidian-bases",
    "obsidian-cli",
    "json-canvas",
    "defuddle",
    "knap",
];
pub const SKILLS_DOCS: [&str; 5] = ["doc-coauthoring", "pdf", "docx", "xlsx", "skill-creator"];

pub fn skills_all() -> Vec<&'static str> {
    let mut all = Vec::new();
    all.extend(SKILLS_SECURITY);
    all.extend(SKILLS_OBSIDIAN);
    all.extend(SKILLS_DOCS);
    all
}

const CAVEMAN_SETTINGS: [(&str, &str); 12] = [
    ("think.mode", "compress"),
    ("think.core", "true"),
    ("think.toon", "true"),
    ("think.shrink", "true"),
    ("remember.mem", "true"),
    ("remember.offload", "auto"),
    ("remember.recall", "false"),
    ("execute.mcp", "auto"),
    ("execute.browse_tool", "false"),
    ("execute.browse_cli", "false"),
    ("execute.delegate", "false"),
    ("execute.proxy", "true"),
];

const PONYTAIL_PLUGIN: &str = "@dietrichgebert/ponytail";
const RTK_INSTALL_URL: &str =
    "https://raw.githubusercontent.com/rtk-ai/rtk/refs/heads/master/install.sh";

fn opencode_dir() -> PathBuf {
    home().join(".config/opencode")
}

fn opencode_config() -> PathBuf {
    opencode_dir().join("opencode.json")
}

fn caveman_dir() -> PathBuf {
    home().join(".caveman")
}

fn caveman_cli_dir() -> PathBuf {
    caveman_dir().join("cli")
}

fn caveman_bin() -> PathBuf {
    caveman_cli_dir().join("bin/caveman")
}

fn caveman_mcp() -> PathBuf {
    caveman_dir().join("bin/caveman-mcp")
}

fn caveman_config() -> PathBuf {
    caveman_dir().join("caveman.yaml")
}

fn caveman_cloud() -> PathBuf {
    caveman_dir().join("cloud.json")
}

fn rtk_bin() -> PathBuf {
    home().join(".local/bin/rtk")
}

fn rtk_config_dir() -> PathBuf {
    home().join(".config/rtk")
}

fn skills_dir() -> PathBuf {
    opencode_dir().join("skills")
}

fn compat_dirs() -> [PathBuf; 2] {
    [home().join(".agents/skills"), home().join(".claude/skills")]
}

fn skill_lock() -> PathBuf {
    let base = env::var("XDG_STATE_HOME")
        .ok()
        .filter(|value| !value.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| home().join(".local/state"));
    base.join("skills/.skill-lock.json")
}

fn harness_backup_dir() -> PathBuf {
    state_dir().join("harness-backups")
}

fn write_file_atomic(source: &Path, destination: &Path, mode: u32) -> bool {
    let Some(parent) = destination.parent() else {
        return false;
    };
    if fs::create_dir_all(parent).is_err() {
        return false;
    }
    atomic_copy(source, destination, Some(mode)).is_ok()
}

fn dir_has_entries(dir: &Path) -> bool {
    is_dir_nolink(dir) && !sorted_entries(dir).is_empty()
}

fn clear_dir_entries(dir: &Path) -> bool {
    if !lexists(dir) {
        return true;
    }
    if symlink_target(dir).is_some() || !is_dir_nolink(dir) {
        err(&format!(
            "Skill path is not a real directory: {}",
            dir.display()
        ));
        return false;
    }
    for entry in sorted_entries(dir) {
        if remove_path(&entry).is_err() {
            return false;
        }
    }
    true
}

fn prepare_opencode_config() -> bool {
    let config = opencode_config();
    if lexists(&config) {
        if symlink_target(&config).is_some() || !is_file_nolink(&config) {
            err(&format!(
                "OpenCode config path is not a regular file: {}",
                config.display()
            ));
            return false;
        }
        let content = fs::read_to_string(&config).unwrap_or_default();
        if Json::parse(&content).is_err() {
            err(&format!(
                "Existing OpenCode config is not valid JSON: {}",
                config.display()
            ));
            return false;
        }
    }
    if fs::create_dir_all(opencode_dir()).is_err()
        || fs::create_dir_all(harness_backup_dir()).is_err()
    {
        return false;
    }
    let backup = harness_backup_dir().join("opencode.json");
    if !lexists(&backup) {
        if is_file_nolink(&config) {
            if atomic_copy(&config, &backup, None).is_err() {
                err(&format!(
                    "Could not back up OpenCode config: {}",
                    config.display()
                ));
                return false;
            }
        } else if fs::write(&backup, "{}\n").is_err() {
            return false;
        }
    }
    if !lexists(&config) && atomic_write(&config, b"{}\n", 0o600).is_err() {
        err(&format!(
            "Could not create OpenCode config: {}",
            config.display()
        ));
        return false;
    }
    true
}

fn apply_opencode_config(content: &str) -> Result<String, String> {
    let mut json = Json::parse(content)?;
    if !matches!(json, Json::Object(_)) {
        return Err("OpenCode config root is not an object".into());
    }
    {
        let provider = json.ensure_object("provider");
        for (name, url) in [
            ("openai", "http://127.0.0.1:8787/w/opencode/openai/v1"),
            ("anthropic", "http://127.0.0.1:8787/w/opencode/anthropic/v1"),
            (
                "opencode-go",
                "http://127.0.0.1:8787/w/opencode/compat/opencode-go/v1",
            ),
        ] {
            let entry = provider.ensure_object(name);
            let options = entry.ensure_object("options");
            options.insert("baseURL", Json::String(url.to_string()));
        }
    }
    {
        let mcp = json.ensure_object("mcp");
        let mut caveman = Json::object();
        caveman.insert("type", Json::String("local".into()));
        caveman.insert(
            "command",
            Json::Array(vec![Json::String(
                caveman_mcp().to_string_lossy().into_owned(),
            )]),
        );
        caveman.insert("enabled", Json::Bool(true));
        mcp.insert("caveman", caveman);
    }
    {
        let existing = match json.get("plugins") {
            Some(Json::Array(items)) => items.clone(),
            _ => Vec::new(),
        };
        let mut plugins: Vec<String> = Vec::new();
        for item in existing {
            if let Json::String(value) = item {
                if !plugins.contains(&value) {
                    plugins.push(value);
                }
            }
        }
        if !plugins.iter().any(|item| item == PONYTAIL_PLUGIN) {
            plugins.push(PONYTAIL_PLUGIN.to_string());
        }
        plugins.sort();
        json.insert(
            "plugins",
            Json::Array(plugins.into_iter().map(Json::String).collect()),
        );
    }
    for key in ["rtk_instruction", "rtk_compress", "ponytail", "caveman"] {
        json.remove(key);
    }
    Ok(json.render_pretty())
}

fn verify_opencode_config(content: &str) -> bool {
    let Ok(json) = Json::parse(content) else {
        return false;
    };
    let base_ok = |name: &str, url: &str| {
        json.get("provider")
            .and_then(|value| value.get(name))
            .and_then(|value| value.get("options"))
            .and_then(|value| value.get("baseURL"))
            .and_then(Json::as_str)
            == Some(url)
    };
    if !base_ok("openai", "http://127.0.0.1:8787/w/opencode/openai/v1")
        || !base_ok("anthropic", "http://127.0.0.1:8787/w/opencode/anthropic/v1")
        || !base_ok(
            "opencode-go",
            "http://127.0.0.1:8787/w/opencode/compat/opencode-go/v1",
        )
    {
        return false;
    }
    let caveman_ok = json
        .get("mcp")
        .and_then(|value| value.get("caveman"))
        .and_then(|value| value.get("command"))
        .and_then(|value| match value {
            Json::Array(items) => items.first().and_then(Json::as_str),
            _ => None,
        })
        == Some(caveman_mcp().to_string_lossy().as_ref());
    if !caveman_ok {
        return false;
    }
    let plugin_ok = match json.get("plugins") {
        Some(Json::Array(items)) => items
            .iter()
            .any(|item| item.as_str() == Some(PONYTAIL_PLUGIN)),
        _ => false,
    };
    if !plugin_ok {
        return false;
    }
    ["rtk_instruction", "rtk_compress", "ponytail", "caveman"]
        .iter()
        .all(|key| json.get(key).is_none())
}

fn finalize_opencode_config() -> bool {
    let config = opencode_config();
    let content = fs::read_to_string(&config).unwrap_or_default();
    let rendered = match apply_opencode_config(&content) {
        Ok(value) => value,
        Err(_) => {
            err(&format!(
                "Could not update OpenCode config: {}",
                config.display()
            ));
            return false;
        }
    };
    let mode = file_mode(&config).unwrap_or(0o600);
    if atomic_write(&config, rendered.as_bytes(), mode).is_err() {
        err(&format!(
            "Could not replace OpenCode config: {}",
            config.display()
        ));
        return false;
    }
    let check = fs::read_to_string(&config).unwrap_or_default();
    if !verify_opencode_config(&check) {
        err(&format!(
            "OpenCode config verification failed: {}",
            config.display()
        ));
        return false;
    }
    true
}

fn caveman_write_yaml() -> bool {
    let source = root().join("data/harness/caveman.yaml");
    if !is_file_nolink(&source) {
        err(&format!(
            "Caveman config asset not found: {}",
            source.display()
        ));
        return false;
    }
    if !write_file_atomic(&source, &caveman_config(), 0o644) {
        err(&format!(
            "Could not write Caveman proxy config: {}",
            caveman_config().display()
        ));
        return false;
    }
    true
}

fn caveman_merge_cloud() -> bool {
    if fs::create_dir_all(caveman_dir()).is_err() {
        return false;
    }
    let cloud = caveman_cloud();
    let existing = is_file_nolink(&cloud);
    let mut json = if existing {
        let content = fs::read_to_string(&cloud).unwrap_or_default();
        match Json::parse(&content) {
            Ok(value) if matches!(value, Json::Object(_)) => value,
            _ => {
                err(&format!(
                    "Could not update Caveman config: {}",
                    cloud.display()
                ));
                return false;
            }
        }
    } else {
        Json::object()
    };
    {
        let modules = json.ensure_object("modules");
        for (name, value) in [
            ("output", true),
            ("input", true),
            ("waste-fixes", true),
            ("routing", false),
            ("scripts", false),
            ("browse", false),
        ] {
            modules.insert(name, Json::Bool(value));
        }
    }
    {
        let telemetry = json.ensure_object("telemetry");
        telemetry.insert("enabled", Json::Bool(false));
    }
    let mode = if existing {
        file_mode(&cloud).unwrap_or(0o600)
    } else {
        0o600
    };
    if atomic_write(&cloud, json.render_pretty().as_bytes(), mode).is_err() {
        err(&format!(
            "Could not replace Caveman config: {}",
            cloud.display()
        ));
        return false;
    }
    true
}

fn caveman_install() -> bool {
    info("Installing Caveman CLI and local runtime...");
    if fs::create_dir_all(caveman_cli_dir()).is_err() {
        return false;
    }
    let prefix = caveman_cli_dir().to_string_lossy().into_owned();
    if !run_inherit(
        "npm",
        &[
            "install",
            "--global",
            "--prefix",
            &prefix,
            "@caveman-ai/cli@latest",
        ],
    ) {
        err("Could not install the Caveman CLI with npm.");
        return false;
    }
    let bin = caveman_bin();
    if !crate::fsutil::is_executable_file(&bin) {
        err(&format!(
            "Caveman CLI not found after npm install: {}",
            bin.display()
        ));
        return false;
    }
    let bin_str = bin.to_string_lossy().into_owned();
    if !run_inherit(&bin_str, &["setup", "--install"]) {
        err("Caveman runtime installation failed.");
        return false;
    }
    if !run_inherit(&bin_str, &["telemetry", "off"]) {
        err("Could not disable Caveman telemetry.");
        return false;
    }
    for (key, value) in CAVEMAN_SETTINGS {
        if !run_inherit(&bin_str, &["tools", "config", "set", key, value]) {
            err(&format!("Could not set Caveman config: {key}"));
            return false;
        }
    }
    if !run_inherit(&bin_str, &["enable", "opencode"]) {
        err("Could not enable Caveman integration for OpenCode.");
        return false;
    }
    let plugin = opencode_dir().join("plugins/caveman-native.js");
    if !is_file_nolink(&plugin) {
        err(&format!(
            "Caveman OpenCode plugin was not generated: {}",
            plugin.display()
        ));
        return false;
    }
    if !caveman_write_yaml() || !caveman_merge_cloud() {
        return false;
    }
    ok("Caveman installed and configured.");
    true
}

fn rtk_install() -> bool {
    info("Installing RTK and OpenCode plugin...");
    let tmp_base = env::var("TMPDIR").unwrap_or_else(|_| "/tmp".into());
    let Ok((tmp, _)) = create_temp_file(Path::new(&tmp_base), "nocturne-rtk-install.") else {
        return false;
    };
    let tmp_str = tmp.to_string_lossy().into_owned();
    if !run_quiet("curl", &["-fsSL", RTK_INSTALL_URL, "-o", &tmp_str]) {
        let _ = fs::remove_file(&tmp);
        err("Could not download the RTK installer.");
        return false;
    }
    if !run_inherit("sh", &[&tmp_str]) {
        let _ = fs::remove_file(&tmp);
        err("RTK installation failed.");
        return false;
    }
    let _ = fs::remove_file(&tmp);
    let bin = rtk_bin();
    if !crate::fsutil::is_executable_file(&bin) {
        err(&format!(
            "RTK binary not found after installation: {}",
            bin.display()
        ));
        return false;
    }
    let bin_str = bin.to_string_lossy().into_owned();
    if !run_inherit(&bin_str, &["telemetry", "disable"]) {
        err("Could not disable RTK telemetry.");
        return false;
    }
    if !run_inherit(&bin_str, &["config", "recall", "sqlite"]) {
        err("Could not set RTK recall mode to sqlite.");
        return false;
    }
    let _ = fs::remove_file(rtk_config_dir().join("pipeline.toml"));
    if !run_inherit(&bin_str, &["init", "-g", "--opencode", "--no-patch"]) {
        err("Could not initialize RTK for OpenCode.");
        return false;
    }
    let plugin = opencode_dir().join("plugins/rtk.ts");
    if !is_file_nolink(&plugin) {
        err(&format!(
            "RTK OpenCode plugin was not generated: {}",
            plugin.display()
        ));
        return false;
    }
    let instruction = home().join(".claude/RTK.md");
    if !is_file_nolink(&instruction) {
        err(&format!(
            "RTK instruction file was not generated: {}",
            instruction.display()
        ));
        return false;
    }
    ok("RTK installed and configured.");
    true
}

fn ponytail_install() -> bool {
    if !command_exists("opencode") {
        info("OpenCode command not found; Ponytail plugin package will install on first OpenCode start.");
        return true;
    }
    if !run_inherit("opencode", &["plugin", "add", PONYTAIL_PLUGIN]) {
        err(&format!(
            "Could not install the Ponytail plugin: {PONYTAIL_PLUGIN}"
        ));
        return false;
    }
    ok("Ponytail plugin installed.");
    true
}

fn skills_have_extras() -> bool {
    let main = skills_dir();
    let allowed = skills_all();
    let mut dirs = vec![main.clone()];
    dirs.extend(compat_dirs());
    for dir in dirs {
        if !is_dir_nolink(&dir) {
            continue;
        }
        for entry in sorted_entries(&dir) {
            let name = entry
                .file_name()
                .map(|value| value.to_string_lossy().into_owned())
                .unwrap_or_default();
            if dir == main && allowed.contains(&name.as_str()) {
                continue;
            }
            return true;
        }
    }
    false
}

fn skills_backup_and_clear() -> bool {
    if skills_have_extras() {
        let base = harness_backup_dir().join(format!("skills-{}", timestamp()));
        let mut backup_dir = base.clone();
        let mut n = 1;
        while lexists(&backup_dir) {
            backup_dir = PathBuf::from(format!("{}-{n}", base.display()));
            n += 1;
        }
        if fs::create_dir_all(&backup_dir).is_err() {
            return false;
        }
        for (dir, label) in [
            (skills_dir(), "opencode"),
            (home().join(".agents/skills"), "agents"),
            (home().join(".claude/skills"), "claude"),
        ] {
            if dir_has_entries(&dir) && copy_tree(&dir, &backup_dir.join(label)).is_err() {
                err(&format!(
                    "Could not back up existing skills: {}",
                    dir.display()
                ));
                return false;
            }
        }
        let lock = skill_lock();
        if is_file_nolink(&lock) && copy_tree(&lock, &backup_dir.join("skill-lock.json")).is_err() {
            return false;
        }
        info(&format!(
            "Backed up previous skills to {}",
            backup_dir.display()
        ));
    }
    if !clear_dir_entries(&skills_dir()) {
        return false;
    }
    for dir in compat_dirs() {
        if !clear_dir_entries(&dir) {
            return false;
        }
    }
    let _ = fs::remove_file(skill_lock());
    true
}

fn skills_add_group(source: &str, skills: &[&str]) -> bool {
    let mut args: Vec<String> = vec![
        "--yes".into(),
        "skills@latest".into(),
        "add".into(),
        source.into(),
        "-g".into(),
        "-a".into(),
        "opencode".into(),
        "-y".into(),
        "--copy".into(),
    ];
    for skill in skills {
        args.push("--skill".into());
        args.push((*skill).into());
    }
    run_with_env(
        "npx",
        &args,
        &[("DISABLE_TELEMETRY", "1"), ("DO_NOT_TRACK", "1")],
    )
}

fn copy_dir_replace(source: &Path, target: &Path) -> bool {
    let _ = remove_path(target);
    copy_tree(source, target).is_ok()
}

fn skills_reconcile() -> bool {
    let skills_root = skills_dir();
    if fs::create_dir_all(&skills_root).is_err() {
        return false;
    }
    let allowed = skills_all();
    for name in &allowed {
        let target = skills_root.join(name);
        if symlink_target(&target).is_some() {
            let resolved = resolve_path(&target);
            if !is_dir_nolink(&resolved) {
                err(&format!(
                    "Installed skill symlink is broken: {}",
                    target.display()
                ));
                return false;
            }
            if !copy_dir_replace(&resolved, &target) {
                return false;
            }
        }
        if !is_file_nolink(&target.join("SKILL.md")) {
            let source = home().join(".agents/skills").join(name);
            if is_file_nolink(&source.join("SKILL.md")) {
                if copy_tree(&source, &target).is_err() {
                    return false;
                }
            } else {
                err(&format!(
                    "Mandatory skill missing after installation: {name}"
                ));
                return false;
            }
        }
    }
    for entry in sorted_entries(&skills_root) {
        let name = entry
            .file_name()
            .map(|value| value.to_string_lossy().into_owned())
            .unwrap_or_default();
        if !allowed.contains(&name.as_str()) && remove_path(&entry).is_err() {
            return false;
        }
    }
    for dir in compat_dirs() {
        if !clear_dir_entries(&dir) {
            return false;
        }
    }
    true
}

fn skills_install() -> bool {
    if !command_exists("npx") {
        err("npx is required to install mandatory OpenCode skills.");
        return false;
    }
    if !skills_backup_and_clear() {
        return false;
    }
    if !skills_add_group("trailofbits/skills", &SKILLS_SECURITY) {
        err("Could not install mandatory Trail of Bits skills.");
        return false;
    }
    if !skills_add_group("kepano/obsidian-skills", &SKILLS_OBSIDIAN) {
        err("Could not install mandatory Obsidian skills.");
        return false;
    }
    if !skills_add_group("anthropics/skills", &SKILLS_DOCS) {
        err("Could not install mandatory document skills.");
        return false;
    }
    if !skills_reconcile() {
        return false;
    }
    let _ = fs::remove_file(skill_lock());
    ok(&format!(
        "Installed {} mandatory OpenCode skills.",
        skills_all().len()
    ));
    true
}

pub fn setup_harness() -> bool {
    section("Harness");
    if dry_run() {
        info("[dry-run] configure OpenCode, Caveman, RTK, and Ponytail");
        info(&format!(
            "[dry-run] replace global OpenCode skills with {} mandatory skills",
            skills_all().len()
        ));
        return true;
    }
    if !prepare_opencode_config() {
        err("Could not prepare OpenCode configuration.");
        return false;
    }
    if !caveman_install() {
        return false;
    }
    if !rtk_install() {
        return false;
    }
    if !ponytail_install() {
        return false;
    }
    if !finalize_opencode_config() {
        return false;
    }
    if !skills_install() {
        return false;
    }
    ok("OpenCode harness ready.");
    true
}
