//! The C's `stdout` and `stderr` for the Ports, and the one conversion of
//! `sscanf` a Port has needed so far.
//!
//! Rust's own `println!` writes each line as it comes and panics when a write
//! fails. The C does neither, and scripts can tell: output to a pipe or a
//! file leaves in whole buffers, the last one when the program ends, and a
//! failed write is not an error anybody sees. This module writes that way.
//!
//! It also has the C's `popen` for reading a command's output, with `fgets`
//! and `pclose`.

use std::ffi::OsStr;
use std::fs::File;
use std::io::{self, BufRead, BufReader, IsTerminal, Write};
use std::os::fd::AsFd;
use std::os::unix::ffi::OsStrExt;
use std::os::unix::fs::MetadataExt;
use std::os::unix::process::{CommandExt, ExitStatusExt};
use std::process::{Child, ChildStdout, Command, Stdio};
use std::sync::{LazyLock, Mutex, MutexGuard, PoisonError};

/// glibc's `BUFSIZ`: the buffer of a stream whose file names no smaller
/// block size of its own.
const BUFSIZ: usize = 8192;

static STDOUT: LazyLock<Mutex<Stream<File>>> = LazyLock::new(|| Mutex::new(open_stdout()));

/// Writes to stdout as the C's `printf` does.
pub fn print(bytes: &[u8]) {
    stdout().put(bytes);
}

/// Writes to stderr as the C's `fprintf(stderr, ...)` does: at once.
pub fn eprint(bytes: &[u8]) {
    let _ = io::stderr().write_all(bytes);
}

/// Writes out what stdout still holds, as the C library does when a program
/// ends. The entry point calls it.
pub(crate) fn flush() {
    stdout().flush();
}

fn stdout() -> MutexGuard<'static, Stream<File>> {
    STDOUT.lock().unwrap_or_else(PoisonError::into_inner)
}

/// glibc sizes the buffer after the file behind the stream, and writes a
/// terminal line by line.
fn open_stdout() -> Stream<File> {
    let stdout = io::stdout();
    let sink = stdout.as_fd().try_clone_to_owned().ok().map(File::from);
    let capacity = sink
        .as_ref()
        .and_then(|file| file.metadata().ok())
        .and_then(|metadata| usize::try_from(metadata.blksize()).ok())
        .filter(|&block| block > 0 && block < BUFSIZ)
        .unwrap_or(BUFSIZ);
    Stream::new(sink, capacity, stdout.is_terminal())
}

/// The C library's `popen(command, "r")`: runs `command` with `sh -c`, its
/// stdout a pipe this reads, its stdin and stderr the caller's.
///
/// `None` when the shell could not be started. The C library may instead
/// start a child that fails to run the shell: that pipe then gives nothing
/// to read, and what the caller sees is a command with no output.
///
/// The command is bytes with no NUL in it, as a C string is.
pub fn popen(command: &[u8]) -> Option<Pipe> {
    let mut child = Command::new("/bin/sh")
        .arg0("sh")
        .arg("-c")
        .arg(OsStr::from_bytes(command))
        .stdout(Stdio::piped())
        .spawn()
        .ok()?;
    let output = BufReader::new(child.stdout.take()?);
    Some(Pipe { child, output })
}

/// A command started by [`popen`], whose output is read with
/// [`Pipe::fgets`] and which is waited for with [`Pipe::pclose`].
pub struct Pipe {
    child: Child,
    output: BufReader<ChildStdout>,
}

impl Pipe {
    /// The C's `fgets` with a buffer of `size` bytes: up to `size - 1`
    /// bytes, ending after the first newline. `None` at the end of the
    /// output with nothing read, or when a read fails, as `fgets` returns
    /// `NULL` for both. The bytes are as they came, NUL included: a C caller
    /// that took them as a string would stop at the first.
    pub fn fgets(&mut self, size: usize) -> Option<Vec<u8>> {
        let mut line = Vec::new();
        let room = u64::try_from(size.saturating_sub(1)).unwrap_or(u64::MAX);
        match io::Read::take(&mut self.output, room).read_until(b'\n', &mut line) {
            Ok(0) | Err(_) => None,
            Ok(_) => Some(line),
        }
    }

    /// The C's `pclose`: closes the pipe, waits for the command and returns
    /// its status as `wait` reports it, or `-1` when it cannot be waited
    /// for.
    pub fn pclose(self) -> i32 {
        let Pipe { mut child, output } = self;
        drop(output);
        child.wait().map_or(-1, |status| status.into_raw())
    }
}

/// A buffered output stream that behaves like a C `FILE`.
struct Stream<W> {
    /// `None` when there is nowhere to write: output is dropped.
    sink: Option<W>,
    buffer: Vec<u8>,
    capacity: usize,
    line_buffered: bool,
}

impl<W: Write> Stream<W> {
    fn new(sink: Option<W>, capacity: usize, line_buffered: bool) -> Self {
        Stream {
            sink,
            buffer: Vec::with_capacity(capacity),
            capacity,
            line_buffered,
        }
    }

    fn put(&mut self, bytes: &[u8]) {
        // A line-buffered stream writes at once everything up to the last
        // newline it is given.
        let line_end = match bytes.iter().rposition(|&byte| byte == b'\n') {
            Some(newline) if self.line_buffered => newline + 1,
            _ => 0,
        };
        let (lines, rest) = bytes.split_at(line_end);
        if !lines.is_empty() {
            self.fill(lines);
            self.flush();
        }
        self.fill(rest);
    }

    /// A full buffer is written when the next byte arrives, not before.
    fn fill(&mut self, mut bytes: &[u8]) {
        while !bytes.is_empty() {
            if self.buffer.len() == self.capacity {
                self.flush();
            }
            let room = self.capacity - self.buffer.len();
            let (now, later) = bytes.split_at(room.min(bytes.len()));
            self.buffer.extend_from_slice(now);
            bytes = later;
        }
    }

    /// The C does not check `printf`: when the write fails, the output is
    /// lost and the program goes on.
    fn flush(&mut self) {
        if let Some(sink) = &mut self.sink {
            let _ = sink.write_all(&self.buffer);
        }
        self.buffer.clear();
    }
}

/// What glibc's `printf` prints for a `%s` that may be `NULL`, as `argv[0]`
/// is when a program is started with no arguments at all: `(null)`.
pub fn or_null(s: Option<&OsStr>) -> &[u8] {
    s.map_or(b"(null)", OsStr::as_bytes)
}

/// The C's `sscanf(s, "%x", &n) == 1` with glibc on the device: blanks, a
/// sign, `0x` or `0X`, then hex digits up to the first byte that is none.
///
/// `None` is a text with no digit, where the C leaves `n` as it was. A
/// number past 32 bits is the largest there is, and a negative one wraps
/// around, as `strtoul` makes them: `-1` is `0xffffffff`.
pub fn sscanf_hex(s: &[u8]) -> Option<u32> {
    let mut bytes = s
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

    // A `0` is a digit already: `0x` with nothing after it is zero.
    let mut digits = false;
    if bytes.peek() == Some(&b'0') {
        bytes.next();
        digits = true;
        if matches!(bytes.peek(), Some(b'x' | b'X')) {
            bytes.next();
        }
    }

    let mut number: u64 = 0;
    while let Some(digit) = bytes.peek().and_then(|byte| char::from(*byte).to_digit(16)) {
        bytes.next();
        digits = true;
        number = (number * 16 + u64::from(digit)).min(u64::from(u32::MAX) + 1);
    }

    if !digits {
        return None;
    }
    match u32::try_from(number) {
        Ok(number) if negative => Some(number.wrapping_neg()),
        Ok(number) => Some(number),
        Err(_) => Some(u32::MAX),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::cell::RefCell;
    use std::rc::Rc;

    /// Keeps every write it receives, as text, and fails the first
    /// `failures` of them.
    #[derive(Clone, Default)]
    struct Written {
        writes: Rc<RefCell<Vec<String>>>,
        failures: Rc<RefCell<usize>>,
    }

    impl Written {
        fn writes(&self) -> Vec<String> {
            self.writes.borrow().clone()
        }
    }

    impl Write for Written {
        fn write(&mut self, bytes: &[u8]) -> io::Result<usize> {
            if *self.failures.borrow() > 0 {
                *self.failures.borrow_mut() -= 1;
                return Err(io::Error::from(io::ErrorKind::StorageFull));
            }
            self.writes
                .borrow_mut()
                .push(String::from_utf8(bytes.to_vec()).unwrap());
            Ok(bytes.len())
        }

        fn flush(&mut self) -> io::Result<()> {
            Ok(())
        }
    }

    #[test]
    fn output_to_a_pipe_or_a_file_waits_for_the_program_to_end() {
        let written = Written::default();
        let mut stream = Stream::new(Some(written.clone()), 4096, false);

        stream.put(b"first line\n");
        stream.put(b"second line\n");
        assert_eq!(written.writes(), Vec::<String>::new());

        stream.flush();
        assert_eq!(written.writes(), ["first line\nsecond line\n"]);
    }

    #[test]
    fn more_output_than_the_buffer_holds_leaves_one_full_buffer_at_a_time() {
        let written = Written::default();
        let mut stream = Stream::new(Some(written.clone()), 8, false);

        stream.put(b"abcdefghijklmnop");
        assert_eq!(written.writes(), ["abcdefgh"]);

        stream.put(b"qrst");
        assert_eq!(written.writes(), ["abcdefgh", "ijklmnop"]);

        stream.flush();
        assert_eq!(written.writes(), ["abcdefgh", "ijklmnop", "qrst"]);
    }

    #[test]
    fn output_to_a_terminal_leaves_at_each_newline() {
        let written = Written::default();
        let mut stream = Stream::new(Some(written.clone()), 1024, true);

        stream.put(b"no newline yet");
        assert_eq!(written.writes(), Vec::<String>::new());

        stream.put(b", now\nand more");
        assert_eq!(written.writes(), ["no newline yet, now\n"]);

        stream.flush();
        assert_eq!(written.writes(), ["no newline yet, now\n", "and more"]);
    }

    #[test]
    fn a_failed_write_loses_that_output_and_nothing_else() {
        let written = Written::default();
        *written.failures.borrow_mut() = 1;
        let mut stream = Stream::new(Some(written.clone()), 4096, false);

        stream.put(b"lost\n");
        stream.flush();
        stream.put(b"kept\n");
        stream.flush();

        assert_eq!(written.writes(), ["kept\n"]);
    }

    #[test]
    fn a_command_is_read_line_by_line_as_fgets_reads_it() {
        let mut pipe = popen(b"printf 'first\\nsecond\\nno newline'").unwrap();

        assert_eq!(pipe.fgets(255).as_deref(), Some(&b"first\n"[..]));
        assert_eq!(pipe.fgets(255).as_deref(), Some(&b"second\n"[..]));
        assert_eq!(pipe.fgets(255).as_deref(), Some(&b"no newline"[..]));
        assert_eq!(pipe.fgets(255), None);
        assert_eq!(pipe.pclose(), 0);
    }

    #[test]
    fn a_line_longer_than_the_buffer_comes_in_pieces_of_one_byte_less() {
        let mut pipe = popen(b"echo abcdefgh").unwrap();

        assert_eq!(pipe.fgets(4).as_deref(), Some(&b"abc"[..]));
        assert_eq!(pipe.fgets(4).as_deref(), Some(&b"def"[..]));
        assert_eq!(pipe.fgets(4).as_deref(), Some(&b"gh\n"[..]));
        assert_eq!(pipe.fgets(4), None);
    }

    #[test]
    fn bytes_are_read_as_they_are_nul_included() {
        let mut pipe = popen(b"printf 'a\\000b\\351\\n'").unwrap();

        assert_eq!(pipe.fgets(255).as_deref(), Some(&b"a\0b\xe9\n"[..]));
    }

    #[test]
    fn the_command_is_run_by_a_shell_called_sh_and_its_status_comes_back_from_pclose() {
        let mut pipe = popen(b"echo \"$0\"; exit 3").unwrap();

        assert_eq!(pipe.fgets(255).as_deref(), Some(&b"sh\n"[..]));
        assert_eq!(pipe.pclose(), 3 << 8);
    }

    #[test]
    fn a_command_with_no_output_gives_nothing_to_read() {
        let mut pipe = popen(b"true").unwrap();

        assert_eq!(pipe.fgets(255), None);
    }

    #[test]
    fn with_nowhere_to_write_output_is_dropped() {
        let mut stream = Stream::<Written>::new(None, 4, false);

        stream.put(b"more than the buffer holds");
        stream.flush();

        assert!(stream.buffer.is_empty());
    }

    #[test]
    fn sscanf_hex_reads_hex_digits_in_either_case() {
        assert_eq!(sscanf_hex(b"21"), Some(0x21));
        assert_eq!(sscanf_hex(b"B9"), Some(0xb9));
        assert_eq!(sscanf_hex(b"0c"), Some(0x0c));
        assert_eq!(sscanf_hex(b"DeadBeef"), Some(0xdead_beef));
    }

    #[test]
    fn sscanf_hex_takes_blanks_a_sign_and_0x_first() {
        assert_eq!(sscanf_hex(b" \t\n\x0b\x0c\r21"), Some(0x21));
        assert_eq!(sscanf_hex(b"0x21"), Some(0x21));
        assert_eq!(sscanf_hex(b"0X21"), Some(0x21));
        assert_eq!(sscanf_hex(b"+02"), Some(0x02));
        assert_eq!(sscanf_hex(b"-0x10"), Some(0xffff_fff0));
        assert_eq!(sscanf_hex(b"-1"), Some(0xffff_ffff));
    }

    #[test]
    fn sscanf_hex_stops_at_the_first_byte_that_is_no_digit() {
        assert_eq!(sscanf_hex(b"21zz"), Some(0x21));
        assert_eq!(sscanf_hex(b"21 22"), Some(0x21));
        assert_eq!(sscanf_hex(b"1g"), Some(1));
        assert_eq!(sscanf_hex(b"0xg"), Some(0));
        assert_eq!(sscanf_hex(b"0x"), Some(0));
        assert_eq!(sscanf_hex(b"21\xe9"), Some(0x21));
    }

    #[test]
    fn sscanf_hex_reads_nothing_without_a_digit() {
        assert_eq!(sscanf_hex(b""), None);
        assert_eq!(sscanf_hex(b"zz"), None);
        assert_eq!(sscanf_hex(b"+"), None);
        assert_eq!(sscanf_hex(b"-"), None);
        assert_eq!(sscanf_hex(b"+ 02"), None);
        assert_eq!(sscanf_hex(b"x21"), None);
        assert_eq!(sscanf_hex(b"\xe9"), None);
    }

    #[test]
    fn sscanf_hex_makes_a_number_past_32_bits_the_largest() {
        assert_eq!(sscanf_hex(b"ffffffff"), Some(u32::MAX));
        assert_eq!(sscanf_hex(b"100000000"), Some(u32::MAX));
        assert_eq!(sscanf_hex(b"ffffffffffffffffffffffff"), Some(u32::MAX));
        assert_eq!(sscanf_hex(b"-100000000"), Some(u32::MAX));
        assert_eq!(sscanf_hex(b"-ffffffff"), Some(1));
    }

    #[test]
    fn a_missing_string_prints_as_null() {
        assert_eq!(or_null(None), b"(null)");
        assert_eq!(or_null(Some(OsStr::new("axp"))), b"axp");
    }
}
