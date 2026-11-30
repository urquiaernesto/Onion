//! PROTOTYPE. What replaces SDL_ttf + FreeType: `ab_glyph`, laid out with
//! SDL_ttf 2.0.11's own rules (integer pen, ascent-based baseline) so the only
//! difference left is the rasteriser.
//!
//! The first take used `fontdue`. It parses every glyph when a font is opened:
//! on the Miyoo Mini Plus, opening wqy-microhei.ttc took 9.8 s and 73 MB.
//! `ab_glyph` reads glyphs on demand from the mapped file, as FreeType does.

use ab_glyph::{Font, FontRef, PxScale, ScaleFont};

use crate::canvas::Surface;

pub type Color = (u8, u8, u8);

pub type FontData = FontRef<'static>;

pub struct Face {
    font: FontData,
    scale: PxScale,
    ascent: i32,
    height: i32,
}

/// Maps the font file read-only and leaves it mapped for the life of the process.
pub fn load_font(path: &str) -> Option<FontData> {
    let file = std::fs::File::open(path).ok()?;
    let len = file.metadata().ok()?.len() as usize;
    let data: &'static [u8] = unsafe {
        use std::os::fd::AsRawFd;
        let p = libc::mmap(std::ptr::null_mut(), len, libc::PROT_READ, libc::MAP_PRIVATE, file.as_raw_fd(), 0);
        if p == libc::MAP_FAILED {
            return None;
        }
        // SAFETY: the mapping is never unmapped, so the slice lives as long as the process.
        std::slice::from_raw_parts(p as *const u8, len)
    };
    FontRef::try_from_slice_and_index(data, 0).ok()
}

impl Face {
    /// TTF_OpenFont(path, ptsize). SDL_ttf asks FreeType for 72 dpi, so points are pixels per em.
    pub fn new(font: &FontData, ptsize: i32) -> Face {
        let em = font.units_per_em().unwrap_or(1000.0);
        let scale = PxScale::from(ptsize as f32 * font.height_unscaled() / em);
        let scaled = font.as_scaled(scale);
        let ascent = scaled.ascent().ceil() as i32;
        let descent = scaled.descent().ceil() as i32;
        Face { font: font.clone(), scale, ascent, height: ascent - descent + 1 }
    }

    /// TTF_RenderUTF8_Blended: an alpha surface in `color`, or None when the text has no width.
    pub fn render(&self, text: &str, color: Color) -> Option<Surface> {
        let scaled = self.font.as_scaled(self.scale);
        let mut outlines = Vec::new();
        let (mut pen, mut minx, mut maxx) = (0i32, 0i32, 0i32);
        let mut prev = None;
        for ch in text.chars() {
            let id = scaled.glyph_id(ch);
            if let Some(p) = prev {
                pen += scaled.kern(p, id).floor() as i32;
            }
            let advance = scaled.h_advance(id).round() as i32;
            let mut glyph_minx = 0;
            let mut glyph_maxx = 0;
            if let Some(o) = self.font.outline_glyph(id.with_scale(self.scale)) {
                let b = o.px_bounds();
                glyph_minx = b.min.x as i32;
                glyph_maxx = b.max.x as i32;
                outlines.push((pen + glyph_minx, self.ascent + b.min.y as i32, o));
            }
            minx = minx.min(pen + glyph_minx);
            maxx = maxx.max(pen + advance.max(glyph_maxx));
            pen += advance;
            prev = Some(id);
        }
        let width = maxx - minx;
        if width <= 0 {
            return None;
        }
        let rgb = (color.0 as u32) << 16 | (color.1 as u32) << 8 | color.2 as u32;
        let mut out = Surface::new(width, self.height, true);
        for (gx, gy, outline) in &outlines {
            outline.draw(|col, row, coverage| {
                let x = gx - minx.min(0) + col as i32;
                let y = gy + row as i32;
                if x >= 0 && x < out.w && y >= 0 && y < out.h {
                    let a = (coverage.clamp(0.0, 1.0) * 255.0 + 0.5) as u32;
                    let p = &mut out.px[(y * out.w + x) as usize];
                    *p = rgb | (*p >> 24).max(a) << 24;
                }
            });
        }
        Some(out)
    }
}
