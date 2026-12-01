//! What the C gets from `<string.h>` and Rust's library does not give the
//! same way.

use std::io;

/// The C library's `strerror`: the text that names an `errno`, as glibc on
/// the device has it.
pub fn strerror(errnum: i32) -> String {
    // Rust takes the text from the same C library, and adds the number.
    let text = io::Error::from_raw_os_error(errnum).to_string();
    match text.strip_suffix(&format!(" (os error {errnum})")) {
        Some(name) => name.to_owned(),
        None => text,
    }
}

/// The C's `strlen` of a string made of `s`: the bytes before its first
/// NUL, or all of them when it has none.
pub fn strlen(s: &[u8]) -> usize {
    s.iter().position(|&byte| byte == 0).unwrap_or(s.len())
}

#[cfg(test)]
mod tests {
    use super::*;
    use rustix::io::Errno;

    #[test]
    fn strerror_names_an_errno_as_the_c_library_does() {
        assert_eq!(
            strerror(Errno::NOENT.raw_os_error()),
            "No such file or directory"
        );
        assert_eq!(strerror(Errno::BADF.raw_os_error()), "Bad file descriptor");
        assert_eq!(strerror(Errno::INVAL.raw_os_error()), "Invalid argument");
    }

    #[test]
    fn strlen_stops_at_the_first_nul() {
        assert_eq!(strlen(b"abc\0def\0"), 3);
        assert_eq!(strlen(b"\0abc"), 0);
        assert_eq!(strlen(b"abc"), 3);
        assert_eq!(strlen(b""), 0);
    }
}
