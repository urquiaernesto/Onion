//! Replaces `src/common/system/state.h`, as far as a Port has needed it: the
//! state MainUI starts from, `write_mainui_state`. What the file has about
//! the running program and the recent list arrives with the first Port that
//! calls it.

use std::fs;
use std::path::Path;

use super::settings::{SETTINGS, Settings};
use crate::utils::file::file_put_sync;

const MAINUI_STATE_PATH: &str = "/tmp/state.json";

/// The tabs of MainUI, numbered as the C's `MainUIState`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum MainUIState {
    MainMenu,
    Recents,
    Favorites,
    Games,
    Expert,
    Apps,
}

impl MainUIState {
    /// The tab with that number in the C's enum, if there is one.
    pub fn from_number(number: i32) -> Option<Self> {
        match number {
            0 => Some(Self::MainMenu),
            1 => Some(Self::Recents),
            2 => Some(Self::Favorites),
            3 => Some(Self::Games),
            4 => Some(Self::Expert),
            5 => Some(Self::Apps),
            _ => None,
        }
    }
}

/// Leaves in `/tmp/state.json` the state MainUI starts from: the tab it
/// opens, with its list at `currpos` of `total` entries. For the main menu
/// that is no state at all, and the file is removed.
pub fn write_mainui_state(state: MainUIState, currpos: i32, total: i32) {
    write_state(
        Path::new(MAINUI_STATE_PATH),
        &SETTINGS,
        state,
        currpos,
        total,
    );
}

fn write_state(path: &Path, settings: &Settings, state: MainUIState, currpos: i32, total: i32) {
    let mut page_size = 6;
    let (title_num, page_type, mut main_currpos) = match state {
        MainUIState::MainMenu => {
            // The C's `remove`: a file, or a directory with nothing in it.
            if fs::remove_file(path).is_err() {
                let _ = fs::remove_dir(path);
            }
            return;
        }
        MainUIState::Recents => (18, 10, 0),
        MainUIState::Favorites => (1, 2, 1),
        MainUIState::Games => {
            page_size = 8;
            (2, 1, 2)
        }
        MainUIState::Expert => {
            page_size = 9;
            (0, 16, 3)
        }
        MainUIState::Apps => {
            page_size = 4;
            (107, 3, 4)
        }
    };

    let mut main_total = 6;
    if !settings.show_recents {
        if main_currpos > 0 {
            main_currpos -= 1;
        }
        main_total -= 1;
    }
    if !settings.show_expert {
        if state == MainUIState::Apps {
            main_currpos -= 1;
        }
        main_total -= 1;
    }

    let main_page_start = if main_currpos + 4 > main_total {
        main_total - 4
    } else {
        0
    };
    let main_page_end = main_page_start + 3;

    let page_start = if currpos + page_size > total {
        total - page_size
    } else {
        currpos
    };
    let page_end = page_start + page_size - 1;

    let state_str = format!(
        "{{\"list\":[{{\"title\":157,\"type\":0,\"currpos\":{main_currpos},\"pagestart\":\
         {main_page_start},\"pageend\":{main_page_end}}},{{\"title\":{title_num},\"type\":{page_type},\"currpos\":{currpos},\
         \"pagestart\":{page_start},\"pageend\":{page_end}}}]}}"
    );

    file_put_sync(path, state_str.as_bytes());
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::test_dir::TestDir;

    const ALL_TABS: Settings = Settings {
        show_recents: true,
        show_expert: true,
    };

    /// What `write_state` leaves in a state file that was not there.
    fn written(
        test: &str,
        settings: &Settings,
        state: MainUIState,
        currpos: i32,
        total: i32,
    ) -> String {
        let dir = TestDir::new(test);
        let path = dir.path().join("state.json");
        write_state(&path, settings, state, currpos, total);
        fs::read_to_string(&path).unwrap()
    }

    #[test]
    fn tabs_are_numbered_as_in_the_c() {
        assert_eq!(MainUIState::from_number(0), Some(MainUIState::MainMenu));
        assert_eq!(MainUIState::from_number(1), Some(MainUIState::Recents));
        assert_eq!(MainUIState::from_number(2), Some(MainUIState::Favorites));
        assert_eq!(MainUIState::from_number(3), Some(MainUIState::Games));
        assert_eq!(MainUIState::from_number(4), Some(MainUIState::Expert));
        assert_eq!(MainUIState::from_number(5), Some(MainUIState::Apps));
        assert_eq!(MainUIState::from_number(6), None);
        assert_eq!(MainUIState::from_number(-1), None);
    }

    #[test]
    fn the_main_menu_removes_the_state() {
        let dir = TestDir::new("state-main-menu");
        let path = dir.path().join("state.json");
        fs::write(&path, "{}").unwrap();

        write_state(&path, &SETTINGS, MainUIState::MainMenu, 0, 10);
        assert!(!path.exists());

        // And with none to remove it does nothing.
        write_state(&path, &SETTINGS, MainUIState::MainMenu, 0, 10);
        assert!(!path.exists());
    }

    #[test]
    fn the_main_menu_removes_a_state_that_is_an_empty_folder() {
        let dir = TestDir::new("state-folder");
        let path = dir.path().join("state.json");
        fs::create_dir(&path).unwrap();

        write_state(&path, &SETTINGS, MainUIState::MainMenu, 0, 10);

        assert!(!path.exists());
    }

    // The expected texts of the next two tests are what the C built from
    // `port-base` writes: the Reference capture `tabs` of the Port of
    // `setState`, whose settings are never loaded.
    #[test]
    fn a_tab_with_settings_never_loaded() {
        assert_eq!(
            written("state-games", &SETTINGS, MainUIState::Games, 0, 10),
            r#"{"list":[{"title":157,"type":0,"currpos":1,"pagestart":0,"pageend":3},{"title":2,"type":1,"currpos":0,"pagestart":0,"pageend":7}]}"#
        );
    }

    #[test]
    fn the_apps_tab_is_the_last_of_the_four_the_main_menu_has_left() {
        assert_eq!(
            written("state-apps", &SETTINGS, MainUIState::Apps, 0, 10),
            r#"{"list":[{"title":157,"type":0,"currpos":2,"pagestart":0,"pageend":3},{"title":107,"type":3,"currpos":0,"pagestart":0,"pageend":3}]}"#
        );
    }

    // Worked by hand from the C: with the Recents and Expert tabs shown the
    // main menu has six entries, Apps is the fifth, and a page of four that
    // holds it starts at the third.
    #[test]
    fn with_every_tab_shown_the_main_menu_scrolls_to_the_tab() {
        assert_eq!(
            written("state-all-tabs", &ALL_TABS, MainUIState::Apps, 0, 10),
            r#"{"list":[{"title":157,"type":0,"currpos":4,"pagestart":2,"pageend":5},{"title":107,"type":3,"currpos":0,"pagestart":0,"pageend":3}]}"#
        );
        assert_eq!(
            written(
                "state-all-tabs-recents",
                &ALL_TABS,
                MainUIState::Recents,
                0,
                10
            ),
            r#"{"list":[{"title":157,"type":0,"currpos":0,"pagestart":0,"pageend":3},{"title":18,"type":10,"currpos":0,"pagestart":0,"pageend":5}]}"#
        );
    }

    // Worked by hand: a page of four starts at the position while four
    // entries are left from it, and at the last four when they are not.
    #[test]
    fn the_list_starts_at_the_position_or_as_far_down_as_a_page_allows() {
        let list = |currpos, total| {
            let state = written("state-page", &SETTINGS, MainUIState::Apps, currpos, total);
            state[state.rfind("\"currpos\"").unwrap()..].to_owned()
        };

        assert_eq!(list(2, 6), r#""currpos":2,"pagestart":2,"pageend":5}]}"#);
        assert_eq!(list(3, 6), r#""currpos":3,"pagestart":2,"pageend":5}]}"#);
        assert_eq!(list(0, 0), r#""currpos":0,"pagestart":-4,"pageend":-1}]}"#);
    }
}
