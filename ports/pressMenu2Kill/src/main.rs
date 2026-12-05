//! The Port of `pressMenu2Kill`: waits for a press of MENU and then kills
//! the program it was given, for the scripts that start something with no
//! way out of its own.

#![forbid(unsafe_code)]
// The crate and its one module carry the name of the C's binary and file.
#![allow(non_snake_case)]

mod pressMenu2Kill;

fn main() {
    onion_platform::main(pressMenu2Kill::main)
}
