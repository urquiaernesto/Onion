//! Port of `src/detectKey/detectKey.c`.

use std::ffi::OsString;
use std::fs::File;
use std::os::unix::ffi::OsStrExt;

use onion_platform::input::{INPUT_DEVICE, KEY_MAX, KeyMap, eviocgkey};
use onion_platform::stdio::print;
use onion_platform::stdlib::atoi;

pub fn main(argv: &[OsString]) -> i32 {
    if argv.len() < 2 {
        print(b"Usage: detectKey [KEY] - Example (MENU button): detectKey 1\n");
        return 1;
    }

    let key = atoi(argv[1].as_bytes());

    // The C does not look at what `fopen` returns and dies from the `NULL`
    // it gets. Here no device is a device with no key held (an Intended
    // difference).
    let Ok(kbd) = File::open(INPUT_DEVICE) else {
        return 1;
    };

    let mut key_map: KeyMap = [0; KEY_MAX as usize / 8 + 1];

    //  Fill the keymap with the current keyboard state. A device that
    //  refuses leaves it empty: the C does not look at what `ioctl` returns
    //  either.
    let _ = eviocgkey(&kbd, &mut key_map);

    // The C reads whatever memory lies around its keymap for a key that has
    // no place in it. Here such a key is never held (an Intended
    // difference), which is also what the C makes of the keys from -7 to
    // -1: a shift by a negative number leaves it no bit to look at.
    let Some(key) = usize::try_from(key)
        .ok()
        .filter(|&key| key / 8 < key_map.len())
    else {
        return 1;
    };

    //  The key we want (and the seven others around it)
    let keyb = key_map[key / 8];
    //  Put a one in the same column as our key state will be in;
    let mask = 1 << (key % 8);

    i32::from(keyb & mask == 0) //  Returns true if pressed otherwise false
}
