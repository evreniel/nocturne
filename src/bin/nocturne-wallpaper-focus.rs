// Pause the Noctalia mpvpaper wallpaper while any Niri window is focused.

use std::env;
use std::fs::{DirBuilder, File, OpenOptions};
use std::io::{BufRead, BufReader, Read, Seek, SeekFrom, Write};
use std::os::unix::fs::{DirBuilderExt, OpenOptionsExt};
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{self, RecvTimeoutError};
use std::thread;
use std::time::{Duration, Instant};

const SIGINT: i32 = 2;
const SIGTERM: i32 = 15;
const O_NOFOLLOW: i32 = 0o400000;
const NOCTALIA_BASE: [&str; 4] = ["msg", "plugin", "noctalia/mpvpaper:service", "all"];

static STOP: AtomicBool = AtomicBool::new(false);

unsafe extern "C" {
    fn signal(signum: i32, handler: usize) -> usize;
    fn getuid() -> u32;
}

extern "C" fn handle_signal(_: i32) {
    STOP.store(true, Ordering::SeqCst);
}

fn install_signal_handlers() {
    unsafe {
        signal(SIGINT, handle_signal as *const () as usize);
        signal(SIGTERM, handle_signal as *const () as usize);
    }
}

fn log(message: &str) {
    eprintln!("nocturne-wallpaper-focus: {message}");
}

fn sleep_interruptible(duration: Duration) -> bool {
    let deadline = Instant::now() + duration;
    while Instant::now() < deadline {
        if STOP.load(Ordering::SeqCst) {
            return false;
        }
        thread::sleep(Duration::from_millis(25));
    }
    !STOP.load(Ordering::SeqCst)
}

fn run_command(
    program: &str,
    args: &[&str],
    capture_stdout: bool,
    timeout: Duration,
) -> Option<(bool, Vec<u8>)> {
    let mut child = Command::new(program)
        .args(args)
        .stdout(if capture_stdout {
            Stdio::piped()
        } else {
            Stdio::null()
        })
        .stderr(Stdio::null())
        .spawn()
        .ok()?;
    let deadline = Instant::now() + timeout;
    let status = loop {
        match child.try_wait() {
            Ok(Some(status)) => break status,
            Ok(None) if Instant::now() >= deadline => {
                let _ = child.kill();
                let _ = child.wait();
                return None;
            }
            Ok(None) => thread::sleep(Duration::from_millis(10)),
            Err(_) => {
                let _ = child.kill();
                let _ = child.wait();
                return None;
            }
        }
    };
    let mut output = Vec::new();
    if capture_stdout {
        let mut stdout = child.stdout.take()?;
        stdout.read_to_end(&mut output).ok()?;
    }
    Some((status.success(), output))
}

#[derive(Debug)]
enum Json {
    Null,
    Bool(bool),
    Number(f64),
    String(String),
    Array(Vec<Json>),
    Object(Vec<(String, Json)>),
}

impl Json {
    fn get(&self, key: &str) -> Option<&Json> {
        match self {
            Json::Object(entries) => entries
                .iter()
                .find(|(name, _)| name == key)
                .map(|(_, value)| value),
            _ => None,
        }
    }

    fn truthy(&self) -> bool {
        match self {
            Json::Null => false,
            Json::Bool(value) => *value,
            Json::Number(value) => *value != 0.0,
            Json::String(value) => !value.is_empty(),
            Json::Array(items) => !items.is_empty(),
            Json::Object(entries) => !entries.is_empty(),
        }
    }
}

struct Parser<'a> {
    input: &'a [u8],
    pos: usize,
}

impl<'a> Parser<'a> {
    fn peek(&self) -> Option<u8> {
        self.input.get(self.pos).copied()
    }

    fn next(&mut self) -> Option<u8> {
        let byte = self.peek()?;
        self.pos += 1;
        Some(byte)
    }

    fn skip_ws(&mut self) {
        while matches!(self.peek(), Some(b' ' | b'\n' | b'\r' | b'\t')) {
            self.pos += 1;
        }
    }

    fn literal(&mut self, word: &[u8]) -> Option<()> {
        if self.input.get(self.pos..self.pos + word.len())? == word {
            self.pos += word.len();
            Some(())
        } else {
            None
        }
    }

    fn parse_value(&mut self) -> Option<Json> {
        self.skip_ws();
        match self.peek()? {
            b'n' => {
                self.literal(b"null")?;
                Some(Json::Null)
            }
            b't' => {
                self.literal(b"true")?;
                Some(Json::Bool(true))
            }
            b'f' => {
                self.literal(b"false")?;
                Some(Json::Bool(false))
            }
            b'"' => self.parse_string().map(Json::String),
            b'[' => self.parse_array(),
            b'{' => self.parse_object(),
            b'-' | b'0'..=b'9' => self.parse_number(),
            _ => None,
        }
    }

    fn parse_string(&mut self) -> Option<String> {
        self.next()?;
        let mut out = Vec::new();
        loop {
            match self.next()? {
                b'"' => return String::from_utf8(out).ok(),
                b'\\' => {
                    let escaped = self.next()?;
                    match escaped {
                        b'"' => out.push(b'"'),
                        b'\\' => out.push(b'\\'),
                        b'/' => out.push(b'/'),
                        b'b' => out.push(0x08),
                        b'f' => out.push(0x0c),
                        b'n' => out.push(b'\n'),
                        b'r' => out.push(b'\r'),
                        b't' => out.push(b'\t'),
                        b'u' => {
                            let code = self.read_hex4()?;
                            let mut buffer = [0u8; 4];
                            let ch = char::from_u32(code)?;
                            out.extend_from_slice(ch.encode_utf8(&mut buffer).as_bytes());
                        }
                        _ => return None,
                    }
                }
                byte if byte < 0x20 => return None,
                byte => out.push(byte),
            }
        }
    }

    fn read_hex4(&mut self) -> Option<u32> {
        let slice = self.input.get(self.pos..self.pos + 4)?;
        let hex = std::str::from_utf8(slice).ok()?;
        let code = u32::from_str_radix(hex, 16).ok()?;
        self.pos += 4;
        Some(code)
    }

    fn parse_number(&mut self) -> Option<Json> {
        let start = self.pos;
        if self.peek() == Some(b'-') {
            self.pos += 1;
        }
        match self.peek()? {
            b'0' => self.pos += 1,
            b'1'..=b'9' => {
                while matches!(self.peek(), Some(b'0'..=b'9')) {
                    self.pos += 1;
                }
            }
            _ => return None,
        }
        if self.peek() == Some(b'.') {
            self.pos += 1;
            if !matches!(self.peek(), Some(b'0'..=b'9')) {
                return None;
            }
            while matches!(self.peek(), Some(b'0'..=b'9')) {
                self.pos += 1;
            }
        }
        if matches!(self.peek(), Some(b'e' | b'E')) {
            self.pos += 1;
            if matches!(self.peek(), Some(b'+' | b'-')) {
                self.pos += 1;
            }
            if !matches!(self.peek(), Some(b'0'..=b'9')) {
                return None;
            }
            while matches!(self.peek(), Some(b'0'..=b'9')) {
                self.pos += 1;
            }
        }
        let raw = std::str::from_utf8(&self.input[start..self.pos]).ok()?;
        Some(Json::Number(raw.parse().ok()?))
    }

    fn parse_array(&mut self) -> Option<Json> {
        self.next()?;
        self.skip_ws();
        let mut items = Vec::new();
        if self.peek() == Some(b']') {
            self.pos += 1;
            return Some(Json::Array(items));
        }
        loop {
            items.push(self.parse_value()?);
            self.skip_ws();
            match self.next()? {
                b',' => {}
                b']' => return Some(Json::Array(items)),
                _ => return None,
            }
        }
    }

    fn parse_object(&mut self) -> Option<Json> {
        self.next()?;
        self.skip_ws();
        let mut entries = Vec::new();
        if self.peek() == Some(b'}') {
            self.pos += 1;
            return Some(Json::Object(entries));
        }
        loop {
            self.skip_ws();
            if self.peek() != Some(b'"') {
                return None;
            }
            let key = self.parse_string()?;
            self.skip_ws();
            if self.next()? != b':' {
                return None;
            }
            entries.push((key, self.parse_value()?));
            self.skip_ws();
            match self.next()? {
                b',' => {}
                b'}' => return Some(Json::Object(entries)),
                _ => return None,
            }
        }
    }
}

fn parse_json(input: &str) -> Option<Json> {
    let mut parser = Parser {
        input: input.as_bytes(),
        pos: 0,
    };
    let value = parser.parse_value()?;
    parser.skip_ws();
    (parser.pos == parser.input.len()).then_some(value)
}

fn event_focus_state(event: &Json) -> Option<bool> {
    if let Some(changed) = event.get("WindowsChanged") {
        let paused = match changed.get("windows") {
            Some(Json::Array(windows)) => windows
                .iter()
                .any(|window| window.get("is_focused").is_some_and(Json::truthy)),
            _ => false,
        };
        return Some(paused);
    }
    if let Some(payload) = event.get("WindowFocusChanged") {
        return Some(match payload {
            Json::Null => false,
            Json::Object(_) => !matches!(payload.get("id"), None | Some(Json::Null)),
            _ => true,
        });
    }
    None
}

fn query_focus() -> Option<bool> {
    let (success, output) = run_command(
        "niri",
        &["msg", "--json", "focused-window"],
        true,
        Duration::from_secs(2),
    )?;
    if !success {
        return None;
    }
    let text = if output.is_empty() {
        "null".to_string()
    } else {
        String::from_utf8(output).ok()?
    };
    Some(!matches!(parse_json(&text)?, Json::Null))
}

fn send_noctalia(action: &str) -> bool {
    let mut args = NOCTALIA_BASE.to_vec();
    args.push(action);
    run_command("noctalia", &args, false, Duration::from_secs(2))
        .is_some_and(|(success, _)| success)
}

struct PauseController {
    applied: Option<bool>,
}

impl PauseController {
    fn apply(&mut self, paused: bool) {
        if self.applied == Some(paused) {
            return;
        }
        let action = if paused { "pause" } else { "resume" };
        for attempt in 0..10 {
            if send_noctalia(action) {
                self.applied = Some(paused);
                return;
            }
            if attempt < 9 && !sleep_interruptible(Duration::from_millis(500)) {
                return;
            }
        }
        log(&format!("could not send {action} to Noctalia"));
    }

    fn restore(&mut self) {
        if self.applied == Some(true) {
            send_noctalia("resume");
            self.applied = Some(false);
        }
    }
}

fn acquire_lock() -> Option<File> {
    let runtime = env::var("XDG_RUNTIME_DIR")
        .ok()
        .filter(|value| !value.is_empty())
        .unwrap_or_else(|| format!("/run/user/{}", unsafe { getuid() }));
    DirBuilder::new()
        .recursive(true)
        .mode(0o700)
        .create(&runtime)
        .ok()?;
    let path = format!("{runtime}/nocturne-wallpaper-focus.lock");
    let mut file = OpenOptions::new()
        .read(true)
        .write(true)
        .create(true)
        .mode(0o600)
        .custom_flags(O_NOFOLLOW)
        .open(path)
        .ok()?;
    file.try_lock().ok()?;
    file.set_len(0).ok()?;
    file.seek(SeekFrom::Start(0)).ok()?;
    write!(file, "{}", std::process::id()).ok()?;
    file.flush().ok()?;
    Some(file)
}

fn watch_stream(controller: &mut PauseController) -> bool {
    let mut child = match Command::new("niri")
        .args(["msg", "--json", "event-stream"])
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
    {
        Ok(child) => child,
        Err(_) => return false,
    };
    let Some(stdout) = child.stdout.take() else {
        let _ = child.kill();
        let _ = child.wait();
        return false;
    };
    let (sender, receiver) = mpsc::channel();
    let reader = thread::spawn(move || {
        for line in BufReader::new(stdout).lines() {
            let Ok(line) = line else { break };
            let line = line.trim();
            if line.is_empty() {
                continue;
            }
            let Some(event) = parse_json(line) else {
                continue;
            };
            if let Some(paused) = event_focus_state(&event) {
                if sender.send(paused).is_err() {
                    break;
                }
            }
        }
    });
    while !STOP.load(Ordering::SeqCst) {
        match receiver.recv_timeout(Duration::from_millis(50)) {
            Ok(paused) => controller.apply(paused),
            Err(RecvTimeoutError::Timeout) => {}
            Err(RecvTimeoutError::Disconnected) => break,
        }
    }
    if matches!(child.try_wait(), Ok(None)) {
        let _ = child.kill();
    }
    let _ = child.wait();
    let _ = reader.join();
    true
}

fn main() {
    install_signal_handlers();
    let _lock = match acquire_lock() {
        Some(lock) => lock,
        None => return,
    };
    let mut controller = PauseController { applied: None };
    if let Some(focused) = query_focus() {
        controller.apply(focused);
    }
    while !STOP.load(Ordering::SeqCst) {
        if !watch_stream(&mut controller) {
            if !sleep_interruptible(Duration::from_secs(1)) {
                break;
            }
            continue;
        }
        if !sleep_interruptible(Duration::from_secs(1)) {
            break;
        }
        if query_focus().is_none() {
            break;
        }
    }
    controller.restore();
}
