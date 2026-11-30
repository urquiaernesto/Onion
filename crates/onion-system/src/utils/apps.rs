//! Replaces `src/common/utils/apps.h`, as far as a Port has needed it: which
//! apps are installed and the place of one among them. An app's label, the
//! list sorted by it and `set_cmd_app` arrive with the first Port that reads
//! them.
//!
//! Names are bytes here as they are in the C: a folder's name need not be
//! UTF-8.

use std::ffi::OsStr;
use std::os::unix::ffi::OsStrExt;
use std::path::{Path, PathBuf};
use std::sync::{Mutex, PoisonError};

use rustix::fs::{Dir, FileType, Mode, OFlags};

use super::file::{is_dir, is_file};
use crate::printf_debug;

const APP_DIR: &str = "/mnt/SDCARD/App";

/// The C builds an app's path from this many bytes of its folder's name.
const DIR_NAME_LIMIT: usize = 128;

/// An app installed on the SD card: a folder of `App` with a `config.json`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct InstalledApp {
    pub dir_name: Vec<u8>,
}

/// The place of an app among the installed ones.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct AppPosition {
    pub found: bool,
    /// Counted from 0 in the order the `App` folder gives its entries; 0
    /// also when the app is not found.
    pub currpos: i32,
    pub total: i32,
}

/// The C's `_installed_apps` and `installed_apps_loaded`: the apps are read
/// once and kept for as long as the program runs.
static APPS: Mutex<Apps> = Mutex::new(Apps { installed: None });

struct Apps {
    installed: Option<Vec<InstalledApp>>,
}

impl Apps {
    /// The folder of an app and its config file, when both are there.
    fn _get_app_dir_and_config(apps_dir: &Path, app_dir_name: &[u8]) -> Option<(PathBuf, PathBuf)> {
        // The C's `strncat` of 128 bytes: a longer name is cut there.
        let copied = &app_dir_name[..app_dir_name.len().min(DIR_NAME_LIMIT)];
        let app_dir = apps_dir.join(OsStr::from_bytes(copied));

        if !is_dir(&app_dir) {
            return None;
        }

        let config_path = app_dir.join("config.json");

        if !is_file(&config_path) {
            return None;
        }

        Some((app_dir, config_path))
    }

    fn get_installed_apps(&mut self, apps_dir: &Path) -> Option<&[InstalledApp]> {
        if self.installed.is_none() {
            // The flags `opendir` opens with.
            let flags = OFlags::RDONLY | OFlags::NONBLOCK | OFlags::DIRECTORY | OFlags::CLOEXEC;
            let dp = rustix::fs::open(apps_dir, flags, Mode::empty())
                .and_then(Dir::new)
                .ok()?;

            let mut installed_apps = Vec::new();

            // The C stops at the first entry it cannot read, and so does
            // this.
            for ep in dp.map_while(Result::ok) {
                let d_name = ep.file_name().to_bytes();
                // The kind of entry is the one the directory itself reports,
                // with no look at the file: a link to a folder is no app.
                if ep.file_type() != FileType::Directory || d_name == b"." || d_name == b".." {
                    continue;
                }

                if Self::_get_app_dir_and_config(apps_dir, d_name).is_none() {
                    continue;
                }

                printf_debug!(
                    "app {}: {}\n",
                    installed_apps.len(),
                    String::from_utf8_lossy(d_name)
                );
                installed_apps.push(InstalledApp {
                    dir_name: d_name.to_vec(),
                });
            }

            self.installed = Some(installed_apps);
        }

        self.installed.as_deref()
    }

    fn get_app_position(&mut self, apps_dir: &Path, app_dir_name: &[u8]) -> AppPosition {
        let installed_apps = self.get_installed_apps(apps_dir).unwrap_or_default();

        // The C compares the first 256 bytes, which is all of a folder's
        // name and its end: the names are equal or they are not.
        let place = installed_apps
            .iter()
            .position(|app| app.dir_name == app_dir_name);

        let position = AppPosition {
            found: place.is_some(),
            currpos: place.unwrap_or(0) as i32,
            total: installed_apps.len() as i32,
        };

        printf_debug!(
            "app pos: {} (total: {})\n",
            position.currpos,
            position.total
        );

        position
    }
}

/// The installed apps, in the order the `App` folder gives its entries.
/// `None` while that folder cannot be opened.
pub fn get_installed_apps() -> Option<Vec<InstalledApp>> {
    lock()
        .get_installed_apps(Path::new(APP_DIR))
        .map(<[InstalledApp]>::to_vec)
}

/// The place of the app whose folder has that name, and how many apps are
/// installed.
pub fn get_app_position(app_dir_name: &[u8]) -> AppPosition {
    lock().get_app_position(Path::new(APP_DIR), app_dir_name)
}

fn lock() -> std::sync::MutexGuard<'static, Apps> {
    APPS.lock().unwrap_or_else(PoisonError::into_inner)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::test_dir::TestDir;
    use std::fs;
    use std::os::unix::fs::symlink;

    fn install(apps_dir: &Path, name: &str) {
        fs::create_dir(apps_dir.join(name)).unwrap();
        fs::write(apps_dir.join(name).join("config.json"), "{}").unwrap();
    }

    fn names(apps: &mut Apps, apps_dir: &Path) -> Vec<String> {
        apps.get_installed_apps(apps_dir)
            .unwrap()
            .iter()
            .map(|app| String::from_utf8(app.dir_name.clone()).unwrap())
            .collect()
    }

    fn no_apps() -> Apps {
        Apps { installed: None }
    }

    #[test]
    fn an_app_is_a_folder_with_a_config_file() {
        let dir = TestDir::new("apps-what-counts");
        install(dir.path(), "Tweaks");
        fs::create_dir(dir.path().join("no-config")).unwrap();
        fs::create_dir_all(dir.path().join("config-is-a-folder/config.json")).unwrap();
        fs::write(dir.path().join("a-file"), "").unwrap();
        symlink("Tweaks", dir.path().join("link-to-app")).unwrap();

        assert_eq!(names(&mut no_apps(), dir.path()), ["Tweaks"]);
    }

    #[test]
    fn a_config_that_is_a_link_to_a_file_counts() {
        let dir = TestDir::new("apps-linked-config");
        install(dir.path(), "Tweaks");
        fs::create_dir(dir.path().join("Linked")).unwrap();
        symlink(
            "../Tweaks/config.json",
            dir.path().join("Linked/config.json"),
        )
        .unwrap();

        let mut found = names(&mut no_apps(), dir.path());
        found.sort();

        assert_eq!(found, ["Linked", "Tweaks"]);
    }

    #[test]
    fn a_name_longer_than_the_c_copies_is_no_app() {
        let dir = TestDir::new("apps-long-name");
        install(dir.path(), &"n".repeat(128));
        install(dir.path(), &"m".repeat(129));

        assert_eq!(names(&mut no_apps(), dir.path()), ["n".repeat(128)]);
    }

    #[test]
    fn a_long_name_counts_when_its_first_bytes_name_an_app() {
        let dir = TestDir::new("apps-long-name-twin");
        install(dir.path(), &"n".repeat(128));
        fs::create_dir(dir.path().join("n".repeat(129))).unwrap();

        let mut found = names(&mut no_apps(), dir.path());
        found.sort();

        assert_eq!(found, ["n".repeat(128), "n".repeat(129)]);
    }

    #[test]
    fn a_folder_that_cannot_be_opened_has_no_apps_and_is_tried_again() {
        let dir = TestDir::new("apps-no-folder");
        let apps_dir = dir.path().join("App");
        let mut apps = no_apps();

        assert_eq!(apps.get_installed_apps(&apps_dir), None);
        assert_eq!(
            apps.get_app_position(&apps_dir, b"Tweaks"),
            AppPosition {
                found: false,
                currpos: 0,
                total: 0
            }
        );

        fs::create_dir(&apps_dir).unwrap();
        install(&apps_dir, "Tweaks");

        assert_eq!(names(&mut apps, &apps_dir), ["Tweaks"]);
    }

    #[test]
    fn the_apps_are_read_once() {
        let dir = TestDir::new("apps-once");
        install(dir.path(), "Tweaks");
        let mut apps = no_apps();
        names(&mut apps, dir.path());

        install(dir.path(), "Later");

        assert_eq!(names(&mut apps, dir.path()), ["Tweaks"]);
    }

    #[test]
    fn the_position_of_an_app_is_its_place_among_the_installed_ones() {
        let dir = TestDir::new("apps-position");
        for name in ["Tweaks", "Search", "Clock"] {
            install(dir.path(), name);
        }
        fs::create_dir(dir.path().join("no-config")).unwrap();
        let mut apps = no_apps();
        let order = names(&mut apps, dir.path());

        for (place, name) in order.iter().enumerate() {
            assert_eq!(
                apps.get_app_position(dir.path(), name.as_bytes()),
                AppPosition {
                    found: true,
                    currpos: place as i32,
                    total: 3
                }
            );
        }
    }

    #[test]
    fn an_app_that_is_not_installed_gets_the_first_place() {
        let dir = TestDir::new("apps-not-found");
        install(dir.path(), "Tweaks");
        install(dir.path(), "Search");
        fs::create_dir(dir.path().join("no-config")).unwrap();
        let mut apps = no_apps();

        for name in ["nowhere", "no-config", "tweaks", "Tweak", "Tweaks/", ""] {
            assert_eq!(
                apps.get_app_position(dir.path(), name.as_bytes()),
                AppPosition {
                    found: false,
                    currpos: 0,
                    total: 2
                },
                "{name}"
            );
        }
    }

    #[test]
    fn more_apps_than_the_c_has_room_for_are_all_counted() {
        let dir = TestDir::new("apps-many");
        for number in 0..130 {
            install(dir.path(), &format!("app-{number}"));
        }
        let mut apps = no_apps();
        let last = names(&mut apps, dir.path()).pop().unwrap();

        assert_eq!(
            apps.get_app_position(dir.path(), last.as_bytes()),
            AppPosition {
                found: true,
                currpos: 129,
                total: 130
            }
        );
    }
}
