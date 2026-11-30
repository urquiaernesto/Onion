//! Port of `src/sendUDP/sendUDP.c`.
//!
//! Arguments are bytes here as they are in the C: an address or a message
//! need not be UTF-8 and is used as it comes.

use std::ffi::OsString;
use std::os::unix::ffi::OsStrExt;

use onion_platform::stdio::{eprint, print};
use onion_system::utils::udp::{udp_send, udp_send_receive};

/// The C library's `atoi` on the device, where an `int` and a `long` both
/// have 32 bits: spaces, a sign, then digits up to the first byte that is
/// not one. No digits give 0, and a number too large gives the largest or
/// the smallest there is.
fn atoi(text: &[u8]) -> i32 {
    let spaces = text
        .iter()
        .take_while(|byte| matches!(byte, b' ' | b'\t'..=b'\r'))
        .count();
    let (negative, digits) = match text[spaces..].split_first() {
        Some((b'-', digits)) => (true, digits),
        Some((b'+', digits)) => (false, digits),
        _ => (false, &text[spaces..]),
    };

    let mut number: i32 = 0;
    for digit in digits.iter().take_while(|byte| byte.is_ascii_digit()) {
        let digit = i32::from(digit - b'0');
        number = number.saturating_mul(10);
        number = if negative {
            number.saturating_sub(digit)
        } else {
            number.saturating_add(digit)
        };
    }
    number
}

fn usage(argv: &[OsString]) {
    let program = argv.first().map_or(&b"sendUDP"[..], |name| name.as_bytes());
    eprint(
        &[
            b"Usage: ",
            program,
            b" [-h <ipAddress>] [-p <port>] [-r <response_size>] <message>\n",
        ]
        .concat(),
    );
}

pub fn main(argv: &[OsString]) -> i32 {
    let mut ip_address: &[u8] = b"127.0.0.1"; // localhost
    let mut port: i32 = 55355; // default RetroArch CMD port
    let mut message: Option<&[u8]> = None;
    let mut response_size: usize = 0;

    if argv.len() < 2 || (argv.len() == 2 && (argv[1] == "-h" || argv[1] == "--help")) {
        usage(argv);
        return 1;
    }

    // An option that is the last argument has no value and is ignored.
    let mut arguments = argv[1..].iter();
    while let Some(argument) = arguments.next() {
        if argument == "-h" {
            if let Some(value) = arguments.next() {
                ip_address = value.as_bytes();
            }
        } else if argument == "-p" {
            if let Some(value) = arguments.next() {
                port = atoi(value.as_bytes());
            }
        } else if argument == "-r" {
            if let Some(value) = arguments.next() {
                // A negative size becomes one no memory can hold, as it
                // does when the C stores it in a `size_t`.
                response_size = atoi(value.as_bytes()) as usize;
            }
        } else {
            message = Some(argument.as_bytes());
        }
    }

    // An Intended difference: with no message the C goes on with a pointer
    // it never set.
    let Some(message) = message else {
        usage(argv);
        return 1;
    };

    if response_size > 0 {
        // The C's `malloc`: memory asked for and not touched.
        let mut response: Vec<u8> = Vec::new();
        if response.try_reserve_exact(response_size).is_err() {
            eprint(b"Failed to allocate memory for response: Cannot allocate memory\n");
            return 1;
        }

        if udp_send_receive(ip_address, port, message, &mut response, response_size) == -1 {
            return 1;
        }

        // `printf("%s\n")`: the answer up to its first NUL.
        let end = response
            .iter()
            .position(|&byte| byte == 0)
            .unwrap_or(response.len());
        print(&[&response[..end], b"\n"].concat());
    } else if udp_send(ip_address, port, message) == -1 {
        return 1;
    }

    0
}

#[cfg(test)]
mod tests {
    use super::atoi;

    #[test]
    fn atoi_reads_a_number_and_stops_at_what_is_not_one() {
        assert_eq!(atoi(b"41000"), 41000);
        assert_eq!(atoi(b" \t\n41000th"), 41000);
        assert_eq!(atoi(b"+41000"), 41000);
        assert_eq!(atoi(b"-24536"), -24536);
        assert_eq!(atoi(b"12 34"), 12);
    }

    #[test]
    fn atoi_reads_zero_where_there_is_no_number() {
        assert_eq!(atoi(b""), 0);
        assert_eq!(atoi(b"none"), 0);
        assert_eq!(atoi(b"-"), 0);
        assert_eq!(atoi(b"+-1"), 0);
        assert_eq!(atoi(b"- 1"), 0);
    }

    #[test]
    fn atoi_stops_at_the_ends_of_32_bits() {
        assert_eq!(atoi(b"2147483647"), i32::MAX);
        assert_eq!(atoi(b"2147483648"), i32::MAX);
        assert_eq!(atoi(b"99999999999"), i32::MAX);
        assert_eq!(atoi(b"-2147483648"), i32::MIN);
        assert_eq!(atoi(b"-99999999999"), i32::MIN);
    }
}
