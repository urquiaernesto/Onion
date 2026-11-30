//! The Port of `tree`: prints a directory as a tree, for the Terminal app
//! and for whoever logs in to the device.

#![forbid(unsafe_code)]

mod tree;

fn main() {
    onion_platform::main(tree::main)
}
