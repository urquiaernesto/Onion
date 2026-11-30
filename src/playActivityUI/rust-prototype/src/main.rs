//! PROTOTYPE, throwaway: a rough Port of `src/playActivityUI/playActivityUI.c`
//! for wayfinder ticket #13. It reads top to bottom like the C it replaces.
//!
//! Prototype-only extras, none of which a real Port would have:
//!   --dump <file.png> [page]   render one frame to a PNG and exit (no device needed)
//!   --sound-probe <file.wav>   play a WAV through libmi_ao.so and exit
//!   --dsp-probe <file.wav>     play a WAV through /dev/dsp (needs libpadsp.so preloaded) and exit
//!   PROTO_ROOT=<dir>           prefix for every absolute path, to run on a desk
//!   `[proto]` lines on stderr  timings, memory and state after every action

mod ao_probe;
mod canvas;
mod db;
mod fb;
mod input;
mod names;
mod text;

use std::sync::atomic::{AtomicBool, Ordering};
use std::time::Instant;

use canvas::Surface;
use input::KeyState;
use text::{Color, Face};

const WHITE: Color = (255, 255, 255);
const PURPLE: Color = (136, 97, 252);
const GREY: Color = (117, 123, 156);
const LIGHTGREY: Color = (214, 223, 246);

const IMG_MAX: f64 = 80.0;

static QUIT: AtomicBool = AtomicBool::new(false);

extern "C" fn on_signal(_sig: libc::c_int) {
    QUIT.store(true, Ordering::SeqCst);
}

struct App {
    root: String,
    screen: Surface,
    background: Option<Surface>,
    font40: Option<Face>,
    font30: Option<Face>,
    font_cjk25: Option<Face>,
    font18: Option<Face>,
    entries: Vec<db::Entry>,
    play_time_total: i32,
    show_raw_names: bool,
}

/// _renderText: draws at (x, y), or ending at x when right-aligned. Returns the text width.
fn render_text(screen: &mut Surface, face: &Option<Face>, text: &str, color: Color, x: i32, y: i32, right: bool) -> i32 {
    match face.as_ref().and_then(|f| f.render(text, color)) {
        Some(s) => {
            screen.blit(&s, if right { x - s.w } else { x }, y);
            s.w
        }
        None => 0,
    }
}

impl App {
    fn load_rom_image(&self, entry: &db::Entry) -> Option<Surface> {
        let wanted = entry.file_path.as_deref().map(|p| names::rom_image_path(&self.root, p));
        let img = wanted
            .filter(|p| std::path::Path::new(p).is_file())
            .and_then(|p| Surface::load_png(&p))
            .or_else(|| Surface::load_png(&format!("{}/mnt/SDCARD/miyoo/app/skin/thumb-default.png", self.root)))?;
        let s = (IMG_MAX / img.w as f64).min(IMG_MAX / img.h as f64);
        Some(img.soft_stretch((s * img.w as f64) as i32, (s * img.h as f64) as i32))
    }

    fn render_page(&mut self, page: usize) {
        let mut num_width = 50;
        if page >= 2 {
            num_width += 20;
        }
        if page >= 24 {
            num_width += 20;
        }

        for row in 0..4 {
            let index = page * 4 + row;
            let Some(entry) = self.entries.get(index) else { break };
            let y = 90 * row as i32;

            render_text(&mut self.screen, &self.font40, &(index + 1).to_string(), PURPLE, num_width, 80 + y, true);

            if let Some(img) = self.load_rom_image(entry) {
                self.screen.blit(&img, num_width + 10 + (80 - img.w) / 2, 70 + y);
            }

            let rom_name = if self.show_raw_names { entry.name.clone() } else { names::clean_name(&entry.name) };
            let face = if names::include_cjk(&rom_name) { &self.font_cjk25 } else { &self.font30 };
            render_text(&mut self.screen, face, &rom_name, WHITE, num_width + 100, 75 + y, false);

            let total = names::serialize_time(entry.play_time_total);
            let average = names::serialize_time(entry.play_time_average);
            let plays = entry.play_count.to_string();
            let details = ["TOTAL ", &total, "  AVG ", &average, "  PLAYS ", &plays];
            let mut x = num_width + 100;
            for (i, text) in details.iter().enumerate() {
                let color = if i % 2 == 0 { GREY } else { LIGHTGREY };
                x += render_text(&mut self.screen, &self.font18, text, color, x, 115 + y, false);
            }
        }
    }

    fn render(&mut self, page: usize, num_pages: usize) {
        match &self.background {
            Some(bg) => self.screen.blit(bg, 0, 0),
            None => self.screen.px.fill(0),
        }
        render_text(&mut self.screen, &self.font30, &format!("{}/{}", page + 1, num_pages), WHITE, 620, 430, true);
        let mileage = names::serialize_time(self.play_time_total);
        render_text(&mut self.screen, &self.font30, &mileage, WHITE, 484, 8, false);
        self.render_page(page);
    }
}

fn memory() -> String {
    let status = std::fs::read_to_string("/proc/self/status").unwrap_or_default();
    status
        .lines()
        .filter(|l| l.starts_with("VmRSS") || l.starts_with("VmHWM"))
        .map(|l| l.split_whitespace().collect::<Vec<_>>().join(" "))
        .collect::<Vec<_>>()
        .join(", ")
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let root = std::env::var("PROTO_ROOT").unwrap_or_default();

    if args.get(1).map(String::as_str) == Some("--sound-probe") {
        let wav = args.get(2).expect("--sound-probe <file.wav>");
        if let Err(e) = ao_probe::run(wav) {
            eprintln!("[proto] sound probe failed: {e}");
            std::process::exit(1);
        }
        return;
    }
    if args.get(1).map(String::as_str) == Some("--dsp-probe") {
        let wav = args.get(2).expect("--dsp-probe <file.wav>");
        if let Err(e) = ao_probe::run_dsp(wav) {
            eprintln!("[proto] dsp probe failed: {e}");
            std::process::exit(1);
        }
        return;
    }
    let dump = (args.get(1).map(String::as_str) == Some("--dump")).then(|| args[2].clone());
    let dump_page: usize = args.get(3).and_then(|p| p.parse().ok()).unwrap_or(0);

    unsafe {
        libc::signal(libc::SIGINT, on_signal as *const () as libc::sighandler_t);
        libc::signal(libc::SIGTERM, on_signal as *const () as libc::sighandler_t);
    }

    // init()
    let t = Instant::now();
    let exo = text::load_font(&format!("{root}/customer/app/Exo-2-Bold-Italic.ttf"));
    let t_exo = t.elapsed();
    let wqy = text::load_font(&format!("{root}/customer/app/wqy-microhei.ttc"));
    eprintln!(
        "[proto] fonts: Exo {} in {:?}, wqy-microhei {} in {:?}; {}",
        if exo.is_some() { "ok" } else { "MISSING" },
        t_exo,
        if wqy.is_some() { "ok" } else { "MISSING" },
        t.elapsed() - t_exo,
        memory()
    );

    let t = Instant::now();
    let entries = match db::find_all(&root) {
        Ok(e) => e,
        Err(e) => {
            eprintln!("[proto] database: {e}");
            Vec::new()
        }
    };
    eprintln!("[proto] found {} roms in {:?}", entries.len(), t.elapsed());

    let mut app = App {
        screen: Surface::new(640, 480, false),
        background: Surface::load_png("./res/background.png"),
        font40: exo.as_ref().map(|f| Face::new(f, 40)),
        font30: exo.as_ref().map(|f| Face::new(f, 30)),
        font_cjk25: wqy.as_ref().map(|f| Face::new(f, 25)),
        font18: wqy.as_ref().map(|f| Face::new(f, 18)),
        play_time_total: entries.iter().map(|e| e.play_time_total).sum(),
        entries,
        show_raw_names: false,
        root,
    };

    let num_pages = app.entries.len().div_ceil(4);
    let mut page = 0;

    if let Some(path) = dump {
        app.render(dump_page, num_pages);
        app.screen.save_png(&path).expect("write dump");
        eprintln!("[proto] page {} dumped to {path}; {}", dump_page + 1, memory());
        return;
    }

    let mut fb = fb::Framebuffer::open().expect("open /dev/fb0");
    let mut input = input::Input::open().expect("open /dev/input/event0");
    eprintln!("[proto] fb0 {}x{}", fb.xres, fb.yres);

    let t = Instant::now();
    app.render(page, num_pages);
    let t_render = t.elapsed();
    fb.present(&app.screen);
    eprintln!("[proto] first frame: render {:?}, present {:?}; {}", t_render, t.elapsed() - t_render, memory());

    while !QUIT.load(Ordering::SeqCst) {
        let mut changed = false;

        if input.update() {
            if input.get(input::BTN_B) == KeyState::Pressed {
                QUIT.store(true, Ordering::SeqCst);
            }
            if input.get(input::BTN_RIGHT) >= KeyState::Pressed && page + 1 < num_pages {
                page += 1;
                changed = true;
            }
            if input.get(input::BTN_LEFT) >= KeyState::Pressed && page > 0 {
                page -= 1;
                changed = true;
            }
            if input.get(input::BTN_Y) == KeyState::Pressed {
                app.show_raw_names = !app.show_raw_names;
                changed = true;
            }
        }

        if !changed {
            continue;
        }

        let t = Instant::now();
        app.render(page, num_pages);
        fb.present(&app.screen);
        eprintln!(
            "[proto] page {}/{} raw_names {} frame {:?}; {}",
            page + 1, num_pages, app.show_raw_names, t.elapsed(), memory()
        );
    }
    eprintln!("[proto] quit; {}", memory());
}
