//! The Port of `detectKey`: says through its exit status whether a button is
//! held right now, for the scripts that take another path at boot when MENU
//! is.

#![forbid(unsafe_code)]
// The crate and its one module carry the name of the C's binary and file.
#![allow(non_snake_case)]

mod detectKey;

fn main() {
    onion_platform::main(detectKey::main)
}
