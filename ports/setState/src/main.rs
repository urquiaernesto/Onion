//! The Port of `setState`: leaves MainUI the state it starts from, so that it
//! opens on a tab, and on an app in the Apps tab, instead of the main menu.

#![forbid(unsafe_code)]
// The program and its file keep the names the C gives them.
#![allow(non_snake_case)]

mod setState;

fn main() {
    onion_platform::main(setState::main)
}
