//! The Port of `cpuclock`: prints the clock of the Miyoo Mini's CPU, or
//! sets it, straight in the registers of its PLL.

#![forbid(unsafe_code)]

mod cpuclock;

fn main() {
    onion_platform::main(cpuclock::main)
}
