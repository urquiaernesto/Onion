//! Replaces `src/common/utils/log.c` and `log.h`: debug lines on stderr and,
//! once the program has named its log, in a file under the logs folder.
//!
//! The C compiles its debug lines in only with `LOG_DEBUG`. Here that is the
//! `log-debug` feature, which `make dev` turns on.

use std::ffi::OsString;
use std::fmt;
use std::fs;
use std::io::Write;
use std::os::unix::ffi::OsStringExt;
use std::path::{Path, PathBuf};
use std::sync::{Mutex, PoisonError};

/// Whether `print_debug!` and `printf_debug!` log anything.
pub const LOG_DEBUG: bool = cfg!(feature = "log-debug");

const LOGS_DIR: &str = "/mnt/SDCARD/.tmp_update/logs";

/// The C keeps the whole path in 64 bytes and writes at most 62 characters
/// of it, 29 of which are the logs folder.
const FILE_NAME_LIMIT: usize = 33;

static LOG: Mutex<Log> = Mutex::new(Log { path: None });

struct Log {
    path: Option<PathBuf>,
}

impl Log {
    fn set_name(&mut self, logs_dir: &Path, log_name: &str) {
        let mut file_name = format!("{log_name}.log").into_bytes();
        file_name.truncate(FILE_NAME_LIMIT);
        self.path = Some(logs_dir.join(OsString::from_vec(file_name)));
        // The C runs `mkdir -p` and does not look at how it ended.
        let _ = fs::create_dir_all(logs_dir);
    }

    fn debug(&self, file_path: &str, line: u32, message: fmt::Arguments<'_>) {
        let log_message = format!("{file_path}:{line}>\t{message}");
        // stderr is log too: a failed write is nobody's error.
        let _ = std::io::stderr().write_all(log_message.as_bytes());

        let Some(path) = &self.path else { return };
        if let Ok(mut file) = fs::OpenOptions::new()
            .read(true)
            .append(true)
            .create(true)
            .open(path)
        {
            let _ = file.write_all(log_message.as_bytes());
            let _ = file.sync_all();
        }
    }
}

/// Names the program's log file, `<log_name>.log` in the logs folder, and
/// creates that folder. Until it is called, debug lines go to stderr alone.
pub fn log_set_name(log_name: &str) {
    lock().set_name(Path::new(LOGS_DIR), log_name);
}

/// Logs one message as `<file_path>:<line>>\t<message>`, on stderr and in the
/// named log file. The message brings its own newline.
pub fn log_debug(file_path: &str, line: u32, message: fmt::Arguments<'_>) {
    lock().debug(file_path, line, message);
}

fn lock() -> std::sync::MutexGuard<'static, Log> {
    LOG.lock().unwrap_or_else(PoisonError::into_inner)
}

/// Logs a message and a newline, when the `log-debug` feature is on. When it
/// is off the message is not even evaluated, as with the C macro.
#[macro_export]
macro_rules! print_debug {
    ($message:expr) => {
        if $crate::utils::log::LOG_DEBUG {
            $crate::utils::log::log_debug(file!(), line!(), format_args!("{}\n", $message));
        }
    };
}

/// Logs a formatted message, when the `log-debug` feature is on.
#[macro_export]
macro_rules! printf_debug {
    ($($format:tt)*) => {
        if $crate::utils::log::LOG_DEBUG {
            $crate::utils::log::log_debug(file!(), line!(), format_args!($($format)*));
        }
    };
}

#[cfg(test)]
mod tests {
    use super::*;

    /// An empty folder of the test's own, removed when the test ends.
    struct LogsDir(PathBuf);

    impl LogsDir {
        fn new(test: &str) -> Self {
            let dir = std::env::temp_dir()
                .join(format!("onion-log-{}-{test}", std::process::id()))
                .join("logs");
            let _ = fs::remove_dir_all(&dir);
            LogsDir(dir)
        }

        fn files(&self) -> Vec<String> {
            let mut names: Vec<String> = fs::read_dir(&self.0)
                .unwrap()
                .map(|entry| entry.unwrap().file_name().into_string().unwrap())
                .collect();
            names.sort();
            names
        }
    }

    impl Drop for LogsDir {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(self.0.parent().unwrap());
        }
    }

    #[test]
    fn naming_the_log_creates_the_logs_folder_and_no_file() {
        let dir = LogsDir::new("naming");
        let mut log = Log { path: None };

        log.set_name(&dir.0, "keymon");

        assert!(dir.0.is_dir());
        assert_eq!(dir.files(), Vec::<String>::new());
    }

    #[test]
    fn a_line_reaches_the_named_log_as_file_line_tab_message() {
        let dir = LogsDir::new("format");
        let mut log = Log { path: None };
        log.set_name(&dir.0, "keymon");

        log.debug("keymon.c", 436, format_args!("Initialized {}\n", "keymon"));

        assert_eq!(
            fs::read_to_string(dir.0.join("keymon.log")).unwrap(),
            "keymon.c:436>\tInitialized keymon\n"
        );
    }

    #[test]
    fn lines_are_appended_to_what_the_log_already_holds() {
        let dir = LogsDir::new("append");
        let mut log = Log { path: None };
        log.set_name(&dir.0, "batmon");
        fs::write(dir.0.join("batmon.log"), "from an earlier run\n").unwrap();

        log.debug("batmon.c", 1, format_args!("one\n"));
        log.debug("batmon.c", 2, format_args!("two\n"));

        assert_eq!(
            fs::read_to_string(dir.0.join("batmon.log")).unwrap(),
            "from an earlier run\nbatmon.c:1>\tone\nbatmon.c:2>\ttwo\n"
        );
    }

    #[test]
    fn a_log_with_no_name_writes_no_file() {
        let dir = LogsDir::new("unnamed");
        fs::create_dir_all(&dir.0).unwrap();
        let log = Log { path: None };

        log.debug("tree.c", 1, format_args!("only on stderr\n"));

        assert_eq!(dir.files(), Vec::<String>::new());
    }

    #[test]
    fn a_name_too_long_for_the_c_is_cut_where_the_c_cuts_it() {
        let dir = LogsDir::new("long");
        let mut log = Log { path: None };

        log.set_name(&dir.0, "a-name-of-forty-characters-0123456789abc");
        log.debug("x.c", 1, format_args!("line\n"));

        assert_eq!(dir.files(), ["a-name-of-forty-characters-012345"]);
    }

    #[test]
    fn the_debug_macros_evaluate_nothing_unless_log_debug_is_on() {
        let mut evaluated = 0;

        print_debug!({
            evaluated += 1;
            "message"
        });
        printf_debug!("{}\n", {
            evaluated += 1;
            "message"
        });

        assert_eq!(evaluated, if cfg!(feature = "log-debug") { 2 } else { 0 });
    }
}
