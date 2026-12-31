use std::fs::{self, OpenOptions};
use std::io::Write;
use std::os::unix::fs::{OpenOptionsExt, PermissionsExt};
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::thread::sleep;
use std::time::{Duration, Instant};

const PAUSE: &str = "msg plugin noctalia/mpvpaper:service all pause";
const RESUME: &str = "msg plugin noctalia/mpvpaper:service all resume";

struct TempDir(PathBuf);

impl TempDir {
    fn new() -> Self {
        let path = std::env::temp_dir().join(format!(
            "nocturne-wallpaper-focus-test-{}",
            std::process::id()
        ));
        let _ = fs::remove_dir_all(&path);
        fs::create_dir_all(&path).unwrap();
        Self(path)
    }
}

impl Drop for TempDir {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

struct ChildGuard(Child);

impl Drop for ChildGuard {
    fn drop(&mut self) {
        let _ = self.0.kill();
        let _ = self.0.wait();
    }
}

fn write_exec(path: &Path, content: &str) {
    fs::write(path, content).unwrap();
    fs::set_permissions(path, fs::Permissions::from_mode(0o755)).unwrap();
}

fn read_lines(path: &Path) -> Vec<String> {
    fs::read_to_string(path)
        .map(|content| content.lines().map(str::to_string).collect())
        .unwrap_or_default()
}

fn wait_for_lines(path: &Path, count: usize, timeout: Duration) -> Vec<String> {
    let deadline = Instant::now() + timeout;
    loop {
        let lines = read_lines(path);
        if lines.len() >= count {
            return lines;
        }
        if Instant::now() >= deadline {
            panic!("expected {count} Noctalia calls, got {lines:?}");
        }
        sleep(Duration::from_millis(25));
    }
}

fn open_fifo_writer(path: &Path, timeout: Duration) -> fs::File {
    let deadline = Instant::now() + timeout;
    loop {
        match OpenOptions::new()
            .write(true)
            .custom_flags(0o4000)
            .open(path)
        {
            Ok(file) => return file,
            Err(_) if Instant::now() < deadline => sleep(Duration::from_millis(25)),
            Err(error) => panic!("fake Niri event stream did not open: {error}"),
        }
    }
}

#[test]
fn wallpaper_focus_daemon() {
    let temp = TempDir::new();
    let root = &temp.0;
    let bin_dir = root.join("bin");
    let runtime = root.join("runtime");
    fs::create_dir_all(&bin_dir).unwrap();
    fs::create_dir_all(&runtime).unwrap();
    let log = root.join("noctalia.log");
    let focus = root.join("focus.json");
    let initial = root.join("initial.jsonl");
    let events = root.join("events.fifo");

    write_exec(
        &bin_dir.join("niri"),
        r#"#!/usr/bin/env bash
if [[ "$*" == *"focused-window"* ]]; then
    cat "$FAKE_FOCUS"
    exit 0
fi
if [[ "$*" == *"event-stream"* ]]; then
    cat "$FAKE_INITIAL"
    exec cat "$FAKE_EVENTS"
fi
exit 1
"#,
    );
    write_exec(
        &bin_dir.join("noctalia"),
        "#!/usr/bin/env bash\nprintf '%s\\n' \"$*\" >> \"$FAKE_LOG\"\nexit 0\n",
    );
    fs::write(&focus, "{\"id\":1}\n").unwrap();
    fs::write(
        &initial,
        "{\"WindowsChanged\":{\"windows\":[{\"id\":1,\"is_focused\":true}]}}\n",
    )
    .unwrap();
    let fifo = Command::new("mkfifo").arg(&events).status().unwrap();
    assert!(fifo.success(), "mkfifo failed");

    let daemon_bin = env!("CARGO_BIN_EXE_nocturne-wallpaper-focus");
    let path = format!(
        "{}:{}",
        bin_dir.display(),
        std::env::var("PATH").unwrap_or_default()
    );
    let child = Command::new(daemon_bin)
        .env_clear()
        .env("PATH", &path)
        .env("XDG_RUNTIME_DIR", &runtime)
        .env("FAKE_FOCUS", &focus)
        .env("FAKE_INITIAL", &initial)
        .env("FAKE_EVENTS", &events)
        .env("FAKE_LOG", &log)
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .unwrap();
    let mut daemon = ChildGuard(child);
    let pid = daemon.0.id().to_string();

    assert_eq!(
        wait_for_lines(&log, 1, Duration::from_secs(5)),
        vec![PAUSE],
        "initial focus should pause"
    );
    let mut writer = open_fifo_writer(&events, Duration::from_secs(5));
    writer
        .write_all(b"not-json\n{\"WorkspacesChanged\":{\"workspaces\":[]}}\n")
        .unwrap();
    writer.flush().unwrap();
    sleep(Duration::from_millis(200));
    assert_eq!(
        read_lines(&log),
        vec![PAUSE],
        "non-focus events should be ignored"
    );

    writer
        .write_all(b"{\"WindowFocusChanged\":{\"id\":null}}\n")
        .unwrap();
    writer.flush().unwrap();
    assert_eq!(
        wait_for_lines(&log, 2, Duration::from_secs(5)),
        vec![PAUSE, RESUME],
        "empty focus should resume"
    );
    writer
        .write_all(b"{\"WindowFocusChanged\":{\"id\":1}}\n")
        .unwrap();
    writer.flush().unwrap();
    assert_eq!(
        wait_for_lines(&log, 3, Duration::from_secs(5)),
        vec![PAUSE, RESUME, PAUSE],
        "new focus should pause"
    );
    writer
        .write_all(b"{\"WindowFocusChanged\":{\"id\":1}}\n")
        .unwrap();
    writer.flush().unwrap();
    sleep(Duration::from_millis(200));
    assert_eq!(
        read_lines(&log),
        vec![PAUSE, RESUME, PAUSE],
        "duplicate focus should be ignored"
    );

    let status = Command::new("kill").args(["-TERM", &pid]).status().unwrap();
    assert!(status.success(), "failed to signal daemon");
    assert_eq!(
        wait_for_lines(&log, 4, Duration::from_secs(5)),
        vec![PAUSE, RESUME, PAUSE, RESUME],
        "exit should restore playback"
    );
    let deadline = Instant::now() + Duration::from_secs(5);
    let status = loop {
        match daemon.0.try_wait().unwrap() {
            Some(status) => break status,
            None if Instant::now() >= deadline => panic!("daemon did not exit cleanly"),
            None => sleep(Duration::from_millis(25)),
        }
    };
    assert!(status.success(), "daemon did not exit cleanly");
    drop(writer);
}
