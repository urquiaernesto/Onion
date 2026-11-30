//! Port of `src/pippi/pippi.c`.

use std::ffi::OsString;
use std::io::Read;

use onion_platform::stdio::{eprint, print};
use onion_system::utils::hash::fnv1a_pippip_yurii;

/// The C's `fread(buffer, 1, buffer.len(), stdin)`: fills the buffer until
/// it is full or the input ends, and says how much it read. A read that
/// fails ends the input like its end does, and the input stays ended: the C
/// library does not ask a stream for more once it has seen its end.
fn fread(buffer: &mut [u8], stdin: &mut impl Read, ended: &mut bool) -> usize {
    let mut bytes_read = 0;
    while !*ended && bytes_read < buffer.len() {
        match stdin.read(&mut buffer[bytes_read..]) {
            Ok(count) if count > 0 => bytes_read += count,
            _ => *ended = true,
        }
    }
    bytes_read
}

/// Makes the buffer `buffer_size` bytes long, as `malloc` and `realloc` do,
/// or says that there is no memory for it.
fn realloc(input_buffer: &mut Vec<u8>, buffer_size: usize) -> bool {
    let more = buffer_size.saturating_sub(input_buffer.len());
    if input_buffer.try_reserve_exact(more).is_err() {
        return false;
    }
    input_buffer.resize(buffer_size, 0);
    true
}

//
//  Takes data from stdin and hashes it using the FNV1A_Pippip_Yurii algorithm
//
pub fn main(_argv: &[OsString]) -> i32 {
    let mut buffer_size: usize = 1024;
    let mut input_buffer: Vec<u8> = Vec::new();

    if !realloc(&mut input_buffer, buffer_size) {
        eprint(b"Memory allocation error\n");
        return 1;
    }

    let mut stdin = std::io::stdin().lock();
    let mut ended = false;
    let mut total_size = 0;

    // Read input from stdin until EOF
    loop {
        let bytes_read = fread(&mut input_buffer[total_size..], &mut stdin, &mut ended);
        if bytes_read == 0 {
            break;
        }
        total_size += bytes_read;

        // Check if the buffer is full, resize it if needed
        if total_size == buffer_size {
            buffer_size = buffer_size.saturating_mul(2);

            if !realloc(&mut input_buffer, buffer_size) {
                eprint(b"Memory reallocation error\n");
                return 1;
            }
        }
    }

    // The C ends the text with a NUL and measures it with `strlen`: the
    // text stops at the first NUL byte of the input, when it has one.
    let input = &input_buffer[..total_size];
    let strlen = input
        .iter()
        .position(|&byte| byte == b'\0')
        .unwrap_or(total_size);

    let hash = fnv1a_pippip_yurii(&input[..strlen]);
    print(format!("{hash}\n").as_bytes());

    0
}
