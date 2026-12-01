//! The events of an input device, `/dev/input/event0` on the Miyoo Mini: what
//! the C gets from `<linux/input.h>`.
//!
//! An event is the 16 bytes of the device's `struct input_event`, whatever
//! machine this is built for: a time of two 32-bit numbers, the type and the
//! code in 16 bits each and the value in 32, low byte first.

use std::io::{self, Read, Write};
use std::os::fd::AsFd;

use rustix::ioctl::{Opcode, Updater, ioctl, opcode};

/// Event types, the `EV_*` of `<linux/input-event-codes.h>`, as far as a
/// Port needs them.
pub const EV_KEY: u16 = 0x01;

/// The input device of the Miyoo Mini's buttons.
pub const INPUT_DEVICE: &str = "/dev/input/event0";

/// The highest key code there is, the `KEY_MAX` of
/// `<linux/input-event-codes.h>`.
pub const KEY_MAX: u16 = 0x2ff;

/// The state of every key of a device, one bit per key code: the key `code`
/// is the bit `code % 8` of the byte `code / 8`, set while the key is held.
/// The C's `char key_map[KEY_MAX / 8 + 1]`.
pub type KeyMap = [u8; KEY_MAX as usize / 8 + 1];

/// The C's `ioctl(fd, EVIOCGKEY(sizeof(key_map)), key_map)`: asks an input
/// device which of its keys are held right now and fills `key_map` with the
/// answer. Only the kernel's input devices answer; anything else is an
/// error, and leaves `key_map` as it was.
pub fn eviocgkey(device: &impl AsFd, key_map: &mut KeyMap) -> io::Result<()> {
    // SAFETY: `EVIOCGKEY` is a request that only reads from the device and
    // writes at most the number of bytes its code carries, which is the
    // size of `KeyMap`, to the pointer it is given: `key_map`, which is
    // that size and lives through the call. A file that is not an input
    // device refuses the request, or takes its number for one of its own:
    // the direction and the size in the number say the same to every
    // driver, that it may write those bytes and nothing else.
    unsafe { ioctl(device, Updater::<EVIOCGKEY, KeyMap>::new(key_map)) }?;
    Ok(())
}

/// `EVIOCGKEY(len)` of `<linux/input.h>` for a `KeyMap`: `_IOC(_IOC_READ,
/// 'E', 0x18, len)`.
const EVIOCGKEY: Opcode = opcode::read::<KeyMap>(b'E', 0x18);

/// The C's `struct input_event`, with its field `type` as `kind`.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct InputEvent {
    /// `time.tv_sec` and `time.tv_usec`. The kernel fills them in for an
    /// event that is read and ignores them in one that is written.
    pub time: (i32, i32),
    pub kind: u16,
    pub code: u16,
    pub value: i32,
}

impl InputEvent {
    /// The C's `sizeof(struct input_event)` on the device.
    pub const SIZE: usize = 16;

    /// An event with its time left at zero.
    pub fn new(kind: u16, code: u16, value: i32) -> Self {
        InputEvent {
            time: (0, 0),
            kind,
            code,
            value,
        }
    }

    pub fn from_bytes(bytes: [u8; Self::SIZE]) -> Self {
        let half = |at: usize| u16::from_le_bytes([bytes[at], bytes[at + 1]]);
        let word = |at: usize| {
            i32::from_le_bytes([bytes[at], bytes[at + 1], bytes[at + 2], bytes[at + 3]])
        };
        InputEvent {
            time: (word(0), word(4)),
            kind: half(8),
            code: half(10),
            value: word(12),
        }
    }

    pub fn to_bytes(&self) -> [u8; Self::SIZE] {
        let mut bytes = [0; Self::SIZE];
        bytes[0..4].copy_from_slice(&self.time.0.to_le_bytes());
        bytes[4..8].copy_from_slice(&self.time.1.to_le_bytes());
        bytes[8..10].copy_from_slice(&self.kind.to_le_bytes());
        bytes[10..12].copy_from_slice(&self.code.to_le_bytes());
        bytes[12..16].copy_from_slice(&self.value.to_le_bytes());
        bytes
    }

    /// The C's `read(fd, &event, sizeof(event)) == sizeof(event)`: one read
    /// of the device, which waits for an event. `None` is every way that
    /// read does not bring a whole event: the end of the device, a read
    /// that fails, and a read that brings only part of one, whose bytes
    /// are lost.
    pub fn read(device: &mut impl Read) -> Option<Self> {
        let mut bytes = [0; Self::SIZE];
        match device.read(&mut bytes) {
            Ok(Self::SIZE) => Some(Self::from_bytes(bytes)),
            _ => None,
        }
    }

    /// The C's `write(fd, &event, sizeof(event))`: one write to the device,
    /// which takes the event as if the hardware had sent it. Returns what
    /// that write does: the number of bytes taken, or its error.
    pub fn write(&self, device: &mut impl Write) -> io::Result<usize> {
        device.write(&self.to_bytes())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The `EV_SYN` of `<linux/input-event-codes.h>`.
    const EV_SYN: u16 = 0x00;

    /// A press of MENU (`KEY_ESC`, 1) at 1179.123456 seconds, laid out by
    /// hand from the fields of `struct input_event` on 32-bit ARM.
    const MENU_PRESS: [u8; 16] = [
        0x9b, 0x04, 0x00, 0x00, 0x40, 0xe2, 0x01, 0x00, 0x01, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00,
        0x00,
    ];

    /// A device that gives what it holds one read at a time.
    struct Reads(Vec<io::Result<Vec<u8>>>);

    impl Read for Reads {
        fn read(&mut self, buffer: &mut [u8]) -> io::Result<usize> {
            if self.0.is_empty() {
                return Ok(0);
            }
            let bytes = self.0.remove(0)?;
            buffer[..bytes.len()].copy_from_slice(&bytes);
            Ok(bytes.len())
        }
    }

    /// The number the C's `EVIOCGKEY(96)` is on the device, worked out by
    /// hand from `<asm-generic/ioctl.h>`: read (2) in the top two bits, the
    /// size 0x60, the letter `E` (0x45) and the number 0x18.
    #[cfg(target_os = "linux")]
    #[test]
    fn the_question_about_the_keys_has_the_number_the_kernel_knows_it_by() {
        assert_eq!(EVIOCGKEY as u64, 0x8060_4518);
    }

    #[test]
    fn a_file_that_is_no_input_device_does_not_say_which_keys_are_held() {
        let file = std::fs::File::open("/dev/null").unwrap();
        let mut key_map: KeyMap = [0xa5; 96];

        let answer = eviocgkey(&file, &mut key_map);

        assert!(answer.is_err());
        assert_eq!(key_map, [0xa5; 96]);
    }

    #[test]
    fn an_event_is_the_16_bytes_of_the_device() {
        let event = InputEvent::from_bytes(MENU_PRESS);

        assert_eq!(
            event,
            InputEvent {
                time: (1179, 123_456),
                kind: EV_KEY,
                code: 1,
                value: 1,
            }
        );
        assert_eq!(event.to_bytes(), MENU_PRESS);
    }

    #[test]
    fn numbers_keep_their_high_bytes_and_their_sign() {
        let event = InputEvent::new(0x0102, 0x0304, -2);

        assert_eq!(
            event.to_bytes(),
            [
                0, 0, 0, 0, 0, 0, 0, 0, 0x02, 0x01, 0x04, 0x03, 0xfe, 0xff, 0xff, 0xff
            ]
        );
        assert_eq!(InputEvent::from_bytes(event.to_bytes()), event);
    }

    #[test]
    fn events_are_read_one_at_a_time_until_the_device_ends() {
        let mut device = &[MENU_PRESS, InputEvent::new(EV_SYN, 0, 0).to_bytes()].concat()[..];

        assert_eq!(
            InputEvent::read(&mut device),
            Some(InputEvent::from_bytes(MENU_PRESS))
        );
        assert_eq!(
            InputEvent::read(&mut device),
            Some(InputEvent::new(EV_SYN, 0, 0))
        );
        assert_eq!(InputEvent::read(&mut device), None);
    }

    #[test]
    fn a_read_that_brings_part_of_an_event_is_not_an_event() {
        // The rest arrives in a second read, as it can from a pipe: the C
        // does not wait for it, and takes what comes next for a new event.
        let mut device = Reads(vec![
            Ok(MENU_PRESS[..8].to_vec()),
            Ok(MENU_PRESS[8..].to_vec()),
        ]);

        assert_eq!(InputEvent::read(&mut device), None);
        assert_eq!(InputEvent::read(&mut device), None);
    }

    #[test]
    fn a_read_that_fails_is_not_an_event() {
        let mut device = Reads(vec![
            Err(io::Error::from(io::ErrorKind::Interrupted)),
            Ok(MENU_PRESS.to_vec()),
        ]);

        assert_eq!(InputEvent::read(&mut device), None);
        assert_eq!(
            InputEvent::read(&mut device),
            Some(InputEvent::from_bytes(MENU_PRESS))
        );
    }

    #[test]
    fn an_event_is_written_in_one_write() {
        /// Keeps every write it receives.
        struct Writes(Vec<Vec<u8>>);

        impl Write for Writes {
            fn write(&mut self, bytes: &[u8]) -> io::Result<usize> {
                self.0.push(bytes.to_vec());
                Ok(bytes.len())
            }

            fn flush(&mut self) -> io::Result<()> {
                Ok(())
            }
        }

        let mut device = Writes(Vec::new());

        let written = InputEvent::from_bytes(MENU_PRESS).write(&mut device);

        assert_eq!(written.unwrap(), 16);
        assert_eq!(device.0, [MENU_PRESS.to_vec()]);
    }

    #[test]
    fn a_write_that_fails_says_so() {
        let mut device = std::fs::File::open("/dev/null").unwrap();

        // The device was opened for reading only.
        let written = InputEvent::new(EV_KEY, 1, 1).write(&mut device);

        assert!(written.is_err());
    }
}
