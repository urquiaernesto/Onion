//! Port of `src/setState/setState.c`.

use std::ffi::OsString;
use std::os::unix::ffi::OsStrExt;

use onion_platform::stdio::print;
use onion_system::system::state::{MainUIState, write_mainui_state};
use onion_system::utils::apps::get_app_position;

/// The C library's `atoi` on the device, where a `long` has 32 bits: blanks,
/// a sign, then digits up to the first byte that is none, and a number too
/// large is the largest there is.
fn atoi(nptr: &[u8]) -> i32 {
    let mut bytes = nptr
        .iter()
        .copied()
        .skip_while(|byte| matches!(byte, b' ' | b'\t'..=b'\r'))
        .peekable();

    let negative = match bytes.peek() {
        Some(b'-') => {
            bytes.next();
            true
        }
        Some(b'+') => {
            bytes.next();
            false
        }
        _ => false,
    };

    let mut number: i64 = 0;
    for digit in bytes.take_while(u8::is_ascii_digit) {
        let digit = i64::from(digit - b'0');
        number = number * 10 + if negative { -digit } else { digit };
        number = number.clamp(i64::from(i32::MIN), i64::from(i32::MAX));
    }
    number as i32
}

pub fn main(argv: &[OsString]) -> i32 {
    if argv.len() < 2 {
        print(
            b"Usage: setState [N]\nN: 0 - main menu, 1 - recents, 2 - \
              favorites, 3 - games, 4 - expert, 5 - apps\n",
        );
        return 1;
    }

    let state = MainUIState::from_number(atoi(argv[1].as_bytes()));
    let (mut currpos, mut total) = (0, 10);

    if argv.len() == 3 {
        let position = get_app_position(argv[2].as_bytes());
        currpos = position.currpos;
        total = position.total;
    }

    // A number that is no tab is the C's `default:`, which does nothing.
    if let Some(state) = state {
        write_mainui_state(state, currpos, total);
    }

    0
}

#[cfg(test)]
mod tests {
    use super::atoi;

    #[test]
    fn atoi_reads_blanks_a_sign_and_digits() {
        assert_eq!(atoi(b"5"), 5);
        assert_eq!(atoi(b" \t\n\x0b\x0c\r42"), 42);
        assert_eq!(atoi(b"+2"), 2);
        assert_eq!(atoi(b"-17"), -17);
        assert_eq!(atoi(b"04"), 4);
    }

    #[test]
    fn atoi_stops_at_the_first_byte_that_is_no_digit() {
        assert_eq!(atoi(b"5abc"), 5);
        assert_eq!(atoi(b"1.9"), 1);
        assert_eq!(atoi(b"0x5"), 0);
        assert_eq!(atoi(b"3 4"), 3);
    }

    #[test]
    fn atoi_is_zero_with_no_digits() {
        assert_eq!(atoi(b""), 0);
        assert_eq!(atoi(b"abc"), 0);
        assert_eq!(atoi(b"+"), 0);
        assert_eq!(atoi(b"- 3"), 0);
        assert_eq!(atoi(b"++3"), 0);
    }

    #[test]
    fn atoi_stops_at_the_largest_and_smallest_numbers() {
        assert_eq!(atoi(b"2147483647"), i32::MAX);
        assert_eq!(atoi(b"2147483648"), i32::MAX);
        assert_eq!(atoi(b"4294967297"), i32::MAX);
        assert_eq!(atoi(b"99999999999999999999999999"), i32::MAX);
        assert_eq!(atoi(b"-2147483648"), i32::MIN);
        assert_eq!(atoi(b"-99999999999999999999999999"), i32::MIN);
    }
}
