//! PROTOTYPE, and not part of the Port: playActivityUI has no sound. This is
//! the probe for "can a sound be played through libmi_ao.so from Rust?".
//! `playActivityUI --sound-probe <file.wav>` plays one 16-bit PCM WAV.
//!
//! The vendor libraries are opened with dlopen so the Port itself does not
//! depend on them. Layouts are from mi_aio_datatype.h in the toolchain image.

use std::ffi::{c_void, CString};
use std::time::Duration;

#[repr(C)]
#[derive(Default, Debug)]
struct AudioAttr {
    samplerate: u32,
    bitwidth: u32,  // 0 = 16 bit
    workmode: u32,  // 0 = I2S master
    soundmode: u32, // 0 = mono, 1 = stereo
    frm_num: u32,
    pt_num_per_frm: u32,
    codec_chn_cnt: u32,
    chn_cnt: u32,
    i2s_fmt: u32,
    i2s_mclk: u32,
    i2s_sync_clock: u8,
}

#[repr(C)]
struct AudioFrame {
    bitwidth: u32,
    soundmode: u32,
    vir_addr: [*mut c_void; 16],
    timestamp: u64,
    seq: u32,
    len: u32,
    pool_id: [u32; 2],
    src_pcm_vir_addr: [*mut c_void; 16],
    src_pcm_len: u32,
}

type Fn0 = unsafe extern "C" fn() -> i32;
type FnDev = unsafe extern "C" fn(i32) -> i32;
type FnDevChn = unsafe extern "C" fn(i32, i32) -> i32;
type FnAttr = unsafe extern "C" fn(i32, *mut AudioAttr) -> i32;
type FnSend = unsafe extern "C" fn(i32, i32, *mut AudioFrame, i32) -> i32;
type FnGetVol = unsafe extern "C" fn(i32, *mut i32) -> i32;

unsafe fn lib(name: &str) -> Result<*mut c_void, String> {
    let c = CString::new(name).unwrap();
    let h = libc::dlopen(c.as_ptr(), libc::RTLD_NOW | libc::RTLD_GLOBAL);
    if h.is_null() {
        let err = std::ffi::CStr::from_ptr(libc::dlerror()).to_string_lossy().into_owned();
        return Err(format!("dlopen {name}: {err}"));
    }
    Ok(h)
}

unsafe fn sym<T: Copy>(h: *mut c_void, name: &str) -> Result<T, String> {
    let c = CString::new(name).unwrap();
    let p = libc::dlsym(h, c.as_ptr());
    if p.is_null() {
        return Err(format!("dlsym {name}: not found"));
    }
    Ok(std::mem::transmute_copy::<*mut c_void, T>(&p))
}

struct Wav {
    rate: u32,
    channels: u16,
    data: Vec<u8>,
}

fn read_wav(path: &str) -> Result<Wav, String> {
    let b = std::fs::read(path).map_err(|e| format!("{path}: {e}"))?;
    if b.len() < 12 || &b[0..4] != b"RIFF" || &b[8..12] != b"WAVE" {
        return Err("not a RIFF/WAVE file".into());
    }
    let u16le = |o: usize| u16::from_le_bytes([b[o], b[o + 1]]);
    let u32le = |o: usize| u32::from_le_bytes([b[o], b[o + 1], b[o + 2], b[o + 3]]);
    let (mut rate, mut channels, mut bits, mut data) = (0, 0, 0, None);
    let mut o = 12;
    while o + 8 <= b.len() {
        let size = u32le(o + 4) as usize;
        let body = o + 8;
        let end = (body + size).min(b.len());
        match &b[o..o + 4] {
            b"fmt " => {
                channels = u16le(body + 2);
                rate = u32le(body + 4);
                bits = u16le(body + 14);
            }
            b"data" => data = Some(b[body..end].to_vec()),
            _ => {}
        }
        o = body + size + (size & 1);
    }
    eprintln!("[proto] wav: {rate} Hz, {channels} ch, {bits} bit");
    if bits != 16 {
        return Err(format!("only 16-bit PCM is handled, got {bits}"));
    }
    Ok(Wav { rate, channels, data: data.ok_or("no data chunk")? })
}

pub fn run(path: &str) -> Result<(), String> {
    let mut wav = read_wav(path)?;
    unsafe {
        // libmi_ao.so uses CamOs* and MI_COMMON symbols without declaring the libraries.
        lib("libcam_os_wrapper.so")?;
        lib("libmi_common.so")?;
        let sys = lib("libmi_sys.so")?;
        let ao = lib("libmi_ao.so")?;
        let sys_init: Fn0 = sym(sys, "MI_SYS_Init")?;
        let sys_exit: Fn0 = sym(sys, "MI_SYS_Exit")?;
        let set_attr: FnAttr = sym(ao, "MI_AO_SetPubAttr")?;
        let enable: FnDev = sym(ao, "MI_AO_Enable")?;
        let disable: FnDev = sym(ao, "MI_AO_Disable")?;
        let enable_chn: FnDevChn = sym(ao, "MI_AO_EnableChn")?;
        let disable_chn: FnDevChn = sym(ao, "MI_AO_DisableChn")?;
        let send: FnSend = sym(ao, "MI_AO_SendFrame")?;
        let get_vol: FnGetVol = sym(ao, "MI_AO_GetVolume")?;

        const SAMPLES: u32 = 2048;
        eprintln!("[proto] MI_SYS_Init -> {:#x}", sys_init());
        let mut attr = AudioAttr {
            samplerate: wav.rate,
            soundmode: if wav.channels == 2 { 1 } else { 0 },
            frm_num: 6,
            pt_num_per_frm: SAMPLES,
            chn_cnt: wav.channels as u32,
            ..Default::default()
        };
        eprintln!("[proto] MI_AO_SetPubAttr -> {:#x}", set_attr(0, &mut attr));
        eprintln!("[proto] MI_AO_Enable -> {:#x}", enable(0));
        eprintln!("[proto] MI_AO_EnableChn -> {:#x}", enable_chn(0, 0));
        let mut db = 0i32;
        let r = get_vol(0, &mut db);
        eprintln!("[proto] MI_AO_GetVolume -> {r:#x}, {db} dB");

        let chunk = (SAMPLES * wav.channels as u32 * 2) as usize;
        let (mut sent, mut failed) = (0, 0);
        for part in wav.data.chunks_mut(chunk) {
            let mut frame: AudioFrame = std::mem::zeroed();
            frame.soundmode = attr.soundmode;
            frame.vir_addr[0] = part.as_mut_ptr() as *mut c_void;
            frame.len = part.len() as u32;
            let mut tries = 0;
            loop {
                let r = send(0, 0, &mut frame, 100);
                if r == 0 {
                    sent += 1;
                    break;
                }
                tries += 1;
                if tries == 1 {
                    eprintln!("[proto] MI_AO_SendFrame -> {r:#x}, retrying");
                }
                if tries > 200 {
                    failed += 1;
                    break;
                }
                std::thread::sleep(Duration::from_millis(5));
            }
        }
        eprintln!("[proto] frames sent {sent}, dropped {failed}");
        // let the device drain what it buffered
        std::thread::sleep(Duration::from_millis(600));
        eprintln!("[proto] MI_AO_DisableChn -> {:#x}", disable_chn(0, 0));
        eprintln!("[proto] MI_AO_Disable -> {:#x}", disable(0));
        eprintln!("[proto] MI_SYS_Exit -> {:#x}", sys_exit());
    }
    Ok(())
}

/// The second probe: the path Onion's C programs take. With `libpadsp.so`
/// preloaded (MainUI's launch command does that), `/dev/dsp` is an OSS device
/// served by Onion's `audioserver`, which owns MI_AO while Onion runs.
/// libpadsp hooks `open`, not `open64`, so this goes through `libc::open`
/// instead of `std::fs::File`.
pub fn run_dsp(path: &str) -> Result<(), String> {
    const SNDCTL_DSP_SPEED: u32 = 0xC004_5002;
    const SNDCTL_DSP_SETFMT: u32 = 0xC004_5005;
    const SNDCTL_DSP_CHANNELS: u32 = 0xC004_5006;
    const AFMT_S16_LE: i32 = 0x10;

    let wav = read_wav(path)?;
    unsafe {
        eprintln!("[proto] dsp: opening");
        let fd = libc::open(c"/dev/dsp".as_ptr(), libc::O_WRONLY);
        eprintln!("[proto] dsp: open -> {fd}");
        if fd < 0 {
            return Err(format!("open /dev/dsp: {}", std::io::Error::last_os_error()));
        }
        let mut fmt = AFMT_S16_LE;
        let mut channels = wav.channels as i32;
        let mut rate = wav.rate as i32;
        let r1 = libc::ioctl(fd, SNDCTL_DSP_SETFMT as _, &mut fmt);
        eprintln!("[proto] dsp: SETFMT done");
        let r2 = libc::ioctl(fd, SNDCTL_DSP_CHANNELS as _, &mut channels);
        let r3 = libc::ioctl(fd, SNDCTL_DSP_SPEED as _, &mut rate);
        eprintln!("[proto] dsp: SETFMT {r1} -> {fmt:#x}, CHANNELS {r2} -> {channels}, SPEED {r3} -> {rate}");
        let mut off = 0;
        while off < wav.data.len() {
            let n = libc::write(fd, wav.data[off..].as_ptr() as *const c_void, wav.data.len() - off);
            if n <= 0 {
                let e = std::io::Error::last_os_error();
                libc::close(fd);
                return Err(format!("write /dev/dsp after {off} bytes: {e}"));
            }
            off += n as usize;
        }
        eprintln!("[proto] dsp: wrote {off} bytes");
        std::thread::sleep(Duration::from_millis(600));
        libc::close(fd);
    }
    Ok(())
}
