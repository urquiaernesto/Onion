//! Frames taken on the Miyoo Mini Plus, as the development machine reads
//! them: a framebuffer dump turned into an image, images read from and
//! written to PNG, and the comparison of two frames.

#![forbid(unsafe_code)]

use std::fmt;

/// An RGB image, row after row from the top left.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Image {
    width: u32,
    height: u32,
    pixels: Vec<[u8; 3]>,
}

#[derive(Debug, PartialEq, Eq)]
pub struct Error(pub String);

impl fmt::Display for Error {
    fn fmt(&self, f: &mut fmt::Formatter) -> fmt::Result {
        f.write_str(&self.0)
    }
}

fn error<T>(message: impl Into<String>) -> Result<T, Error> {
    Err(Error(message.into()))
}

impl Image {
    /// # Panics
    ///
    /// When there are not `width` times `height` pixels.
    pub fn from_pixels(width: u32, height: u32, pixels: Vec<[u8; 3]>) -> Image {
        assert_eq!(pixels.len(), width as usize * height as usize);
        Image {
            width,
            height,
            pixels,
        }
    }

    pub fn width(&self) -> u32 {
        self.width
    }

    pub fn height(&self) -> u32 {
        self.height
    }

    pub fn pixel(&self, x: u32, y: u32) -> [u8; 3] {
        self.pixels[(y * self.width + x) as usize]
    }

    /// Reads a PNG of 8 bits per channel, RGB or RGBA (alpha is dropped),
    /// grey or grey with alpha.
    pub fn read_png(bytes: &[u8]) -> Result<Image, Error> {
        let mut decoder = png::Decoder::new(std::io::Cursor::new(bytes));
        decoder.set_transformations(png::Transformations::EXPAND);
        let mut reader = decoder
            .read_info()
            .or_else(|e| error(format!("not a PNG: {e}")))?;
        let size = reader
            .output_buffer_size()
            .ok_or_else(|| Error("a PNG too large".into()))?;
        let mut buffer = vec![0; size];
        let frame = reader
            .next_frame(&mut buffer)
            .or_else(|e| error(format!("a PNG that cannot be decoded: {e}")))?;
        if frame.bit_depth != png::BitDepth::Eight {
            return error("a PNG of more than 8 bits per channel");
        }
        let channels = frame.color_type.samples();
        let pixels = buffer[..frame.buffer_size()]
            .chunks_exact(frame.line_size)
            .flat_map(|line| line[..frame.width as usize * channels].chunks_exact(channels))
            .map(|p| match channels {
                1 | 2 => [p[0], p[0], p[0]],
                _ => [p[0], p[1], p[2]],
            })
            .collect();
        Ok(Image::from_pixels(frame.width, frame.height, pixels))
    }

    /// Writes the image as an RGB PNG.
    pub fn write_png(&self) -> Result<Vec<u8>, Error> {
        let mut out = Vec::new();
        let mut encoder = png::Encoder::new(&mut out, self.width, self.height);
        encoder.set_color(png::ColorType::Rgb);
        encoder.set_depth(png::BitDepth::Eight);
        let mut writer = encoder
            .write_header()
            .or_else(|e| error(format!("cannot write a PNG: {e}")))?;
        writer
            .write_image_data(self.pixels.as_flattened())
            .or_else(|e| error(format!("cannot write a PNG: {e}")))?;
        writer
            .finish()
            .or_else(|e| error(format!("cannot write a PNG: {e}")))?;
        Ok(out)
    }
}

/// The visible part of `/dev/fb0` as the harness saves it: `height` rows of
/// `stride` bytes, each starting with `width` pixels of 32 bits in the order
/// blue, green, red, alpha. The device stores the screen upside down, so the
/// last pixel saved is the top left one.
#[derive(Clone, Copy, Debug)]
pub struct Dump {
    pub width: u32,
    pub height: u32,
    pub stride: u32,
}

impl Dump {
    pub fn read(&self, raw: &[u8]) -> Result<Image, Error> {
        let (width, height, stride) = (
            self.width as usize,
            self.height as usize,
            self.stride as usize,
        );
        if stride < width * 4 {
            return error(format!(
                "a stride of {stride} bytes cannot hold {width} pixels"
            ));
        }
        if raw.len() < stride * height {
            return error(format!(
                "a dump of {} bytes, where {height} rows of {stride} need {}",
                raw.len(),
                stride * height
            ));
        }
        let mut pixels: Vec<[u8; 3]> = raw
            .chunks_exact(stride)
            .take(height)
            .flat_map(|row| row[..width * 4].as_chunks::<4>().0)
            .map(|p| [p[2], p[1], p[0]])
            .collect();
        pixels.reverse();
        Ok(Image::from_pixels(self.width, self.height, pixels))
    }
}

/// A rectangle of the frame left out of a comparison, such as a text region.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Rect {
    pub x: u32,
    pub y: u32,
    pub width: u32,
    pub height: u32,
}

impl Rect {
    /// Parses `x,y,width,height`.
    pub fn parse(text: &str) -> Result<Rect, Error> {
        let numbers: Vec<u32> = text
            .trim()
            .split(',')
            .map(|n| n.trim().parse())
            .collect::<Result<_, _>>()
            .or_else(|_| error(format!("not a rectangle x,y,width,height: {text}")))?;
        match numbers[..] {
            [x, y, width, height] => Ok(Rect {
                x,
                y,
                width,
                height,
            }),
            _ => error(format!("not a rectangle x,y,width,height: {text}")),
        }
    }

    /// Parses a file of masks: one rectangle per line; blank lines and
    /// lines starting with `#` are ignored.
    pub fn parse_list(text: &str) -> Result<Vec<Rect>, Error> {
        text.lines()
            .map(str::trim)
            .filter(|line| !line.is_empty() && !line.starts_with('#'))
            .map(Rect::parse)
            .collect()
    }

    fn contains(&self, x: u32, y: u32) -> bool {
        x >= self.x && y >= self.y && x - self.x < self.width && y - self.y < self.height
    }
}

/// How two frames differ outside the masks.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Comparison {
    /// Pixels where a channel differs by more than the tolerance.
    pub differing: u64,
    /// The largest difference of any channel outside the masks.
    pub largest: u8,
    /// The smallest rectangle holding every differing pixel.
    pub bounds: Option<Rect>,
    /// White where a pixel differs, grey where it is masked, black elsewhere.
    pub map: Image,
}

/// Compares two frames of the same size, pixel by pixel. A pixel differs
/// when any of its channels differs by more than `tolerance`; pixels inside
/// a mask are not compared.
pub fn compare(a: &Image, b: &Image, tolerance: u8, masks: &[Rect]) -> Result<Comparison, Error> {
    if (a.width, a.height) != (b.width, b.height) {
        return error(format!(
            "frames of different sizes: {}x{} and {}x{}",
            a.width, a.height, b.width, b.height
        ));
    }
    let mut differing = 0;
    let mut largest = 0;
    let mut bounds: Option<(u32, u32, u32, u32)> = None;
    let mut map = Vec::with_capacity(a.pixels.len());
    for y in 0..a.height {
        for x in 0..a.width {
            if masks.iter().any(|m| m.contains(x, y)) {
                map.push([128; 3]);
                continue;
            }
            let (p, q) = (a.pixel(x, y), b.pixel(x, y));
            let delta = (0..3).map(|c| p[c].abs_diff(q[c])).max().unwrap_or(0);
            largest = largest.max(delta);
            if delta > tolerance {
                differing += 1;
                bounds = Some(match bounds {
                    None => (x, y, x, y),
                    Some((x0, y0, x1, y1)) => (x0.min(x), y0.min(y), x1.max(x), y1.max(y)),
                });
                map.push([255; 3]);
            } else {
                map.push([0; 3]);
            }
        }
    }
    Ok(Comparison {
        differing,
        largest,
        bounds: bounds.map(|(x0, y0, x1, y1)| Rect {
            x: x0,
            y: y0,
            width: x1 - x0 + 1,
            height: y1 - y0 + 1,
        }),
        map: Image::from_pixels(a.width, a.height, map),
    })
}
