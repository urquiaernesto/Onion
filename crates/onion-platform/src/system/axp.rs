//! Port of `src/common/system/axp.h`: the power chip, an AXP223, whose
//! registers are read and written one at a time over I2C.
//!
//! It holds `axp_read` and `axp_write`, the two that `axp` calls.
//! `axp_lcd_get` and `axp_lcd_set` arrive with the first Port that calls them.
//!
//! The C returns `-1` when the chip cannot be reached and leaves the reason in
//! `errno`. Here that is the error, holding the `errno` the C leaves.

use std::io;
use std::path::Path;

use rustix::io::Errno;

use crate::i2c::{Bus, Message, Transfer};

/// The bus the chip is on.
pub const AXPDEV: &str = "/dev/i2c-1";
/// The chip's address on the bus: 0x68 shifted right by one.
pub const AXPID: u16 = 0x34;

/// Writes `val` to the register at `address`.
pub fn axp_write(address: u8, val: u8) -> io::Result<()> {
    on_chip(Path::new(AXPDEV), |bus| write_register(bus, address, val))
}

/// Reads the register at `address`.
pub fn axp_read(address: u8) -> io::Result<u8> {
    on_chip(Path::new(AXPDEV), |bus| read_register(bus, address))
}

/// Opens the bus for one access, as the C does for each: what the bus says
/// to its timeout and retries is not looked at.
fn on_chip<T>(path: &Path, access: impl FnOnce(&mut Bus) -> io::Result<T>) -> io::Result<T> {
    // The C goes on with the descriptor `-1` when the bus does not open: its
    // calls on it fail, and the last leaves `EBADF` in `errno`.
    let mut bus = Bus::open(path).map_err(|_| io::Error::from(Errno::BADF))?;
    let _ = bus.set_timeout(5);
    let _ = bus.set_retries(1);
    access(&mut bus)
}

/// One transfer of one message: the register's address and the value.
fn write_register(bus: &mut impl Transfer, address: u8, val: u8) -> io::Result<()> {
    bus.transfer(&mut [Message::Write {
        address: AXPID,
        data: &[address, val],
    }])
}

/// One transfer of two messages: the register's address, then a byte read.
fn read_register(bus: &mut impl Transfer, address: u8) -> io::Result<u8> {
    let mut val = [0];
    bus.transfer(&mut [
        Message::Write {
            address: AXPID,
            data: &[address],
        },
        Message::Read {
            address: AXPID,
            data: &mut val,
        },
    ])?;
    Ok(val[0])
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A chip that answers at `address` with the register file it holds, as
    /// an AXP223 does: a write of one byte picks the register, a read gives
    /// it, a write of two sets it.
    struct Chip {
        address: u16,
        registers: [u8; 256],
        selected: usize,
    }

    impl Chip {
        fn new(address: u16) -> Self {
            let mut registers = [0; 256];
            registers[0x21] = 0x0c;
            registers[0xb9] = 0x5f;
            Chip {
                address,
                registers,
                selected: 0,
            }
        }
    }

    impl Transfer for Chip {
        fn transfer(&mut self, messages: &mut [Message<'_>]) -> io::Result<()> {
            for message in messages {
                match message {
                    Message::Write { address, .. } | Message::Read { address, .. }
                        if *address != self.address =>
                    {
                        // Nobody acknowledges the address.
                        return Err(io::Error::from(Errno::NXIO));
                    }
                    Message::Write {
                        data: [register], ..
                    } => {
                        self.selected = usize::from(*register);
                    }
                    Message::Write {
                        data: [register, value],
                        ..
                    } => {
                        self.registers[usize::from(*register)] = *value;
                    }
                    Message::Write { .. } => unreachable!("the AXP code writes one or two bytes"),
                    Message::Read { data, .. } => {
                        for byte in data.iter_mut() {
                            *byte = self.registers[self.selected];
                            self.selected += 1;
                        }
                    }
                }
            }
            Ok(())
        }
    }

    #[test]
    fn a_register_is_read_from_the_chip_at_its_address() {
        let mut chip = Chip::new(0x34);

        assert_eq!(read_register(&mut chip, 0x21).unwrap(), 0x0c);
        assert_eq!(read_register(&mut chip, 0xb9).unwrap(), 0x5f);
        assert_eq!(read_register(&mut chip, 0x00).unwrap(), 0x00);
    }

    #[test]
    fn a_register_written_reads_back() {
        let mut chip = Chip::new(0x34);

        write_register(&mut chip, 0x12, 0x80).unwrap();

        assert_eq!(chip.registers[0x12], 0x80);
        assert_eq!(read_register(&mut chip, 0x12).unwrap(), 0x80);
    }

    #[test]
    fn a_chip_that_does_not_answer_is_an_error() {
        let mut elsewhere = Chip::new(0x3d);

        let read = read_register(&mut elsewhere, 0x21);
        let written = write_register(&mut elsewhere, 0x21, 0x0c);

        assert_eq!(
            read.unwrap_err().raw_os_error(),
            Some(Errno::NXIO.raw_os_error())
        );
        assert_eq!(
            written.unwrap_err().raw_os_error(),
            Some(Errno::NXIO.raw_os_error())
        );
        assert_eq!(elsewhere.registers[0x21], 0x0c);
    }

    #[test]
    fn a_bus_that_does_not_open_leaves_ebadf_as_the_c_does() {
        let read = on_chip(Path::new("/nowhere/i2c-1"), |bus| read_register(bus, 0));

        assert_eq!(
            read.unwrap_err().raw_os_error(),
            Some(Errno::BADF.raw_os_error())
        );
    }

    #[test]
    fn a_device_that_is_no_bus_gives_the_error_of_the_transfer() {
        let read = on_chip(Path::new("/dev/null"), |bus| read_register(bus, 0));

        let error = read.unwrap_err().raw_os_error();
        assert!(error.is_some());
        assert_ne!(error, Some(Errno::BADF.raw_os_error()));
    }
}
