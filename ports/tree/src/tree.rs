// The MIT License (MIT)
//
// Copyright (c) 2016-present Kevin Newton
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.

//! Port of `src/tree/tree.c`, which Upstream took from
//! <https://github.com/kddnewton/tree/blob/main/tree.c> and changed to fit
//! its needs. The notice at the top of this file is the one that file carries,
//! kept as its licence asks.
//!
//! Names are bytes here as they are in the C: a file name need not be UTF-8
//! and is printed and compared as it comes.

use std::ffi::OsString;
use std::os::unix::ffi::OsStrExt;

use onion_platform::stdio::{eprint, print};
use rustix::fs::{Dir, FileType, Mode, OFlags};

#[derive(Default)]
struct Counter {
    dirs: usize,
    files: usize,
}

struct Entry {
    name: Vec<u8>,
    is_dir: bool,
}

fn is_extension_included(filename: &[u8], included_extensions: Option<&[&[u8]]>) -> bool {
    let Some(included_extensions) = included_extensions else {
        return true; // No included extensions specified
    };

    let Some(dot) = filename.iter().rposition(|&byte| byte == b'.') else {
        return false; // File without extension, exclude
    };

    included_extensions.contains(&&filename[dot + 1..])
}

fn is_directory_excluded(directory_name: &[u8], excluded_directories: Option<&[&[u8]]>) -> bool {
    excluded_directories.is_some_and(|excluded| excluded.contains(&directory_name))
}

fn tree(
    directory: &[u8],
    prefix: &[u8],
    counter: &mut Counter,
    included_extensions: Option<&[&[u8]]>,
    excluded_directories: Option<&[&[u8]]>,
) -> i32 {
    // The flags `opendir` opens with. The path is the whole one, as in the
    // C, so a path too long to open fails here as it does there.
    let flags = OFlags::RDONLY | OFlags::NONBLOCK | OFlags::DIRECTORY | OFlags::CLOEXEC;
    let Ok(dir_handle) = rustix::fs::open(directory, flags, Mode::empty()).and_then(Dir::new)
    else {
        eprint(&[b"Cannot open directory \"", directory, b"\"\n"].concat());
        return -1;
    };

    counter.dirs += 1;

    // The C stops at the first entry it cannot read, and so does this.
    let mut entries: Vec<Entry> = Vec::new();
    for file_dirent in dir_handle.map_while(Result::ok) {
        let name = file_dirent.file_name().to_bytes();
        if name == b"." || name == b".." {
            continue;
        }

        // The kind of entry is the one the directory itself reports, with
        // no look at the file: a link to a directory is not a directory.
        let file_type = file_dirent.file_type();

        if file_type == FileType::Directory && is_directory_excluded(name, excluded_directories) {
            continue;
        }

        if file_type == FileType::RegularFile && !is_extension_included(name, included_extensions) {
            continue;
        }

        entries.push(Entry {
            name: name.to_vec(),
            is_dir: file_type == FileType::Directory,
        });
    }

    // In the order of `strcmp`.
    entries.sort_by(|a, b| a.name.cmp(&b.name));

    // print list
    let last = entries.len().saturating_sub(1);
    for (index, entry) in entries.iter().enumerate() {
        let (pointer, segment) = if index == last {
            ("└── ", "    ")
        } else {
            ("├── ", "│   ")
        };

        print(&[prefix, pointer.as_bytes(), &entry.name, b"\n"].concat());

        if entry.is_dir {
            let full_path = [directory, b"/", &entry.name].concat();
            let next_prefix = [prefix, segment.as_bytes()].concat();

            tree(
                &full_path,
                &next_prefix,
                counter,
                included_extensions,
                excluded_directories,
            );
        } else {
            counter.files += 1;
        }
    }

    0
}

pub fn main(argv: &[OsString]) -> i32 {
    /// The tokens of a list given to `-e` or `-i`, directory names or
    /// extensions: what `strtok` finds between spaces. `None` when there are
    /// none, which leaves the list as it was.
    fn tokens(list: &OsString) -> Option<Vec<&[u8]>> {
        let tokens: Vec<&[u8]> = list
            .as_bytes()
            .split(|&byte| byte == b' ')
            .filter(|token| !token.is_empty())
            .collect();
        (!tokens.is_empty()).then_some(tokens)
    }

    if argv.len() < 2 {
        let program = argv.first().map_or(&b"tree"[..], |name| name.as_bytes());
        eprint(
            &[
                b"Usage: ",
                program,
                b" <directory> [-e \"directory_name1 directory_name2 ...\"] ",
                b"[-i \"ext1 ext2 ...\"]\n",
            ]
            .concat(),
        );
        return 1;
    }

    let directory = argv[1].as_bytes();
    print(&[directory, b"\n"].concat());

    let mut counter = Counter::default();
    let mut excluded_directories: Option<Vec<&[u8]>> = None;
    let mut included_extensions: Option<Vec<&[u8]>> = None;

    let mut arguments = argv[2..].iter();
    while let Some(argument) = arguments.next() {
        if argument == "-e" {
            let Some(directories) = arguments.next() else {
                eprint(b"Error: Missing argument for -e\n");
                return 1;
            };
            excluded_directories = tokens(directories).or(excluded_directories);
        } else if argument == "-i" {
            let Some(extensions) = arguments.next() else {
                eprint(b"Error: Missing argument for -i\n");
                return 1;
            };
            included_extensions = tokens(extensions).or(included_extensions);
        }
    }

    tree(
        directory,
        b"",
        &mut counter,
        included_extensions.as_deref(),
        excluded_directories.as_deref(),
    );

    print(
        format!(
            "\n{} directories, {} files\n",
            counter.dirs.saturating_sub(1),
            counter.files
        )
        .as_bytes(),
    );

    0
}
