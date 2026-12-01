//! frames png --width <w> --height <h> --stride <bytes> <dump> <out.png>
//!     Turns a framebuffer dump saved by the device harness into a PNG.
//!
//! frames compare [--tolerance <n>] [--mask x,y,w,h]... [--masks <file>]
//!                [--diff <out.png>] <a.png> <b.png>
//!     Counts the pixels where a channel differs by more than the tolerance
//!     (1 by default: 1/255 per channel), outside the masked rectangles.
//!     Exits 0 when none does, 1 when some do, 2 on any error.

#![forbid(unsafe_code)]

use std::process::ExitCode;

use frames::{Dump, Error, Image, Rect, compare};

const USAGE: &str = "usage: frames png --width <w> --height <h> --stride <bytes> <dump> <out.png>
       frames compare [--tolerance <n>] [--mask x,y,w,h]... [--masks <file>] [--diff <out.png>] <a.png> <b.png>";

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let result = match args.first().map(String::as_str) {
        Some("png") => to_png(&args[1..]).map(|()| ExitCode::SUCCESS),
        Some("compare") => compare_frames(&args[1..]),
        _ => Err(Error(USAGE.into())),
    };
    result.unwrap_or_else(|e| {
        eprintln!("frames: {e}");
        ExitCode::from(2)
    })
}

/// The `--name value` options of a command line, and its operands.
type Parsed = (Vec<(String, String)>, Vec<String>);

fn options(args: &[String], names: &[&str]) -> Result<Parsed, Error> {
    let mut found = Vec::new();
    let mut operands = Vec::new();
    let mut args = args.iter();
    while let Some(arg) = args.next() {
        if names.contains(&arg.as_str()) {
            let value = args
                .next()
                .ok_or_else(|| Error(format!("{arg} needs a value")))?;
            found.push((arg.clone(), value.clone()));
        } else if arg.starts_with("--") {
            return Err(Error(format!("unknown option {arg}\n{USAGE}")));
        } else {
            operands.push(arg.clone());
        }
    }
    Ok((found, operands))
}

fn number<T: std::str::FromStr>(name: &str, value: &str) -> Result<T, Error> {
    value
        .parse()
        .map_err(|_| Error(format!("{name} is not a number: {value}")))
}

fn read(path: &str) -> Result<Vec<u8>, Error> {
    std::fs::read(path).map_err(|e| Error(format!("{path}: {e}")))
}

fn write(path: &str, bytes: &[u8]) -> Result<(), Error> {
    std::fs::write(path, bytes).map_err(|e| Error(format!("{path}: {e}")))
}

fn to_png(args: &[String]) -> Result<(), Error> {
    let (found, operands) = options(args, &["--width", "--height", "--stride"])?;
    let mut dump = Dump {
        width: 0,
        height: 0,
        stride: 0,
    };
    for (name, value) in &found {
        match name.as_str() {
            "--width" => dump.width = number(name, value)?,
            "--height" => dump.height = number(name, value)?,
            _ => dump.stride = number(name, value)?,
        }
    }
    let [input, output] = &operands[..] else {
        return Err(Error(USAGE.into()));
    };
    if dump.width == 0 || dump.height == 0 {
        return Err(Error("--width and --height are needed".into()));
    }
    if dump.stride == 0 {
        dump.stride = dump.width * 4;
    }
    let image = dump.read(&read(input)?)?;
    write(output, &image.write_png()?)
}

fn compare_frames(args: &[String]) -> Result<ExitCode, Error> {
    let (found, operands) = options(args, &["--tolerance", "--mask", "--masks", "--diff"])?;
    let mut tolerance = 1;
    let mut masks = Vec::new();
    let mut diff = None;
    for (name, value) in &found {
        match name.as_str() {
            "--tolerance" => tolerance = number(name, value)?,
            "--mask" => masks.push(Rect::parse(value)?),
            "--masks" => {
                let text = String::from_utf8_lossy(&read(value)?).into_owned();
                masks.extend(Rect::parse_list(&text)?);
            }
            _ => diff = Some(value.clone()),
        }
    }
    let [a, b] = &operands[..] else {
        return Err(Error(USAGE.into()));
    };
    let result = compare(
        &Image::read_png(&read(a)?)?,
        &Image::read_png(&read(b)?)?,
        tolerance,
        &masks,
    )?;
    let total = u64::from(result.map.width()) * u64::from(result.map.height());
    println!("differing pixels: {} of {total}", result.differing);
    println!("largest channel difference: {}", result.largest);
    if let Some(r) = result.bounds {
        println!("differing region: {},{},{},{}", r.x, r.y, r.width, r.height);
    }
    if let Some(path) = diff {
        write(&path, &result.map.write_png()?)?;
    }
    Ok(if result.differing == 0 {
        ExitCode::SUCCESS
    } else {
        ExitCode::from(1)
    })
}
