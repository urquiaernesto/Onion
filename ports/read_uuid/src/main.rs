//! The Port of `read_uuid`: prints the serial number of the device, read
//! from three registers of its chip.

#![forbid(unsafe_code)]

mod read_uuid;

fn main() {
    onion_platform::main(read_uuid::main)
}
