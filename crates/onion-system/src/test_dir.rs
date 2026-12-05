//! For the tests of this crate: a folder of the test's own.

use std::fs;
use std::path::{Path, PathBuf};

/// An empty folder, removed when the test ends.
pub struct TestDir(PathBuf);

impl TestDir {
    /// `test` names the folder, so it has to differ from test to test.
    pub fn new(test: &str) -> Self {
        let dir = std::env::temp_dir().join(format!("onion-{}-{test}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        TestDir(dir)
    }

    pub fn path(&self) -> &Path {
        &self.0
    }
}

impl Drop for TestDir {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}
