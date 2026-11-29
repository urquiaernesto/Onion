//! PROTOTYPE. What replaces SDL events: `/dev/input/event0` read raw, plus
//! SDL 1.2's key repeat (SDL_EnableKeyRepeat(300, 50)) done by hand.

use std::io;
use std::time::{Duration, Instant};

// linux/input-event-codes.h, as mapped in src/common/system/keymap_hw.h
pub const BTN_B: u16 = 29; // KEY_LEFTCTRL
pub const BTN_Y: u16 = 56; // KEY_LEFTALT
pub const BTN_LEFT: u16 = 105;
pub const BTN_RIGHT: u16 = 106;

const EV_KEY: u16 = 1;
const REPEAT_DELAY: Duration = Duration::from_millis(300);
const REPEAT_INTERVAL: Duration = Duration::from_millis(50);

#[derive(Clone, Copy, PartialEq, PartialOrd, Debug)]
pub enum KeyState {
    Released,
    Pressed,
    Repeating,
}

/// struct input_event on 32-bit ARM with a 32-bit time_t: 16 bytes.
#[repr(C)]
struct InputEvent {
    tv_sec: libc::c_long,
    tv_usec: libc::c_long,
    type_: u16,
    code: u16,
    value: i32,
}

struct Repeat {
    code: u16,
    since: Instant,
    first: bool,
}

pub struct Input {
    fd: libc::c_int,
    pub state: [KeyState; 0x300],
    repeat: Option<Repeat>,
}

impl Input {
    pub fn open() -> io::Result<Input> {
        let fd = unsafe { libc::open(c"/dev/input/event0".as_ptr(), libc::O_RDONLY) };
        if fd < 0 {
            return Err(io::Error::last_os_error());
        }
        Ok(Input { fd, state: [KeyState::Released; 0x300], repeat: None })
    }

    fn key_down(&mut self, code: u16) {
        let s = &mut self.state[code as usize % 0x300];
        *s = if *s != KeyState::Released { KeyState::Repeating } else { KeyState::Pressed };
    }

    /// updateKeystate: drain pending events, sleep 4 ms, say whether a key changed.
    pub fn update(&mut self) -> bool {
        let mut changed = false;
        let mut fds = libc::pollfd { fd: self.fd, events: libc::POLLIN, revents: 0 };
        while unsafe { libc::poll(&mut fds, 1, 0) } > 0 {
            let mut ev = std::mem::MaybeUninit::<InputEvent>::uninit();
            let size = std::mem::size_of::<InputEvent>();
            let n = unsafe { libc::read(self.fd, ev.as_mut_ptr() as *mut libc::c_void, size) };
            if n != size as isize {
                break;
            }
            let ev = unsafe { ev.assume_init() };
            if ev.type_ != EV_KEY {
                continue;
            }
            match ev.value {
                1 => {
                    self.key_down(ev.code);
                    self.repeat = Some(Repeat { code: ev.code, since: Instant::now(), first: true });
                    changed = true;
                }
                0 => {
                    self.state[ev.code as usize % 0x300] = KeyState::Released;
                    if self.repeat.as_ref().is_some_and(|r| r.code == ev.code) {
                        self.repeat = None;
                    }
                    changed = true;
                }
                _ => {} // the kernel's own autorepeat
            }
        }

        // SDL_CheckKeyRepeat
        if let Some(r) = &mut self.repeat {
            let now = Instant::now();
            if r.first {
                if now - r.since > REPEAT_DELAY {
                    r.since = now;
                    r.first = false;
                }
            } else if now - r.since > REPEAT_INTERVAL {
                r.since = now;
                let code = r.code;
                self.key_down(code);
                changed = true;
            }
        }

        std::thread::sleep(Duration::from_millis(4));
        changed
    }

    pub fn get(&self, code: u16) -> KeyState {
        self.state[code as usize]
    }
}

impl Drop for Input {
    fn drop(&mut self) {
        unsafe { libc::close(self.fd) };
    }
}
