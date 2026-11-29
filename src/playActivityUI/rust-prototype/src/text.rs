//! PROTOTYPE. What replaces SDL_ttf + FreeType: `fontdue`, laid out with
//! SDL_ttf 2.0.11's own rules (integer pen, ascent-based baseline) so the only
//! difference left is the rasteriser.

use std::rc::Rc;

use crate::canvas::Surface;

pub type Color = (u8, u8, u8);

pub struct Face {
    font: Rc<fontdue::Font>,
    px: f32,
    ascent: i32,
    height: i32,
}

pub fn load_font(path: &str) -> Option<Rc<fontdue::Font>> {
    let data = std::fs::read(path).ok()?;
    fontdue::Font::from_bytes(data, fontdue::FontSettings::default()).ok().map(Rc::new)
}

impl Face {
    /// TTF_OpenFont(path, ptsize). SDL_ttf asks FreeType for 72 dpi, so points are pixels.
    pub fn new(font: &Rc<fontdue::Font>, ptsize: i32) -> Face {
        let px = ptsize as f32;
        let (ascent, descent) = match font.horizontal_line_metrics(px) {
            Some(m) => (m.ascent.ceil() as i32, m.descent.ceil() as i32),
            None => (ptsize, 0),
        };
        Face { font: font.clone(), px, ascent, height: ascent - descent + 1 }
    }

    /// TTF_RenderUTF8_Blended: an alpha surface in `color`, or None when the text has no width.
    pub fn render(&self, text: &str, color: Color) -> Option<Surface> {
        struct Placed {
            x: i32,
            y: i32,
            w: usize,
            h: usize,
            cover: Vec<u8>,
        }
        let mut placed = Vec::new();
        let (mut pen, mut minx, mut maxx) = (0i32, 0i32, 0i32);
        let mut prev: Option<char> = None;
        for ch in text.chars() {
            if let Some(p) = prev {
                if let Some(k) = self.font.horizontal_kern(p, ch, self.px) {
                    pen += k.floor() as i32;
                }
            }
            let (m, cover) = self.font.rasterize(ch, self.px);
            let advance = m.advance_width.round() as i32;
            let glyph_maxx = m.xmin + m.width as i32;
            minx = minx.min(pen + m.xmin);
            maxx = maxx.max(pen + advance.max(glyph_maxx));
            placed.push(Placed {
                x: pen + m.xmin,
                y: self.ascent - (m.ymin + m.height as i32),
                w: m.width,
                h: m.height,
                cover,
            });
            pen += advance;
            prev = Some(ch);
        }
        let width = maxx - minx;
        if width <= 0 {
            return None;
        }
        let rgb = (color.0 as u32) << 16 | (color.1 as u32) << 8 | color.2 as u32;
        let mut out = Surface::new(width, self.height, true);
        for g in &placed {
            for row in 0..g.h {
                let y = g.y + row as i32;
                if y < 0 || y >= out.h {
                    continue;
                }
                for col in 0..g.w {
                    let x = g.x - minx.min(0) + col as i32;
                    if x < 0 || x >= out.w {
                        continue;
                    }
                    let a = g.cover[row * g.w + col] as u32;
                    out.px[(y * out.w + x) as usize] |= rgb | a << 24;
                }
            }
        }
        Some(out)
    }
}
