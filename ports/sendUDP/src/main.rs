//! The Port of `sendUDP`: sends one message to a UDP server, RetroArch's
//! command port unless told otherwise, and prints the answer when asked to.

#![forbid(unsafe_code)]
// The binary keeps the name of the C's, which is the crate's.
#![allow(non_snake_case)]

mod send_udp;

fn main() {
    onion_platform::main(send_udp::main)
}
