//! Port of `src/setState/setState.c`.

use std::ffi::OsString;
use std::os::unix::ffi::OsStrExt;

use onion_platform::stdio::print;
use onion_platform::stdlib::atoi;
use onion_system::system::state::{MainUIState, write_mainui_state};
use onion_system::utils::apps::get_app_position;

pub fn main(argv: &[OsString]) -> i32 {
    if argv.len() < 2 {
        print(
            b"Usage: setState [N]\nN: 0 - main menu, 1 - recents, 2 - \
              favorites, 3 - games, 4 - expert, 5 - apps\n",
        );
        return 1;
    }

    let state = MainUIState::from_number(atoi(argv[1].as_bytes()));
    let (mut currpos, mut total) = (0, 10);

    if argv.len() == 3 {
        let position = get_app_position(argv[2].as_bytes());
        currpos = position.currpos;
        total = position.total;
    }

    // A number that is no tab is the C's `default:`, which does nothing.
    if let Some(state) = state {
        write_mainui_state(state, currpos, total);
    }

    0
}
