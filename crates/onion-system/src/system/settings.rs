//! Replaces `src/common/system/settings.h`, as far as a Port has needed it:
//! the two settings `state.rs` reads, with the values they have in a program
//! that never loads its settings. Loading and saving, and every other
//! setting, arrive with the first Port that calls `settings_init`.

/// The C's `settings_s`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Settings {
    pub show_recents: bool,
    pub show_expert: bool,
}

/// The C's `static settings_s settings` as a program starts with it: all
/// zeroes. It is what a program has until it loads its settings.
pub const SETTINGS: Settings = Settings {
    show_recents: false,
    show_expert: false,
};
