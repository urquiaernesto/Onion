//! Port of `src/sendkeys/sendkeys.c`.

use std::ffi::OsString;
use std::fs::OpenOptions;
use std::os::unix::ffi::OsStrExt;

use onion_platform::input::{EV_KEY, InputEvent};
use onion_platform::stdio::print;
use onion_platform::stdlib::atoi;
use onion_system::printf_debug;

pub fn main(argv: &[OsString]) -> i32 {
    let argc = argv.len();

    if argc < 3 || argc.is_multiple_of(2) {
        print(
            b"Usage: sendkeys [[CODE] [VALUE], ...]\nValues: 0 - released, 1 \
              - pressed, 2 - repeating\n",
        );
        return 1;
    }

    // The C keeps them in `events[100]` and writes past it when given more
    // pairs. Here there is room for every pair. The time, which the C
    // leaves as its stack had it, is zero.
    let events: Vec<InputEvent> = argv[1..]
        .as_chunks::<2>()
        .0
        .iter()
        .map(|[code, value]| {
            // A code keeps its low 16 bits, as an `int` put in a `__u16`.
            let code = atoi(code.as_bytes()) as u16;
            let value = atoi(value.as_bytes());
            InputEvent::new(EV_KEY, code, value)
        })
        .collect();

    // The C does not look at what `open` returns, nor at what its writes
    // do: with no device every write fails, and nobody is told.
    let mut input_fd = OpenOptions::new()
        .write(true)
        .open("/dev/input/event0")
        .ok();

    for event in &events {
        printf_debug!("sendkeys: code = {}, value = {}\n", event.code, event.value);
        if let Some(input_fd) = &mut input_fd {
            let _ = event.write(input_fd);
        }
    }
    drop(input_fd);
    rustix::fs::sync();
    0
}
