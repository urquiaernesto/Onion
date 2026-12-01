//! Port of `src/read_uuid/read_uuid.c`.

use std::ffi::OsString;

use onion_platform::stdio::{eprint, popen, print};
use onion_platform::stdlib::exit;

/// The C reads a command's output into a buffer of this size.
const MAX_LINE_LENGTH: usize = 255;

/// Drops every `0x` and every newline, wherever they are.
fn remove_0x_and_newline(str: &[u8]) -> Vec<u8> {
    let mut dest = Vec::with_capacity(str.len());
    let mut src = str;
    while let Some(&byte) = src.first() {
        if src.starts_with(b"0x") {
            src = &src[2..];
        } else if byte == b'\n' {
            src = &src[1..];
        } else {
            dest.push(byte);
            src = &src[1..];
        }
    }
    dest
}

/// The last piece `fgets` reads of the command's output, as a C string: up
/// to its first NUL. `None` when the command printed nothing.
fn execute_command(command: &[u8]) -> Option<Vec<u8>> {
    let Some(mut pipe) = popen(command) else {
        error_executing(command);
    };

    let mut result = None;
    while let Some(buffer) = pipe.fgets(MAX_LINE_LENGTH) {
        result = Some(strdup(&buffer));
    }

    pipe.pclose();
    result
}

/// The C copies what it read as a string: what follows a NUL is lost.
fn strdup(buffer: &[u8]) -> Vec<u8> {
    let end = buffer.iter().position(|&byte| byte == 0);
    buffer[..end.unwrap_or(buffer.len())].to_vec()
}

fn error_executing(command: &[u8]) -> ! {
    eprint(&[b"Error executing command: ", command, b"\n"].concat());
    exit(1)
}

pub fn main(_argv: &[OsString]) -> i32 {
    // The C's buffer holds 21 bytes and overflows past them: see the
    // Intended differences.
    let mut serial = Vec::new();
    let commands: [&[u8]; 3] = [
        b"/config/riu_r 20 18 | awk 'NR==2'",
        b"/config/riu_r 20 17 | awk 'NR==2'",
        b"/config/riu_r 20 16 | awk 'NR==2'",
    ];

    for command in commands {
        match execute_command(command) {
            Some(output) => serial.extend_from_slice(&output),
            None => error_executing(command),
        }
    }
    let mut serial = remove_0x_and_newline(&serial);
    serial.push(b'\n');
    print(&serial);
    0
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_0x_and_newline_goes_wherever_it_is() {
        assert_eq!(remove_0x_and_newline(b"0x1a2b\n0x3c4d\n"), b"1a2b3c4d");
        assert_eq!(remove_0x_and_newline(b"a0xb 0x0x\nc"), b"ab c");
        assert_eq!(remove_0x_and_newline(b"00x1"), b"01");
        assert_eq!(remove_0x_and_newline(b"0X12\r"), b"0X12\r");
        assert_eq!(remove_0x_and_newline(b"x0"), b"x0");
    }

    #[test]
    fn what_was_read_ends_at_its_first_nul() {
        assert_eq!(strdup(b"0x12\0ab\n"), b"0x12");
        assert_eq!(strdup(b"\0cd\n"), b"");
        assert_eq!(strdup(b"0x34\n"), b"0x34\n");
    }
}
