//! PROTOTYPE, throwaway. Wayfinder ticket #23: does a Rust program make an
//! audible click by writing PCM to audioserver's pipe?
//!
//! clickprobe [options] <file.wav>
//! clickprobe [options] --tone <hz> <ms>
//!
//!   --route fifo|dsp   fifo: std opens /tmp/audio_fifo_server read-write (default)
//!                      dsp:  libc open of /dev/null, then /dev/dsp through libpadsp.so
//!   --fifo <path>      pipe path for the fifo route
//!   --pad-ms <n>       silence written after the sound (default 0)
//!   --lead-ms <n>      silence written before the sound (default 0)
//!   --chunk <bytes>    bytes per write call (default: everything in one write)
//!   --repeat <n>       play the sound n times (default 1)
//!   --gap-ms <n>       sleep between repeats (default 0)
//!   --gain <percent>   scale the samples (default 100)
//!   --no-resample      send the WAV's samples as they are
//!   --hold-ms <n>      keep the pipe open this long after the last write
//!   --no-prime         dsp route only: skip the /dev/null open (reproduces the crash)

use std::fs::{File, OpenOptions};
use std::io::Write;
use std::os::unix::io::{AsRawFd, FromRawFd};
use std::time::{Duration, Instant};

const OUT_RATE: u32 = 48_000;
const F_GETPIPE_SZ: i32 = 1032;

extern "C" {
    fn open(path: *const u8, flags: i32, ...) -> i32;
    fn close(fd: i32) -> i32;
    fn fcntl(fd: i32, cmd: i32, ...) -> i32;
}

struct Wav {
    rate: u32,
    channels: u16,
    bits: u16,
    data: Vec<u8>,
}

fn parse_wav(b: &[u8]) -> Result<Wav, String> {
    if b.len() < 12 || &b[0..4] != b"RIFF" || &b[8..12] != b"WAVE" {
        return Err("not a RIFF/WAVE file".into());
    }
    let le16 = |o: usize| u16::from_le_bytes([b[o], b[o + 1]]);
    let le32 = |o: usize| u32::from_le_bytes([b[o], b[o + 1], b[o + 2], b[o + 3]]);
    let (mut fmt, mut data) = (None, None);
    let mut o = 12;
    while o + 8 <= b.len() {
        let size = le32(o + 4) as usize;
        let body = o + 8;
        let end = (body + size).min(b.len());
        match &b[o..o + 4] {
            b"fmt " if size >= 16 => fmt = Some((le16(body), le16(body + 2), le32(body + 4), le16(body + 14))),
            b"data" => data = Some(b[body..end].to_vec()),
            _ => {}
        }
        o = body + size + (size & 1);
    }
    let (tag, channels, rate, bits) = fmt.ok_or("no fmt chunk")?;
    if tag != 1 {
        return Err(format!("format tag {tag} is not PCM"));
    }
    Ok(Wav { rate, channels, bits, data: data.ok_or("no data chunk")? })
}

/// Any PCM WAV to interleaved stereo i16 at its own sample rate.
fn to_stereo(w: &Wav) -> Result<Vec<[i16; 2]>, String> {
    let bytes = (w.bits / 8) as usize;
    let ch = w.channels as usize;
    if !(bytes == 1 || bytes == 2) || !(ch == 1 || ch == 2) {
        return Err(format!("unsupported: {} bits, {} channels", w.bits, w.channels));
    }
    let sample = |s: &[u8]| -> i16 {
        if bytes == 1 { ((s[0] as i16) - 128) << 8 } else { i16::from_le_bytes([s[0], s[1]]) }
    };
    Ok(w.data
        .chunks_exact(bytes * ch)
        .map(|f| {
            let l = sample(&f[..bytes]);
            let r = if ch == 2 { sample(&f[bytes..]) } else { l };
            [l, r]
        })
        .collect())
}

/// Linear interpolation. Good enough for a click.
fn resample(src: &[[i16; 2]], from: u32, to: u32) -> Vec<[i16; 2]> {
    if from == to || src.is_empty() {
        return src.to_vec();
    }
    let n = (src.len() as u64 * to as u64 / from as u64) as usize;
    (0..n)
        .map(|i| {
            let pos = i as f64 * from as f64 / to as f64;
            let a = pos.floor() as usize;
            let b = (a + 1).min(src.len() - 1);
            let t = pos - a as f64;
            let mix = |c: usize| (src[a][c] as f64 * (1.0 - t) + src[b][c] as f64 * t).round() as i16;
            [mix(0), mix(1)]
        })
        .collect()
}

fn tone(hz: f64, ms: u32) -> Vec<[i16; 2]> {
    let n = (OUT_RATE as u64 * ms as u64 / 1000) as usize;
    let fade = (OUT_RATE / 200) as usize; // 5 ms
    (0..n)
        .map(|i| {
            let env = (i.min(n - 1 - i) as f64 / fade as f64).min(1.0);
            let s = (2.0 * std::f64::consts::PI * hz * i as f64 / OUT_RATE as f64).sin();
            let v = (s * env * 12000.0) as i16;
            [v, v]
        })
        .collect()
}

fn silence(ms: u32) -> Vec<u8> {
    vec![0u8; (OUT_RATE as usize * ms as usize / 1000) * 4]
}

fn open_fifo(path: &str) -> std::io::Result<File> {
    // No create: a missing pipe must stay missing, not become a regular file.
    OpenOptions::new().read(true).write(true).open(path)
}

fn open_dsp(prime: bool) -> std::io::Result<File> {
    unsafe {
        if prime {
            let n = open(b"/dev/null\0".as_ptr(), 0);
            eprintln!("dsp: primed the shim with libc open(/dev/null) = {n}");
            if n >= 0 {
                close(n);
            }
        }
        let fd = open(b"/dev/dsp\0".as_ptr(), 1 /* O_WRONLY */);
        if fd < 0 {
            return Err(std::io::Error::last_os_error());
        }
        Ok(File::from_raw_fd(fd))
    }
}

fn main() {
    let mut route = "fifo".to_string();
    let mut fifo = "/tmp/audio_fifo_server".to_string();
    let (mut pad, mut lead, mut chunk, mut repeat, mut gap, mut gain, mut hold) = (0u32, 0u32, 0usize, 1u32, 0u32, 100i32, 0u32);
    let (mut no_resample, mut prime) = (false, true);
    let mut tone_arg: Option<(f64, u32)> = None;
    let mut file: Option<String> = None;

    let mut args = std::env::args().skip(1);
    while let Some(a) = args.next() {
        let mut val = || args.next().unwrap_or_else(|| { eprintln!("missing value for {a}"); std::process::exit(2) });
        match a.as_str() {
            "--route" => route = val(),
            "--fifo" => fifo = val(),
            "--pad-ms" => pad = val().parse().unwrap(),
            "--lead-ms" => lead = val().parse().unwrap(),
            "--chunk" => chunk = val().parse().unwrap(),
            "--repeat" => repeat = val().parse().unwrap(),
            "--gap-ms" => gap = val().parse().unwrap(),
            "--gain" => gain = val().parse().unwrap(),
            "--hold-ms" => hold = val().parse().unwrap(),
            "--no-resample" => no_resample = true,
            "--no-prime" => prime = false,
            "--tone" => tone_arg = Some((val().parse().unwrap(), val().parse().unwrap())),
            _ => file = Some(a),
        }
    }

    let frames = if let Some((hz, ms)) = tone_arg {
        eprintln!("source: tone {hz} Hz, {ms} ms");
        tone(hz, ms)
    } else {
        let path = file.unwrap_or_else(|| { eprintln!("usage: clickprobe [options] <file.wav> | --tone <hz> <ms>"); std::process::exit(2) });
        let bytes = std::fs::read(&path).unwrap_or_else(|e| { eprintln!("read {path}: {e}"); std::process::exit(1) });
        let wav = parse_wav(&bytes).unwrap_or_else(|e| { eprintln!("{path}: {e}"); std::process::exit(1) });
        let stereo = to_stereo(&wav).unwrap_or_else(|e| { eprintln!("{path}: {e}"); std::process::exit(1) });
        eprintln!(
            "source: {path}: {} Hz, {} ch, {} bit, {} frames, {:.1} ms",
            wav.rate, wav.channels, wav.bits, stereo.len(),
            stereo.len() as f64 * 1000.0 / wav.rate as f64
        );
        if no_resample { stereo } else { resample(&stereo, wav.rate, OUT_RATE) }
    };

    let mut pcm = Vec::with_capacity(frames.len() * 4);
    for f in &frames {
        for c in f {
            let v = (*c as i32 * gain / 100).clamp(i16::MIN as i32, i16::MAX as i32) as i16;
            pcm.extend_from_slice(&v.to_le_bytes());
        }
    }
    eprintln!("output: S16LE {OUT_RATE} Hz stereo, {} frames, {} bytes, {:.1} ms, gain {gain}%",
        frames.len(), pcm.len(), frames.len() as f64 * 1000.0 / OUT_RATE as f64);

    let t0 = Instant::now();
    let opened = match route.as_str() {
        "fifo" => open_fifo(&fifo),
        "dsp" => open_dsp(prime),
        other => { eprintln!("unknown route {other}"); std::process::exit(2) }
    };
    let mut out = match opened {
        Ok(f) => f,
        Err(e) => {
            eprintln!("open ({route}) failed after {:?}: {e} (os error {:?})", t0.elapsed(), e.raw_os_error());
            std::process::exit(3);
        }
    };
    let pipe_size = unsafe { fcntl(out.as_raw_fd(), F_GETPIPE_SZ) };
    let kind = out.metadata().map(|m| {
        use std::os::unix::fs::FileTypeExt;
        if m.file_type().is_fifo() { "fifo" } else if m.file_type().is_char_device() { "char device" } else { "other" }
    }).unwrap_or("?");
    eprintln!("open ({route}) ok in {:?}: fd {}, {kind}, pipe size {pipe_size}", t0.elapsed(), out.as_raw_fd());

    let lead_buf = silence(lead);
    let pad_buf = silence(pad);
    for n in 0..repeat {
        let t = Instant::now();
        let mut calls = 0;
        let mut send = |buf: &[u8], out: &mut File| {
            if buf.is_empty() { return; }
            let step = if chunk == 0 { buf.len() } else { chunk };
            for part in buf.chunks(step) {
                if let Err(e) = out.write_all(part) {
                    eprintln!("write failed: {e}");
                    std::process::exit(4);
                }
                calls += 1;
            }
        };
        send(&lead_buf, &mut out);
        send(&pcm, &mut out);
        send(&pad_buf, &mut out);
        let total = lead_buf.len() + pcm.len() + pad_buf.len();
        eprintln!("play {}: wrote {total} bytes ({:.1} ms of audio) in {calls} write(s), took {:?}",
            n + 1, total as f64 / 192.0, t.elapsed());
        if gap > 0 && n + 1 < repeat {
            std::thread::sleep(Duration::from_millis(gap as u64));
        }
    }
    if hold > 0 {
        std::thread::sleep(Duration::from_millis(hold as u64));
    }
    drop(out);
    eprintln!("done in {:?}", t0.elapsed());
}
