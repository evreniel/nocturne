use std::ffi::CString;
use std::fs::{self, File, OpenOptions};
use std::io::{self, Read, Write};
use std::os::raw::{c_char, c_int};
use std::os::unix::ffi::OsStrExt;
use std::os::unix::fs::{symlink, DirBuilderExt, OpenOptionsExt, PermissionsExt};
use std::path::{Component, Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};

static TEMP_COUNTER: AtomicU64 = AtomicU64::new(0);

const W_OK: c_int = 2;
const R_OK: c_int = 4;
const X_OK: c_int = 1;

unsafe extern "C" {
    fn access(path: *const c_char, mode: c_int) -> c_int;
}

fn access_ok(path: &Path, mode: c_int) -> bool {
    let Ok(value) = CString::new(path.as_os_str().as_bytes()) else {
        return false;
    };
    unsafe { access(value.as_ptr(), mode) == 0 }
}

pub fn is_writable(path: &Path) -> bool {
    access_ok(path, W_OK)
}

pub fn is_readable(path: &Path) -> bool {
    access_ok(path, R_OK)
}

pub fn is_executable_file(path: &Path) -> bool {
    fs::metadata(path)
        .map(|meta| meta.is_file())
        .unwrap_or(false)
        && access_ok(path, X_OK)
}

pub fn lexists(path: &Path) -> bool {
    fs::symlink_metadata(path).is_ok()
}

pub fn is_symlink(path: &Path) -> bool {
    fs::symlink_metadata(path)
        .map(|meta| meta.file_type().is_symlink())
        .unwrap_or(false)
}

pub fn is_file_nolink(path: &Path) -> bool {
    fs::symlink_metadata(path)
        .map(|meta| meta.file_type().is_file())
        .unwrap_or(false)
}

pub fn is_dir_nolink(path: &Path) -> bool {
    fs::symlink_metadata(path)
        .map(|meta| meta.file_type().is_dir())
        .unwrap_or(false)
}

pub fn file_mode(path: &Path) -> io::Result<u32> {
    Ok(fs::symlink_metadata(path)?.permissions().mode() & 0o7777)
}

pub fn chmod(path: &Path, mode: u32) -> io::Result<()> {
    fs::set_permissions(path, fs::Permissions::from_mode(mode))
}

pub fn symlink_target(path: &Path) -> Option<PathBuf> {
    fs::read_link(path).ok()
}

pub fn sorted_entries(dir: &Path) -> Vec<PathBuf> {
    let Ok(entries) = fs::read_dir(dir) else {
        return Vec::new();
    };
    let mut paths: Vec<PathBuf> = entries
        .filter_map(|entry| entry.ok().map(|item| item.path()))
        .collect();
    paths.sort_by(|a, b| a.as_os_str().as_bytes().cmp(b.as_os_str().as_bytes()));
    paths
}

pub fn walk_files_sorted(dir: &Path) -> Vec<PathBuf> {
    let mut result = Vec::new();
    walk_collect(dir, &mut result);
    result.retain(|path| is_file_nolink(path));
    result.sort_by(|a, b| a.as_os_str().as_bytes().cmp(b.as_os_str().as_bytes()));
    result
}

fn walk_collect(dir: &Path, out: &mut Vec<PathBuf>) {
    for entry in sorted_entries(dir) {
        if is_symlink(&entry) {
            out.push(entry);
            continue;
        }
        if is_dir_nolink(&entry) {
            walk_collect(&entry, out);
        } else {
            out.push(entry);
        }
    }
}

pub fn resolve_path(path: &Path) -> PathBuf {
    let absolute = if path.is_absolute() {
        path.to_path_buf()
    } else {
        std::env::current_dir()
            .map(|cwd| cwd.join(path))
            .unwrap_or_else(|_| path.to_path_buf())
    };
    let mut current = PathBuf::from("/");
    resolve_components(&absolute, &mut current, 0);
    current
}

fn resolve_components(path: &Path, current: &mut PathBuf, depth: usize) {
    if depth > 64 {
        *current = path.to_path_buf();
        return;
    }
    let components: Vec<Component<'_>> = path.components().collect();
    let mut index = 0;
    while index < components.len() {
        match components[index] {
            Component::RootDir => {
                current.clear();
                current.push("/");
            }
            Component::CurDir => {}
            Component::ParentDir => {
                current.pop();
                if current.as_os_str().is_empty() {
                    current.push("/");
                }
            }
            Component::Prefix(_) => {}
            Component::Normal(part) => {
                let base = current.clone();
                let candidate = base.join(part);
                if let Ok(meta) = fs::symlink_metadata(&candidate) {
                    if meta.file_type().is_symlink() {
                        if let Ok(target) = fs::read_link(&candidate) {
                            let mut combined = base.clone();
                            if target.is_absolute() {
                                combined = PathBuf::from("/");
                            }
                            combined.push(target);
                            for rest in &components[index + 1..] {
                                match rest {
                                    Component::RootDir => combined.push("/"),
                                    Component::CurDir => {}
                                    Component::ParentDir => combined.push(".."),
                                    Component::Prefix(_) => {}
                                    Component::Normal(value) => combined.push(value),
                                }
                            }
                            resolve_components(&combined, current, depth + 1);
                            return;
                        }
                    }
                }
                *current = candidate;
            }
        }
        index += 1;
    }
    if current.as_os_str().is_empty() {
        *current = PathBuf::from("/");
    }
}

pub fn next_temp_path(parent: &Path, prefix: &str) -> PathBuf {
    loop {
        let counter = TEMP_COUNTER.fetch_add(1, Ordering::SeqCst);
        let pid = std::process::id();
        let candidate = parent.join(format!("{prefix}{pid}-{counter}"));
        if !lexists(&candidate) {
            return candidate;
        }
    }
}

pub fn create_temp_file(parent: &Path, prefix: &str) -> io::Result<(PathBuf, File)> {
    loop {
        let path = next_temp_path(parent, prefix);
        match OpenOptions::new()
            .read(true)
            .write(true)
            .create_new(true)
            .mode(0o600)
            .open(&path)
        {
            Ok(file) => return Ok((path, file)),
            Err(error) if error.kind() == io::ErrorKind::AlreadyExists => continue,
            Err(error) => return Err(error),
        }
    }
}

pub fn create_temp_dir(parent: &Path, prefix: &str) -> io::Result<PathBuf> {
    loop {
        let path = next_temp_path(parent, prefix);
        match fs::DirBuilder::new().mode(0o700).create(&path) {
            Ok(()) => return Ok(path),
            Err(error) if error.kind() == io::ErrorKind::AlreadyExists => continue,
            Err(error) => return Err(error),
        }
    }
}

pub fn atomic_write(path: &Path, bytes: &[u8], mode: u32) -> io::Result<()> {
    let parent = path
        .parent()
        .filter(|value| !value.as_os_str().is_empty())
        .unwrap_or(Path::new("."));
    fs::create_dir_all(parent)?;
    let prefix = format!(
        ".{}.",
        path.file_name()
            .map(|name| name.to_string_lossy().into_owned())
            .unwrap_or_else(|| "tmp".into())
    );
    let (temp, mut file) = create_temp_file(parent, &prefix)?;
    let result = (|| {
        file.write_all(bytes)?;
        file.flush()?;
        drop(file);
        chmod(&temp, mode)?;
        fs::rename(&temp, path)
    })();
    if result.is_err() {
        let _ = fs::remove_file(&temp);
    }
    result
}

pub fn atomic_copy(source: &Path, destination: &Path, mode: Option<u32>) -> io::Result<()> {
    if is_dir_nolink(destination) {
        return Err(io::Error::new(
            io::ErrorKind::IsADirectory,
            "destination is a directory",
        ));
    }
    let parent = destination
        .parent()
        .filter(|value| !value.as_os_str().is_empty())
        .unwrap_or(Path::new("."));
    fs::create_dir_all(parent)?;
    let prefix = format!(
        ".{}.",
        destination
            .file_name()
            .map(|name| name.to_string_lossy().into_owned())
            .unwrap_or_else(|| "tmp".into())
    );
    let (temp, _) = create_temp_file(parent, &prefix)?;
    let result = (|| {
        let mut input = File::open(source)?;
        let mut output = OpenOptions::new().write(true).truncate(true).open(&temp)?;
        io::copy(&mut input, &mut output)?;
        output.flush()?;
        drop(output);
        let target_mode = match mode {
            Some(value) => value,
            None => file_mode(source)? & 0o777,
        };
        chmod(&temp, target_mode)?;
        fs::rename(&temp, destination)
    })();
    if result.is_err() {
        let _ = fs::remove_file(&temp);
    }
    result
}

pub fn remove_path(path: &Path) -> io::Result<()> {
    let metadata = match fs::symlink_metadata(path) {
        Ok(meta) => meta,
        Err(error) if error.kind() == io::ErrorKind::NotFound => return Ok(()),
        Err(error) => return Err(error),
    };
    if metadata.file_type().is_dir() {
        fs::remove_dir_all(path)
    } else {
        fs::remove_file(path)
    }
}

pub fn copy_tree(source: &Path, destination: &Path) -> io::Result<()> {
    let metadata = fs::symlink_metadata(source)?;
    if metadata.file_type().is_symlink() {
        if lexists(destination) {
            remove_path(destination)?;
        }
        let target = fs::read_link(source)?;
        return symlink(target, destination);
    }
    if metadata.file_type().is_dir() {
        fs::create_dir_all(destination)?;
        for entry in sorted_entries(source) {
            let name = entry.file_name().unwrap_or_default();
            copy_tree(&entry, &destination.join(name))?;
        }
        let _ = chmod(destination, metadata.permissions().mode() & 0o777);
        return Ok(());
    }
    let parent = destination.parent().unwrap_or(Path::new("."));
    fs::create_dir_all(parent)?;
    let _ = fs::remove_file(destination);
    fs::copy(source, destination)?;
    chmod(destination, metadata.permissions().mode() & 0o777)?;
    Ok(())
}

pub fn files_equal(first: &Path, second: &Path) -> bool {
    let Ok(meta_first) = fs::symlink_metadata(first) else {
        return false;
    };
    let Ok(meta_second) = fs::symlink_metadata(second) else {
        return false;
    };
    if !meta_first.file_type().is_file() || !meta_second.file_type().is_file() {
        return false;
    }
    if meta_first.len() != meta_second.len() {
        return false;
    }
    let (Ok(mut a), Ok(mut b)) = (File::open(first), File::open(second)) else {
        return false;
    };
    let mut buf_a = [0u8; 8192];
    let mut buf_b = [0u8; 8192];
    loop {
        let Ok(read_a) = a.read(&mut buf_a) else {
            return false;
        };
        let Ok(read_b) = b.read(&mut buf_b) else {
            return false;
        };
        if read_a != read_b || buf_a[..read_a] != buf_b[..read_b] {
            return false;
        }
        if read_a == 0 {
            return true;
        }
    }
}

pub fn file_contains_line(path: &Path, line: &str) -> bool {
    let Ok(content) = fs::read(path) else {
        return false;
    };
    content
        .split(|byte| *byte == b'\n')
        .any(|part| part == line.as_bytes())
}

pub fn first_line(path: &Path) -> Option<String> {
    let content = fs::read_to_string(path).ok()?;
    content.lines().next().map(|line| line.to_string())
}

pub fn file_sha256(path: &Path) -> io::Result<String> {
    let content = fs::read(path)?;
    Ok(sha256_hex(&content))
}

pub fn sha256_hex(data: &[u8]) -> String {
    const K: [u32; 64] = [
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4,
        0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe,
        0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f,
        0x4a7484aa, 0x5cb0a9dc, 0x76f988da, 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7,
        0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc,
        0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
        0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070, 0x19a4c116,
        0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7,
        0xc67178f2,
    ];
    let mut h: [u32; 8] = [
        0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab,
        0x5be0cd19,
    ];
    let bit_len = (data.len() as u64).wrapping_mul(8);
    let mut padded = data.to_vec();
    padded.push(0x80);
    while padded.len() % 64 != 56 {
        padded.push(0);
    }
    padded.extend_from_slice(&bit_len.to_be_bytes());
    for chunk in padded.as_chunks::<64>().0 {
        let mut w = [0u32; 64];
        for index in 0..16 {
            w[index] = u32::from_be_bytes([
                chunk[index * 4],
                chunk[index * 4 + 1],
                chunk[index * 4 + 2],
                chunk[index * 4 + 3],
            ]);
        }
        for index in 16..64 {
            let s0 = w[index - 15].rotate_right(7)
                ^ w[index - 15].rotate_right(18)
                ^ (w[index - 15] >> 3);
            let s1 = w[index - 2].rotate_right(17)
                ^ w[index - 2].rotate_right(19)
                ^ (w[index - 2] >> 10);
            w[index] = w[index - 16]
                .wrapping_add(s0)
                .wrapping_add(w[index - 7])
                .wrapping_add(s1);
        }
        let [mut a, mut b, mut c, mut d, mut e, mut f, mut g, mut hh] = h;
        for index in 0..64 {
            let s1 = e.rotate_right(6) ^ e.rotate_right(11) ^ e.rotate_right(25);
            let ch = (e & f) ^ ((!e) & g);
            let temp1 = hh
                .wrapping_add(s1)
                .wrapping_add(ch)
                .wrapping_add(K[index])
                .wrapping_add(w[index]);
            let s0 = a.rotate_right(2) ^ a.rotate_right(13) ^ a.rotate_right(22);
            let maj = (a & b) ^ (a & c) ^ (b & c);
            let temp2 = s0.wrapping_add(maj);
            hh = g;
            g = f;
            f = e;
            e = d.wrapping_add(temp1);
            d = c;
            c = b;
            b = a;
            a = temp1.wrapping_add(temp2);
        }
        h[0] = h[0].wrapping_add(a);
        h[1] = h[1].wrapping_add(b);
        h[2] = h[2].wrapping_add(c);
        h[3] = h[3].wrapping_add(d);
        h[4] = h[4].wrapping_add(e);
        h[5] = h[5].wrapping_add(f);
        h[6] = h[6].wrapping_add(g);
        h[7] = h[7].wrapping_add(hh);
    }
    let mut out = String::with_capacity(64);
    for value in h {
        out.push_str(&format!("{value:08x}"));
    }
    out
}

pub fn timestamp() -> String {
    if let Ok(output) = std::process::Command::new("date")
        .arg("+%Y%m%d-%H%M%S")
        .output()
    {
        if output.status.success() {
            let value = String::from_utf8_lossy(&output.stdout).trim().to_string();
            if !value.is_empty() {
                return value;
            }
        }
    }
    use std::time::{SystemTime, UNIX_EPOCH};
    let seconds = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|value| value.as_secs())
        .unwrap_or(0);
    seconds.to_string()
}
