//! Port of `src/axp/axp.c`.

use std::ffi::OsString;
use std::io;
use std::os::unix::ffi::OsStrExt;

use onion_platform::stdio::{eprint, print, sscanf_hex};
use onion_platform::string::strerror;
use onion_platform::system::axp::{AXPDEV, AXPID, axp_read, axp_write};
use rustix::io::Errno;

pub fn main(argv: &[OsString]) -> i32 {
    let argc = argv.len();

    if argc < 2 {
        // glibc prints a missing string as `(null)`.
        let program = argv.first().map_or(&b"(null)"[..], |name| name.as_bytes());
        print(
            &[
                b"Usage: ",
                program,
                b" reg_addr [+][write_val]\n\nRegisters:\n",
            ]
            .concat(),
        );
        for i in (0..0x100).step_by(0x10) {
            let mut line = format!("{i:02X} :");
            for j in i..i + 0x10 {
                match axp_read(j as u8) {
                    Err(_) => line.push_str(" --"),
                    Ok(val) => line.push_str(&format!(" {val:02X}")),
                }
            }
            line.push('\n');
            print(line.as_bytes());
        }
        return 0;
    }

    // `None` where the C's `sscanf` finds no number and leaves the variable
    // as its stack had it: see the Intended differences.
    let reg_address = sscanf_hex(argv[1].as_bytes());

    if argc == 2 {
        let read = reg_address
            .ok_or_else(not_a_number)
            .and_then(|reg_address| Ok((reg_address, axp_read(reg_address as u8)?)));
        let (reg_address, val) = match read {
            Ok(read) => read,
            Err(error) => {
                eprint(format!("axp read error: -1 {}\n", describe(&error)).as_bytes());
                return 1;
            }
        };
        print(
            format!("Read {AXPDEV}-{AXPID:x} reg {reg_address:x}, read value:{val:x}\n").as_bytes(),
        );
    } else {
        let w_val = sscanf_hex(argv[2].as_bytes()).map(|w_val| w_val as i32);
        if w_val.is_none_or(|w_val| (w_val & !0xff) != 0) {
            eprint(&[b"Error on written value ", argv[2].as_bytes(), b"\n"].concat());
        }
        let val = if argv[2].as_bytes().first() == Some(&b'+') {
            let val = reg_address.map_or(-1, |reg_address| {
                axp_read(reg_address as u8).map_or(-1, i32::from)
            });
            print(b"Bit ");
            w_val.map(|w_val| val | w_val)
        } else {
            w_val
        };
        // The register gets the low byte of the value, and the value is
        // printed whole.
        let ret = reg_address
            .zip(val)
            .ok_or_else(not_a_number)
            .and_then(|(reg_address, val)| {
                axp_write(reg_address as u8, val as u8)?;
                Ok((reg_address, val))
            });
        let (reg_address, val) = match ret {
            Ok(written) => written,
            Err(error) => {
                eprint(format!("axp write error: -1 {}\n", describe(&error)).as_bytes());
                return 1;
            }
        };
        print(
            format!("Write {AXPDEV}-{AXPID:x} reg {reg_address:x}, write value:{val:x}\n")
                .as_bytes(),
        );
    }

    0
}

/// The access the Port does not make, where an argument is no number.
fn not_a_number() -> io::Error {
    io::Error::from_raw_os_error(Errno::INVAL.raw_os_error())
}

/// The C's `strerror(errno)` for an access that failed. Every error of the
/// chip holds an `errno`.
fn describe(error: &io::Error) -> String {
    error
        .raw_os_error()
        .map_or_else(|| error.to_string(), strerror)
}
