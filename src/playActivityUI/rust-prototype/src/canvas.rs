//! PROTOTYPE. What replaces SDL surfaces: a 32-bit pixel buffer and the three
//! SDL operations playActivityUI needs (blit, per-pixel alpha blend, stretch).

use std::fs::File;
use std::io::BufWriter;

/// Pixels are 0xAARRGGBB, the layout of SDL's 32-bit surfaces and of /dev/fb0.
pub struct Surface {
    pub w: i32,
    pub h: i32,
    pub px: Vec<u32>,
    /// SDL_SRCALPHA: blend on blit instead of copying.
    pub alpha: bool,
}

impl Surface {
    pub fn new(w: i32, h: i32, alpha: bool) -> Surface {
        Surface { w, h, px: vec![0; (w.max(0) * h.max(0)) as usize], alpha }
    }

    /// IMG_Load for PNG files.
    pub fn load_png(path: &str) -> Option<Surface> {
        let mut decoder = png::Decoder::new(File::open(path).ok()?);
        decoder.set_transformations(png::Transformations::EXPAND | png::Transformations::STRIP_16);
        let mut reader = decoder.read_info().ok()?;
        let mut buf = vec![0; reader.output_buffer_size()];
        let info = reader.next_frame(&mut buf).ok()?;
        let (w, h) = (info.width as i32, info.height as i32);
        let n = (w * h) as usize;
        let argb = |r: u8, g: u8, b: u8, a: u8| {
            (a as u32) << 24 | (r as u32) << 16 | (g as u32) << 8 | b as u32
        };
        let (px, alpha): (Vec<u32>, bool) = match info.color_type {
            png::ColorType::Rgb => {
                (buf[..n * 3].chunks_exact(3).map(|p| argb(p[0], p[1], p[2], 255)).collect(), false)
            }
            png::ColorType::Rgba => {
                (buf[..n * 4].chunks_exact(4).map(|p| argb(p[0], p[1], p[2], p[3])).collect(), true)
            }
            png::ColorType::Grayscale => {
                (buf[..n].iter().map(|&v| argb(v, v, v, 255)).collect(), false)
            }
            png::ColorType::GrayscaleAlpha => {
                (buf[..n * 2].chunks_exact(2).map(|p| argb(p[0], p[0], p[0], p[1])).collect(), true)
            }
            png::ColorType::Indexed => return None, // EXPAND removes it
        };
        Some(Surface { w, h, px, alpha })
    }

    /// SDL_BlitSurface(src, NULL, self, &{x, y}), clipped to self.
    pub fn blit(&mut self, src: &Surface, x: i32, y: i32) {
        let x0 = x.max(0);
        let y0 = y.max(0);
        let x1 = (x + src.w).min(self.w);
        let y1 = (y + src.h).min(self.h);
        for dy in y0..y1 {
            let srow = ((dy - y) * src.w) as usize;
            let drow = (dy * self.w) as usize;
            for dx in x0..x1 {
                let s = src.px[srow + (dx - x) as usize];
                let d = &mut self.px[drow + dx as usize];
                *d = if src.alpha { blend(s, *d) } else { s | 0xFF00_0000 };
            }
        }
    }

    /// SDL_SoftStretch of the whole surface into a new one of `dw` x `dh`:
    /// SDL 1.2's nearest-neighbour stepping, copied so thumbnails match.
    pub fn soft_stretch(&self, dw: i32, dh: i32) -> Surface {
        let mut dst = Surface::new(dw, dh, self.alpha);
        if dw <= 0 || dh <= 0 || self.w <= 0 || self.h <= 0 {
            return dst;
        }
        let inc_y = ((self.h as i64) << 16) / dh as i64;
        let inc_x = ((self.w as i64) << 16) / dw as i64;
        let mut pos_y: i64 = 0x10000;
        let mut src_row: i32 = 0;
        let mut row_start = 0usize;
        for dst_row in 0..dh {
            while pos_y >= 0x10000 {
                row_start = (src_row.min(self.h - 1) * self.w) as usize;
                src_row += 1;
                pos_y -= 0x10000;
            }
            let mut pos_x: i64 = 0x10000;
            let mut sx: usize = 0;
            let mut pixel = 0u32;
            for dx in 0..dw {
                while pos_x >= 0x10000 {
                    pixel = self.px[row_start + sx.min(self.w as usize - 1)];
                    sx += 1;
                    pos_x -= 0x10000;
                }
                dst.px[(dst_row * dw + dx) as usize] = pixel;
                pos_x += inc_x;
            }
            pos_y += inc_y;
        }
        dst
    }

    /// Prototype only: dump a frame so it can be compared with the C original.
    pub fn save_png(&self, path: &str) -> std::io::Result<()> {
        let mut enc = png::Encoder::new(BufWriter::new(File::create(path)?), self.w as u32, self.h as u32);
        enc.set_color(png::ColorType::Rgb);
        enc.set_depth(png::BitDepth::Eight);
        let mut writer = enc.write_header()?;
        let bytes: Vec<u8> =
            self.px.iter().flat_map(|p| [(p >> 16) as u8, (p >> 8) as u8, *p as u8]).collect();
        writer.write_image_data(&bytes)?;
        Ok(())
    }
}

/// SDL 1.2's BlitRGBtoRGBPixelAlpha, bit for bit.
fn blend(s: u32, d: u32) -> u32 {
    let a = s >> 24;
    match a {
        0 => d,
        255 => s,
        _ => {
            let s1 = s & 0x00FF_00FF;
            let d1 = d & 0x00FF_00FF;
            let rb = d1.wrapping_add(s1.wrapping_sub(d1).wrapping_mul(a) >> 8) & 0x00FF_00FF;
            let sg = s & 0x0000_FF00;
            let dg = d & 0x0000_FF00;
            let g = dg.wrapping_add(sg.wrapping_sub(dg).wrapping_mul(a) >> 8) & 0x0000_FF00;
            rb | g | 0xFF00_0000
        }
    }
}
