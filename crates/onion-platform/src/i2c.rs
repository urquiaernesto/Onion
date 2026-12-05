//! The I2C bus, `/dev/i2c-1` on the Miyoo Mini: what the C gets from
//! `<linux/i2c-dev.h>` and `<linux/i2c.h>` and reaches through `ioctl`.

use std::io;
use std::path::Path;

/// One `struct i2c_msg` of a transfer: bytes written to the chip at
/// `address`, or read from it into `data`.
#[derive(Debug, PartialEq, Eq)]
pub enum Message<'a> {
    Write { address: u16, data: &'a [u8] },
    Read { address: u16, data: &'a mut [u8] },
}

/// What can carry a transfer: the bus, or a chip a unit test fakes.
pub trait Transfer {
    /// The C's `ioctl(fd, I2C_RDWR, &packets)`: the messages in one go, each
    /// read filling its buffer.
    fn transfer(&mut self, messages: &mut [Message<'_>]) -> io::Result<()>;
}

/// An open I2C bus, the C's `open(path, O_RDWR)`. Dropping it closes it.
pub struct Bus {
    #[cfg(any(target_os = "linux", target_os = "android"))]
    bus: i2cdev::linux::LinuxI2CBus,
    #[cfg(not(any(target_os = "linux", target_os = "android")))]
    bus: std::fs::File,
}

/// The `ioctl` numbers of `<linux/i2c-dev.h>`.
const I2C_RETRIES: rustix::ioctl::Opcode = 0x0701;
const I2C_TIMEOUT: rustix::ioctl::Opcode = 0x0702;

impl Bus {
    #[cfg(any(target_os = "linux", target_os = "android"))]
    pub fn open(path: &Path) -> io::Result<Bus> {
        Ok(Bus {
            bus: i2cdev::linux::LinuxI2CBus::new(path)?,
        })
    }

    /// Only Linux has I2C buses: elsewhere a bus opens as a file and refuses
    /// every transfer.
    #[cfg(not(any(target_os = "linux", target_os = "android")))]
    pub fn open(path: &Path) -> io::Result<Bus> {
        let bus = std::fs::OpenOptions::new()
            .read(true)
            .write(true)
            .open(path)?;
        Ok(Bus { bus })
    }

    /// The C's `ioctl(fd, I2C_TIMEOUT, timeout)`: how long a transfer may
    /// wait for the chip, in tens of milliseconds.
    pub fn set_timeout(&self, timeout: usize) -> io::Result<()> {
        // SAFETY: `I2C_TIMEOUT` takes its argument as an integer, by value,
        // and any integer is one it accepts or refuses.
        self.set(unsafe { rustix::ioctl::IntegerSetter::<I2C_TIMEOUT>::new_usize(timeout) })
    }

    /// The C's `ioctl(fd, I2C_RETRIES, retries)`: how many times a transfer
    /// the chip does not acknowledge is tried again.
    pub fn set_retries(&self, retries: usize) -> io::Result<()> {
        // SAFETY: as for `I2C_TIMEOUT`.
        self.set(unsafe { rustix::ioctl::IntegerSetter::<I2C_RETRIES>::new_usize(retries) })
    }

    fn set<const OPCODE: rustix::ioctl::Opcode>(
        &self,
        setter: rustix::ioctl::IntegerSetter<OPCODE>,
    ) -> io::Result<()> {
        // SAFETY: the setter passes an integer and reads nothing back, and
        // the descriptor is the bus's, open for as long as `self` lives.
        unsafe { rustix::ioctl::ioctl(self.fd(), setter) }.map_err(io::Error::from)
    }

    fn fd(&self) -> std::os::fd::BorrowedFd<'_> {
        #[cfg(any(target_os = "linux", target_os = "android"))]
        {
            use std::os::fd::AsRawFd;
            // SAFETY: the descriptor belongs to `self.bus`, which keeps it
            // open for as long as the borrow of `self` lasts.
            unsafe { std::os::fd::BorrowedFd::borrow_raw(self.bus.as_raw_fd()) }
        }
        #[cfg(not(any(target_os = "linux", target_os = "android")))]
        {
            use std::os::fd::AsFd;
            self.bus.as_fd()
        }
    }
}

impl Transfer for Bus {
    #[cfg(any(target_os = "linux", target_os = "android"))]
    fn transfer(&mut self, messages: &mut [Message<'_>]) -> io::Result<()> {
        use i2cdev::core::{I2CMessage, I2CTransfer};
        use i2cdev::linux::LinuxI2CMessage;

        let mut messages: Vec<LinuxI2CMessage<'_>> = messages
            .iter_mut()
            .map(|message| match message {
                Message::Write { address, data } => {
                    LinuxI2CMessage::write(data).with_address(*address)
                }
                Message::Read { address, data } => {
                    LinuxI2CMessage::read(data).with_address(*address)
                }
            })
            .collect();
        self.bus.transfer(&mut messages)?;
        Ok(())
    }

    #[cfg(not(any(target_os = "linux", target_os = "android")))]
    fn transfer(&mut self, _messages: &mut [Message<'_>]) -> io::Result<()> {
        Err(io::Error::from(rustix::io::Errno::NOTTY))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_bus_that_is_not_there_does_not_open() {
        let opened = Bus::open(Path::new("/nowhere/i2c-1"));

        assert_eq!(
            opened.err().and_then(|error| error.raw_os_error()),
            Some(rustix::io::Errno::NOENT.raw_os_error())
        );
    }

    #[test]
    fn a_device_that_is_no_bus_refuses_everything_but_opening() {
        let mut bus = Bus::open(Path::new("/dev/null")).unwrap();
        let mut byte = [0];

        assert!(bus.set_timeout(5).is_err());
        assert!(bus.set_retries(1).is_err());
        let transferred = bus.transfer(&mut [
            Message::Write {
                address: 0x34,
                data: &[0x21],
            },
            Message::Read {
                address: 0x34,
                data: &mut byte,
            },
        ]);
        assert!(transferred.is_err());
    }
}
