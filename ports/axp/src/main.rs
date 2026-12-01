//! The Port of `axp`: reads and writes the registers of the power chip, the
//! AXP223, for a person at a shell and the scripts they write.

#![forbid(unsafe_code)]

mod axp;

fn main() {
    onion_platform::main(axp::main)
}
