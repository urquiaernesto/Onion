//! Replaces `src/common/utils/file.c` and `file.h`, as far as a Port has
//! needed them: `is_file`, `is_dir` and `file_put_sync`. The rest of the file
//! arrives with the first Port that calls it.

use std::fs;
use std::io::Write;
use std::path::Path;

/// Whether the path names a regular file, looked at through links.
pub fn is_file(file_path: impl AsRef<Path>) -> bool {
    fs::metadata(file_path).is_ok_and(|metadata| metadata.is_file())
}

/// Whether the path names a directory, looked at through links.
pub fn is_dir(file_path: impl AsRef<Path>) -> bool {
    fs::metadata(file_path).is_ok_and(|metadata| metadata.is_dir())
}

/// The C's `file_put_sync` macro: replaces what the file holds and has it
/// reach the disk before returning. When the file cannot be opened nothing
/// happens, and nobody is told.
pub fn file_put_sync(path: impl AsRef<Path>, contents: &[u8]) {
    // The C's mode "w+".
    let file = fs::OpenOptions::new()
        .read(true)
        .write(true)
        .create(true)
        .truncate(true)
        .open(path);
    if let Ok(mut file) = file {
        // The C looks at the result of neither.
        let _ = file.write_all(contents);
        let _ = file.sync_all();
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::test_dir::TestDir;
    use std::os::unix::fs::symlink;

    #[test]
    fn a_file_is_a_file_and_a_folder_is_a_folder() {
        let dir = TestDir::new("file-kinds");
        let file = dir.path().join("file");
        fs::write(&file, "").unwrap();

        assert!(is_file(&file));
        assert!(!is_dir(&file));
        assert!(is_dir(dir.path()));
        assert!(!is_file(dir.path()));
    }

    #[test]
    fn what_is_not_there_is_neither() {
        let dir = TestDir::new("file-missing");

        assert!(!is_file(dir.path().join("nowhere")));
        assert!(!is_dir(dir.path().join("nowhere")));
    }

    #[test]
    fn a_link_is_what_it_leads_to() {
        let dir = TestDir::new("file-links");
        fs::write(dir.path().join("file"), "").unwrap();
        symlink("file", dir.path().join("to-file")).unwrap();
        symlink(".", dir.path().join("to-folder")).unwrap();
        symlink("nowhere", dir.path().join("dangling")).unwrap();

        assert!(is_file(dir.path().join("to-file")));
        assert!(is_dir(dir.path().join("to-folder")));
        assert!(!is_file(dir.path().join("dangling")));
        assert!(!is_dir(dir.path().join("dangling")));
    }

    #[test]
    fn file_put_sync_creates_the_file_with_the_contents() {
        let dir = TestDir::new("file-put-new");
        let path = dir.path().join("cmd_to_run.sh");

        file_put_sync(&path, b"cd /mnt/SDCARD");

        assert_eq!(fs::read(&path).unwrap(), b"cd /mnt/SDCARD");
    }

    #[test]
    fn file_put_sync_replaces_everything_the_file_held() {
        let dir = TestDir::new("file-put-replace");
        let path = dir.path().join("state.json");
        fs::write(&path, "something much longer than what comes next").unwrap();

        file_put_sync(&path, b"{}");

        assert_eq!(fs::read(&path).unwrap(), b"{}");
    }

    #[test]
    fn file_put_sync_does_nothing_when_the_file_cannot_be_opened() {
        let dir = TestDir::new("file-put-folder");

        file_put_sync(dir.path(), b"{}");
        file_put_sync(dir.path().join("no-folder/file"), b"{}");

        assert!(is_dir(dir.path()));
        assert_eq!(fs::read_dir(dir.path()).unwrap().count(), 0);
    }
}
