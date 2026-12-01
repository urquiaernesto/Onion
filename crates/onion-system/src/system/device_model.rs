//! Replaces `src/common/system/device_model.h`, as far as a Port has needed
//! it: `getDeviceModel` and the two models. `getDeviceSerial` arrives with
//! the first Port that calls it.

use std::fs::File;
use std::io::{BufReader, Read};
use std::path::Path;

pub const MIYOO283: i32 = 283;
pub const MIYOO354: i32 = 354;

const DEVICE_MODEL_PATH: &str = "/tmp/deviceModel";

/// The C's `getDeviceModel`, with the `DEVICE_ID` it sets as its result: the
/// number at the start of `/tmp/deviceModel`, or 0 when there is none.
pub fn get_device_model() -> i32 {
    read_device_model(Path::new(DEVICE_MODEL_PATH))
}

/// The C's `file_get(fp, path, "%d", &DEVICE_ID)` on a `DEVICE_ID` that is
/// still 0: when the file opens, `fscanf` reads blanks, a sign and digits
/// from it, as far as they go. A number too large is the largest there is,
/// as glibc's `%d` gives it where a `long` has 32 bits.
fn read_device_model(path: &Path) -> i32 {
    let Ok(file) = File::open(path) else {
        return 0;
    };
    // A read that fails ends the text, as the end of the file does.
    let mut bytes = BufReader::new(file)
        .bytes()
        .map_while(Result::ok)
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
    // `fscanf` stores nothing when it found no digit; `DEVICE_ID` stays 0.
    number as i32
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::test_dir::TestDir;
    use std::fs;

    fn model_in(test: &str, contents: &[u8]) -> i32 {
        let dir = TestDir::new(test);
        let path = dir.path().join("deviceModel");
        fs::write(&path, contents).unwrap();
        read_device_model(&path)
    }

    #[test]
    fn the_models_as_the_boot_script_writes_them() {
        assert_eq!(model_in("model-354", b"354\n"), MIYOO354);
        assert_eq!(model_in("model-283", b"283"), MIYOO283);
    }

    #[test]
    fn blanks_and_a_sign_come_before_the_number() {
        assert_eq!(model_in("model-blanks", b" \n\t+354"), 354);
        assert_eq!(model_in("model-minus", b"-354"), -354);
    }

    #[test]
    fn the_number_ends_at_the_first_byte_that_is_no_digit() {
        assert_eq!(model_in("model-trailing", b"0354abc"), 354);
        assert_eq!(model_in("model-hex", b"0x162"), 0);
    }

    #[test]
    fn a_number_too_large_is_the_largest_there_is() {
        assert_eq!(model_in("model-large", b"4294967650"), i32::MAX);
        assert_eq!(model_in("model-small", b"-4294967650"), i32::MIN);
    }

    #[test]
    fn without_a_number_the_model_is_zero() {
        assert_eq!(model_in("model-empty", b""), 0);
        assert_eq!(model_in("model-text", b"Miyoo"), 0);
        assert_eq!(model_in("model-sign", b"+ 354"), 0);
    }

    #[test]
    fn without_a_file_the_model_is_zero() {
        let dir = TestDir::new("model-missing");
        assert_eq!(read_device_model(&dir.path().join("nowhere")), 0);
        assert_eq!(read_device_model(dir.path()), 0);
    }
}
