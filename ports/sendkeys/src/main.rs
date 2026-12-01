//! The Port of `sendkeys`: writes key events to the input device as if the
//! buttons had sent them, for keymon and the scripts that press for the
//! person.

#![forbid(unsafe_code)]

mod sendkeys;

fn main() {
    onion_platform::main(sendkeys::main)
}
