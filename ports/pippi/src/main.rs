//! The Port of `pippi`: prints the hash of what it reads on stdin, the one
//! the Game Switcher names a game's files with.

#![forbid(unsafe_code)]

mod pippi;

fn main() {
    onion_platform::main(pippi::main)
}
