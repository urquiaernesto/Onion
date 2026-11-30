//! The Port of `sendUDP`: sends one message to a UDP server, RetroArch's
//! command port unless told otherwise, and prints the answer when asked to.

#![forbid(unsafe_code)]
// The program and its file keep the names the C gives them.
#![allow(non_snake_case)]

mod sendUDP;

fn main() {
    onion_platform::main(sendUDP::main)
}
