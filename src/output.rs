use std::io::IsTerminal;
use std::sync::atomic::{AtomicUsize, Ordering};

static WARNINGS: AtomicUsize = AtomicUsize::new(0);

fn colors_enabled() -> bool {
    std::env::var_os("NO_COLOR").is_none() && std::io::stdout().is_terminal()
}

fn reset() -> &'static str {
    if colors_enabled() {
        "\x1b[0m"
    } else {
        ""
    }
}

fn bold() -> &'static str {
    if colors_enabled() {
        "\x1b[1m"
    } else {
        ""
    }
}

fn red() -> &'static str {
    if colors_enabled() {
        "\x1b[31m"
    } else {
        ""
    }
}

fn green() -> &'static str {
    if colors_enabled() {
        "\x1b[32m"
    } else {
        ""
    }
}

fn yellow() -> &'static str {
    if colors_enabled() {
        "\x1b[33m"
    } else {
        ""
    }
}

pub fn section(message: &str) {
    println!("\n{}== {} =={}", bold(), message, reset());
}

pub fn info(message: &str) {
    println!("  {message}");
}

pub fn ok(message: &str) {
    println!("  {}{}{}", green(), message, reset());
}

pub fn warn(message: &str) {
    WARNINGS.fetch_add(1, Ordering::SeqCst);
    eprintln!("  {}warning:{} {message}", yellow(), reset());
}

pub fn err(message: &str) {
    eprintln!("  {}error:{} {message}", red(), reset());
}

pub fn warnings() -> usize {
    WARNINGS.load(Ordering::SeqCst)
}

pub fn die(message: &str) -> ! {
    err(message);
    std::process::exit(1);
}
