//! Shared code that needs no `unsafe`: settings, config files, flags, the
//! log. Each module replaces the file of `src/common` it is named after;
//! `crates/common-map.md` has the table.

#![forbid(unsafe_code)]

pub mod system;
pub mod utils;

#[cfg(test)]
mod test_dir;
