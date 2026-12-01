//! Shared code that reaches the system, and the only crate of the workspace
//! where `unsafe` is allowed (ADR 0004).

pub mod i2c;
pub mod input;
pub mod stdio;
pub mod stdlib;
pub mod string;
pub mod system;

use std::ffi::OsString;
use std::sync::Arc;
use std::sync::atomic::AtomicBool;

use onion_system::utils::log::log_debug;

/// The entry point of every Port: its `main` is one call to this, with the
/// function that carries the C's `main`.
///
/// It makes the process behave like a C program around that function:
/// `SIGPIPE` kills it again, a panic is logged in the format of `log.c`,
/// stdout is written out when the program ends, and the value the program
/// returns is its exit status, as with `return` from the C's `main`.
pub fn main(program: fn(argv: &[OsString]) -> i32) -> ! {
    restore_sigpipe();
    log_panics();
    let argv: Vec<OsString> = std::env::args_os().collect();
    let status = program(&argv);
    stdio::flush();
    std::process::exit(status)
}

/// Rust starts every program with `SIGPIPE` ignored, so a write to a closed
/// pipe would fail where the C dies silently from the signal. With this, the
/// signal takes its default action again: the process is killed by it.
fn restore_sigpipe() {
    let always = Arc::new(AtomicBool::new(true));
    if let Err(error) =
        signal_hook::flag::register_conditional_default(signal_hook::consts::SIGPIPE, always)
    {
        // The program goes on, and would go on past a closed pipe where the
        // C dies: that is worth a line in the log, never silence.
        log_debug(
            file!(),
            line!(),
            format_args!("SIGPIPE stays ignored, its handler was refused: {error}\n"),
        );
    }
}

/// A panic is never part of what a program does (ADR 0004 builds every
/// binary to abort on one), but when it happens it should leave a trace
/// where the rest of the log is: stderr and the program's log file.
fn log_panics() {
    std::panic::set_hook(Box::new(|panic| {
        let (file, line) = panic
            .location()
            .map_or(("?", 0), |location| (location.file(), location.line()));
        let message = panic.payload_as_str().unwrap_or("no message");
        log_debug(file, line, format_args!("panic: {message}\n"));
    }));
}
