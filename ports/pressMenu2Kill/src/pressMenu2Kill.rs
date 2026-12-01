//! Port of `src/pressMenu2Kill/pressMenu2Kill.c`.

use std::ffi::OsString;
use std::fs::File;
use std::os::unix::ffi::OsStrExt;

use onion_platform::input::{EV_KEY, INPUT_DEVICE, InputEvent};
use onion_platform::stdio::{or_null, print};
use onion_platform::stdlib::system;

const KEY_ESC: u16 = 1;

/// The C's `char command[256]`: `snprintf` leaves one byte for the NUL.
const COMMAND_LIMIT: usize = 255;

pub fn main(argv: &[OsString]) -> i32 {
    if argv.len() < 2 {
        let program = or_null(argv.first().map(OsString::as_os_str));
        print(&[b"Usage: ", program, b" program_name\n"].concat());
        return 1;
    }

    // The name is bytes, as in the C, and what does not fit is cut off.
    let mut command = [b"pkill -9 -f ", argv[1].as_bytes()].concat();
    command.truncate(COMMAND_LIMIT);

    // The C does not look at what `open` returns: with no device its first
    // read fails, and that ends it the way the end of the device does.
    let Ok(mut input_fd) = File::open(INPUT_DEVICE) else {
        return 0;
    };

    while let Some(event) = InputEvent::read(&mut input_fd) {
        if event.kind == EV_KEY && event.value == 1 && event.code == KEY_ESC {
            system(&command);
            break;
        }
    }

    0
}
