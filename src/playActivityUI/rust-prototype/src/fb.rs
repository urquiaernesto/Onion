//! PROTOTYPE. What replaces SDL video: the direct `/dev/fb0` path that
//! `src/common/system/display.h` already uses for bootScreen, gameSwitcher and
//! infoPanel. All the `unsafe` a screen needs is in this file.

use std::io;

use crate::canvas::Surface;

const FBIOGET_VSCREENINFO: u32 = 0x4600;
const FBIOPUT_VSCREENINFO: u32 = 0x4601;
const FBIOGET_FSCREENINFO: u32 = 0x4602;

#[repr(C)]
#[derive(Default, Debug, Clone, Copy)]
struct Bitfield {
    offset: u32,
    length: u32,
    msb_right: u32,
}

#[repr(C)]
#[derive(Default, Debug, Clone, Copy)]
struct VarScreeninfo {
    xres: u32,
    yres: u32,
    xres_virtual: u32,
    yres_virtual: u32,
    xoffset: u32,
    yoffset: u32,
    bits_per_pixel: u32,
    grayscale: u32,
    red: Bitfield,
    green: Bitfield,
    blue: Bitfield,
    transp: Bitfield,
    nonstd: u32,
    activate: u32,
    height: u32,
    width: u32,
    accel_flags: u32,
    pixclock: u32,
    left_margin: u32,
    right_margin: u32,
    upper_margin: u32,
    lower_margin: u32,
    hsync_len: u32,
    vsync_len: u32,
    sync: u32,
    vmode: u32,
    rotate: u32,
    colorspace: u32,
    reserved: [u32; 4],
}

#[repr(C)]
#[derive(Default, Debug, Clone, Copy)]
struct FixScreeninfo {
    id: [u8; 16],
    smem_start: libc::c_ulong,
    smem_len: u32,
    type_: u32,
    type_aux: u32,
    visual: u32,
    xpanstep: u16,
    ypanstep: u16,
    ywrapstep: u16,
    line_length: u32,
    mmio_start: libc::c_ulong,
    mmio_len: u32,
    accel: u32,
    capabilities: u16,
    reserved: [u16; 2],
}

pub struct Framebuffer {
    fd: libc::c_int,
    map: *mut u32,
    len: usize,
    pub xres: i32,
    pub yres: i32,
    buffers: i32,
}

impl Framebuffer {
    /// display_init(true): open, reset the pan offset, map every buffer.
    pub fn open() -> io::Result<Framebuffer> {
        unsafe {
            let fd = libc::open(c"/dev/fb0".as_ptr(), libc::O_RDWR);
            if fd < 0 {
                return Err(io::Error::last_os_error());
            }
            let mut fix = FixScreeninfo::default();
            let mut var = VarScreeninfo::default();
            if libc::ioctl(fd, FBIOGET_FSCREENINFO as _, &mut fix) < 0
                || libc::ioctl(fd, FBIOGET_VSCREENINFO as _, &mut var) < 0
            {
                let e = io::Error::last_os_error();
                libc::close(fd);
                return Err(e);
            }
            eprintln!(
                "[proto] fb0 before reset: {}x{} virtual {}x{} yoffset {} bpp {} smem_len {} line_length {}",
                var.xres, var.yres, var.xres_virtual, var.yres_virtual, var.yoffset,
                var.bits_per_pixel, fix.smem_len, fix.line_length
            );
            var.yoffset = 0;
            libc::ioctl(fd, FBIOPUT_VSCREENINFO as _, &var);

            let len = fix.smem_len as usize;
            let map = libc::mmap(
                std::ptr::null_mut(),
                len,
                libc::PROT_READ | libc::PROT_WRITE,
                libc::MAP_SHARED,
                fd,
                0,
            );
            if map == libc::MAP_FAILED {
                let e = io::Error::last_os_error();
                libc::close(fd);
                return Err(e);
            }
            Ok(Framebuffer {
                fd,
                map: map as *mut u32,
                len,
                xres: var.xres as i32,
                yres: var.yres as i32,
                buffers: (var.yres_virtual / var.yres.max(1)) as i32,
            })
        }
    }

    /// render() in sdl_direct_fb.h: the panel is mounted upside down, so the
    /// frame is written rotated 180 degrees, into every buffer.
    pub fn present(&mut self, screen: &Surface) {
        let (xres, yres) = (self.xres as usize, self.yres as usize);
        let w = (screen.w as usize).min(xres);
        let h = (screen.h as usize).min(yres);
        let total = self.len / 4;
        // SAFETY: the mapping is `len` bytes long and stays mapped until drop.
        let fb = unsafe { std::slice::from_raw_parts_mut(self.map, total) };
        for b in 0..self.buffers as usize {
            for y in 0..h {
                let row = (b * yres + (yres - 1 - y)) * xres;
                let src = &screen.px[y * screen.w as usize..][..w];
                for (x, p) in src.iter().enumerate() {
                    if let Some(d) = fb.get_mut(row + (xres - 1 - x)) {
                        *d = *p | 0xFF00_0000;
                    }
                }
            }
        }
    }
}

impl Drop for Framebuffer {
    /// display_close()
    fn drop(&mut self) {
        unsafe {
            let mut var = VarScreeninfo::default();
            if libc::ioctl(self.fd, FBIOGET_VSCREENINFO as _, &mut var) == 0 {
                var.yoffset = 0;
                libc::ioctl(self.fd, FBIOPUT_VSCREENINFO as _, &var);
            }
            libc::munmap(self.map as *mut libc::c_void, self.len);
            libc::close(self.fd);
        }
    }
}
