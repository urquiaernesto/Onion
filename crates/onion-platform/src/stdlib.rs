//! What the C gets from `<stdlib.h>` and Rust's library does not give the
//! same way.

use std::ffi::OsStr;
use std::io;
use std::os::unix::ffi::OsStrExt;
use std::os::unix::process::{CommandExt, ExitStatusExt};
use std::process::Command;

/// The shell the C library runs a command with, for `system` and `popen`:
/// `/bin/sh` named `sh`, given `-c` and the command.
pub(crate) fn sh_c(command: &[u8]) -> Command {
    let mut shell = Command::new("/bin/sh");
    shell.arg0("sh").arg("-c").arg(OsStr::from_bytes(command));
    shell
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
    let mut shell = sh_c(command);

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

/// The C library's `exit`: writes out what stdout still holds and ends the
/// program with `status`, as the entry point does when the program returns.
pub fn exit(status: i32) -> ! {
    crate::stdio::flush();
    std::process::exit(status)
}

/// The C library's `atoi` on the device, where a `long` has 32 bits: blanks,
/// a sign, then digits up to the first byte that is none, and a number too
/// large is the largest there is.
pub fn atoi(nptr: &[u8]) -> i32 {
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
