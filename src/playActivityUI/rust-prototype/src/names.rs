//! PROTOTYPE. The string helpers playActivityUI takes from `src/common/utils`,
//! ported with their quirks: Parity is against what the C does, not what it meant.

/// str_serializeTime
pub fn serialize_time(t: i32) -> String {
    if t >= 60 {
        let h = t / 3600;
        let m = (t - 3600 * h) / 60;
        if h > 0 {
            format!("{h}h {m}m")
        } else {
            format!("{m}m {}s", t - 60 * m)
        }
    } else {
        format!("{t}s")
    }
}

/// includeCJK. The C tests bytes, so any non-ASCII text (an accent too) counts as CJK.
pub fn include_cjk(s: &str) -> bool {
    s.bytes().any(|b| b >= 0x80)
}

/// file_removeExtension: drops the last ".ext" unless it starts with a space
/// or is shorter than two characters ("Bros. 3" and "Vol.2" keep their dot).
pub fn remove_extension(s: &str) -> &str {
    match s.rfind('.') {
        Some(dot) => {
            let ext = &s.as_bytes()[dot + 1..];
            if ext.len() >= 2 && ext[0] != b' ' {
                &s[..dot]
            } else {
                s
            }
        }
        None => s,
    }
}

/// file_cleanName: no extension, underscores to spaces, a leading "12. " index
/// dropped, anything in () or [] dropped, then trimmed.
pub fn clean_name(file_name: &str) -> String {
    let s = remove_extension(file_name).replace('_', " ");
    let start = match s.find('.') {
        Some(dot) if s[..dot].bytes().all(|b| b.is_ascii_digit()) => {
            if s.as_bytes().get(dot + 1) == Some(&b' ') {
                dot + 2
            } else {
                dot + 1
            }
        }
        _ => 0,
    };
    remove_parentheses(&s[start..])
}

/// str_removeParentheses followed by str_trim(.., first = false)
fn remove_parentheses(s: &str) -> String {
    let mut out = String::new();
    let mut closing: Option<char> = None;
    for c in s.chars() {
        match closing {
            None if c == '(' => closing = Some(')'),
            None if c == '[' => closing = Some(']'),
            None => out.push(c),
            Some(end) if c == end => closing = None,
            Some(_) => {}
        }
    }
    const SPACE: &[char] = &['\r', '\n', '\t', ' ', '{', '}', ','];
    let mut t = out.trim_start_matches(SPACE);
    let quoted = t.starts_with('"');
    if quoted {
        t = &t[1..];
    }
    t = t.trim_end_matches(SPACE);
    if quoted && t.ends_with('"') {
        t = &t[..t.len() - 1];
    }
    t.to_string()
}

/// get_rom_image_path. In the C the `.p8`/`.png` branch is overwritten by the
/// line after it, so every ROM resolves to `<system>/Imgs/<name>.png`.
pub fn rom_image_path(root: &str, rom_file: &str) -> String {
    let base = rom_file.trim_end_matches('/').rsplit('/').next().unwrap_or("");
    let folder = rom_file.split('/').find(|p| !p.is_empty()).unwrap_or("");
    format!("{root}/mnt/SDCARD/Roms/{folder}/Imgs/{}.png", remove_extension(base))
}
