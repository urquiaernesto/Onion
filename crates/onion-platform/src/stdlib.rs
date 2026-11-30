//! What the C gets from `<stdlib.h>` and Rust's library does not give the
//! same way.

use std::ffi::OsStr;
use std::io;
use std::os::unix::ffi::OsStrExt;
use std::os::unix::process::{CommandExt, ExitStatusExt};
use std::process::Command;

/// The C library's `atoi` as the device has it: the number at the start of
/// `text`, after any blanks and one sign, up to the first byte that is not a
/// digit. `0` when there is no number.
///
/// A number too large for 32 bits comes back as the largest or the smallest
/// there is: the device's `atoi` is `strtol`, whose `long` has 32 bits.
pub fn atoi(text: &[u8]) -> i32 {
    // The blanks of `isspace` in the C locale.
    let blanks = text
        .iter()
        .take_while(|byte| matches!(byte, b' ' | b'\t'..=b'\r'))
        .count();
    let (negative, digits) = match &text[blanks..] {
        [b'-', digits @ ..] => (true, digits),
        [b'+', digits @ ..] => (false, digits),
        digits => (false, digits),
    };
    let mut number: i32 = 0;
    for digit in digits.iter().take_while(|byte| byte.is_ascii_digit()) {
        let digit = i32::from(digit - b'0');
        // Counted below zero when negative, where there is room for one more.
        number = number.saturating_mul(10);
        number = if negative {
            number.saturating_sub(digit)
        } else {
            number.saturating_add(digit)
        };
    }
    number
}

/// The C library's `system`: runs `command` with `sh -c` and waits for it.
///
/// Returns what `system` returns, the status as `wait` reports it: `0` when
/// the command ended well, `status >> 8` being its exit status otherwise,
/// and `-1` when the shell could not be started.
///
/// As in the C library, the caller ignores `SIGINT` and `SIGQUIT` while it
/// waits: the interrupt a person types reaches both and is meant for the
/// command. The command gets the two signals as the caller had them. The C
/// library also holds back `SIGCHLD` meanwhile; this does not, and no Port
/// handles that signal.
///
/// The command is bytes with no NUL in it, as a C string is. stdout is not
/// written out first, which the C library does not do either.
pub fn system(command: &[u8]) -> i32 {
    let mut shell = Command::new("/bin/sh");
    shell.arg0("sh").arg("-c").arg(OsStr::from_bytes(command));

    let ignored = Ignored::new([libc::SIGINT, libc::SIGQUIT]);
    let before = ignored.before;
    // SAFETY: the closure runs in the child between `fork` and `exec`,
    // where only async-signal-safe functions may be called. It calls
    // `sigaction` alone, which is one, and touches no memory but its own
    // copies of the saved actions.
    unsafe {
        shell.pre_exec(move || {
            for (signal, action) in before {
                set_action(signal, &action)?;
            }
            Ok(())
        });
    }
    let status = shell.status();
    drop(ignored);

    status.map_or(-1, |status| status.into_raw())
}

/// Signals that are ignored for as long as this lives, and get back the
/// action they had when it is dropped.
struct Ignored {
    before: [(libc::c_int, libc::sigaction); 2],
}

impl Ignored {
    fn new(signals: [libc::c_int; 2]) -> Self {
        Ignored {
            before: signals.map(|signal| (signal, ignore(signal))),
        }
    }
}

impl Drop for Ignored {
    fn drop(&mut self) {
        for (signal, action) in &self.before {
            let _ = set_action(*signal, action);
        }
    }
}

/// Makes the process ignore `signal` and returns the action it had.
fn ignore(signal: libc::c_int) -> libc::sigaction {
    // SAFETY: `sigaction` is a struct of integers and a nullable pointer,
    // for which all zeroes is a value: no flags, an empty mask.
    let mut ignore: libc::sigaction = unsafe { std::mem::zeroed() };
    ignore.sa_sigaction = libc::SIG_IGN;
    // SAFETY: as above.
    let mut before: libc::sigaction = unsafe { std::mem::zeroed() };
    // SAFETY: both pointers are to values that live through the call, and
    // `SIG_IGN` installs no function that could run. When the call fails
    // `before` stays zeroed, which is the default action: for a signal
    // number that is valid, it does not fail.
    unsafe { libc::sigaction(signal, &ignore, &mut before) };
    before
}

fn set_action(signal: libc::c_int, action: &libc::sigaction) -> io::Result<()> {
    // SAFETY: `action` points to a value that lives through the call. It is
    // an action this process already had for this signal, saved by
    // `ignore`, so the handler it names, if any, is still valid.
    if unsafe { libc::sigaction(signal, action, std::ptr::null_mut()) } == 0 {
        Ok(())
    } else {
        Err(io::Error::last_os_error())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::{Mutex, MutexGuard, PoisonError};

    /// The actions of signals belong to the whole process: the tests that
    /// look at them run one at a time.
    static SIGNALS: Mutex<()> = Mutex::new(());

    fn signals() -> MutexGuard<'static, ()> {
        SIGNALS.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// What the process does with `signal` now: `SIG_DFL`, `SIG_IGN` or a
    /// handler.
    fn action(signal: libc::c_int) -> libc::sighandler_t {
        // SAFETY: all zeroes is a value of `sigaction`, and with no new
        // action the call only writes the current one to `current`.
        unsafe {
            let mut current: libc::sigaction = std::mem::zeroed();
            libc::sigaction(signal, std::ptr::null(), &mut current);
            current.sa_sigaction
        }
    }

    #[test]
    fn atoi_reads_the_number_a_text_starts_with() {
        assert_eq!(atoi(b"1"), 1);
        assert_eq!(atoi(b"767"), 767);
        assert_eq!(atoi(b"0012"), 12);
        assert_eq!(atoi(b"12abc"), 12);
        assert_eq!(atoi(b"1.9"), 1);
        assert_eq!(atoi(b"1 2"), 1);
    }

    #[test]
    fn atoi_skips_blanks_and_takes_one_sign() {
        assert_eq!(atoi(b" \t\n\x0b\x0c\r42"), 42);
        assert_eq!(atoi(b"+42"), 42);
        assert_eq!(atoi(b"-42"), -42);
        assert_eq!(atoi(b"  -42"), -42);
        assert_eq!(atoi(b"--42"), 0);
        assert_eq!(atoi(b"+-42"), 0);
        assert_eq!(atoi(b"- 42"), 0);
    }

    #[test]
    fn atoi_is_zero_when_there_is_no_number() {
        assert_eq!(atoi(b""), 0);
        assert_eq!(atoi(b"abc"), 0);
        assert_eq!(atoi(b"-"), 0);
        assert_eq!(atoi(b"\xff\xfe"), 0);
        assert_eq!(atoi(b"\xa01"), 0);
    }

    #[test]
    fn atoi_stops_at_the_ends_of_32_bits() {
        assert_eq!(atoi(b"2147483647"), i32::MAX);
        assert_eq!(atoi(b"2147483648"), i32::MAX);
        assert_eq!(atoi(b"-2147483648"), i32::MIN);
        assert_eq!(atoi(b"-2147483649"), i32::MIN);
        assert_eq!(atoi(b"99999999999999999999999999"), i32::MAX);
        assert_eq!(atoi(b"-99999999999999999999999999"), i32::MIN);
    }

    #[test]
    fn the_exit_status_of_the_command_comes_back_as_wait_reports_it() {
        let _signals = signals();
        assert_eq!(system(b"exit 0"), 0);
        assert_eq!(system(b"exit 3"), 3 << 8);
        assert_eq!(system(b"no-such-command-anywhere 2> /dev/null"), 127 << 8);
    }

    #[test]
    fn a_command_killed_by_a_signal_comes_back_as_that_signal() {
        let _signals = signals();
        assert_eq!(system(b"kill -KILL $$"), libc::SIGKILL);
    }

    #[test]
    fn the_command_is_read_by_a_shell_that_is_called_sh() {
        let _signals = signals();
        assert_eq!(system(b"[ \"$0\" = sh ] && [ $((6 * 7)) = 42 ]"), 0);
    }

    #[test]
    fn the_command_is_bytes_and_need_not_be_utf8() {
        let _signals = signals();
        assert_eq!(system(b"[ \"$(printf '\\351')\" = '\xe9' ]"), 0);
    }

    #[test]
    fn an_interrupt_while_the_command_runs_does_not_reach_the_caller() {
        let _signals = signals();
        // The command interrupts the process that waits for it, twice, and
        // gives the signals time to arrive. A caller they reached would be
        // gone, and the tests with it.
        let status = system(b"kill -INT $PPID && kill -QUIT $PPID && sleep 1; exit 7");

        assert_eq!(status, 7 << 8);
    }

    #[test]
    fn the_caller_has_its_signals_back_when_the_command_ends() {
        let _signals = signals();
        let before = [action(libc::SIGINT), action(libc::SIGQUIT)];

        system(b"exit 0");

        assert_eq!([action(libc::SIGINT), action(libc::SIGQUIT)], before);
    }

    #[test]
    fn the_command_gets_the_signals_as_the_caller_had_them() {
        let _signals = signals();
        // A shell that interrupts itself dies from the signal, unless it
        // was started with the signal ignored.
        let interrupts_itself = b"kill -INT $$; exit 5";
        assert_eq!(system(interrupts_itself), libc::SIGINT);

        let ignored = Ignored::new([libc::SIGINT, libc::SIGQUIT]);
        let status = system(interrupts_itself);
        drop(ignored);

        assert_eq!(status, 5 << 8);
    }
}
