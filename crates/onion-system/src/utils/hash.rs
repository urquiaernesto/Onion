//! Replaces `src/common/utils/hash.h`: the hash the Game Switcher names a
//! game's files with, and `pippi` prints.

/// The C's `FNV1A_Pippip_Yurii(str, wrdlen)`, with the text and its length
/// as one slice.
///
/// The results are the ones the C gives on the device, a 32-bit ARM. Two
/// things there are the machine's and not the C language's. Words are read
/// little-endian. And the empty text hashes as a word of zeros: the C shifts
/// its word by 64 bits, which C leaves undefined and that machine answers
/// with zero.
pub fn fnv1a_pippip_yurii(str: &[u8]) -> u32 {
    const PRIME: u64 = 591798841;
    let mut hash64: u64 = 14695981039346656037;
    let wrdlen = str.len();
    if wrdlen > 8 {
        let cycles = ((wrdlen - 1) >> 4) + 1;
        let ndhead = wrdlen - (cycles << 3);
        for head in (0..cycles).map(|cycle| cycle << 3) {
            hash64 = (hash64 ^ word(str, head)).wrapping_mul(PRIME);
            hash64 = (hash64 ^ word(str, head + ndhead)).wrapping_mul(PRIME);
        }
    } else {
        // The C reads a whole word and shifts out the bytes past the text:
        // the same word as the text followed by zeros.
        let mut padded = [0; 8];
        padded[..wrdlen].copy_from_slice(str);
        hash64 = (hash64 ^ u64::from_le_bytes(padded)).wrapping_mul(PRIME);
    }
    let hash32 = (hash64 ^ (hash64 >> 32)) as u32;
    hash32 ^ (hash32 >> 16)
}

/// The C's `*(uint64_t *)(str + offset)`. Past eight bytes of text, every
/// word the hash reads lies inside it.
fn word(str: &[u8], offset: usize) -> u64 {
    let mut bytes = [0; 8];
    bytes.copy_from_slice(&str[offset..offset + 8]);
    u64::from_le_bytes(bytes)
}

#[cfg(test)]
mod tests {
    use super::*;

    // Every expected value is what the C `pippi` of the Base printed for that
    // text, under qemu or on the device.

    #[test]
    fn a_text_of_up_to_eight_bytes_is_hashed_as_one_word() {
        assert_eq!(fnv1a_pippip_yurii(b"a"), 579392569);
        assert_eq!(fnv1a_pippip_yurii(b"abc"), 2275822004);
        assert_eq!(fnv1a_pippip_yurii(b"abcdefg"), 1025304911);
        assert_eq!(fnv1a_pippip_yurii(b"abcdefgh"), 622653775);
    }

    #[test]
    fn the_empty_text_is_hashed_as_a_word_of_zeros() {
        assert_eq!(fnv1a_pippip_yurii(b""), 1493889190);
    }

    #[test]
    fn a_longer_text_is_hashed_in_pairs_of_words_one_from_each_end() {
        let text = b"The quick brown fox jumps over the lazy dog. The quick brown fox jumps over the lazy dog. The quick brown";
        assert_eq!(fnv1a_pippip_yurii(&text[..12]), 3023739582);
        assert_eq!(fnv1a_pippip_yurii(&text[..16]), 3993320917);
        assert_eq!(fnv1a_pippip_yurii(&text[..20]), 221968789);
        assert_eq!(fnv1a_pippip_yurii(&text[..32]), 3593579011);
        assert_eq!(fnv1a_pippip_yurii(&text[..36]), 77354496);
        assert_eq!(fnv1a_pippip_yurii(&text[..100]), 2739509806);
    }

    #[test]
    fn a_length_that_is_not_a_multiple_of_four_is_hashed_like_any_other() {
        // On the device these make the C read words that are not aligned.
        let text = b"The quick brown fox jumps over the lazy dog. The quick brown fox jumps";
        assert_eq!(fnv1a_pippip_yurii(&text[..9]), 2536232229);
        assert_eq!(fnv1a_pippip_yurii(&text[..10]), 4162977905);
        assert_eq!(fnv1a_pippip_yurii(&text[..17]), 322629668);
        assert_eq!(fnv1a_pippip_yurii(&text[..33]), 1713388527);
        assert_eq!(fnv1a_pippip_yurii(&text[..65]), 4255917101);
        assert_eq!(fnv1a_pippip_yurii(b"from stdin"), 1225175639);
    }

    #[test]
    fn bytes_are_hashed_as_they_come() {
        assert_eq!(fnv1a_pippip_yurii(b"\xff\xfe\x80\x81"), 4004294980);
        assert_eq!(
            fnv1a_pippip_yurii(b"Roms/\xe9t\xe9 \xff\xff\xff\xff\xff\xff\xff.zip"),
            2161357235
        );
    }

    #[test]
    fn the_path_of_a_rom_hashes_to_the_name_of_its_files() {
        assert_eq!(
            fnv1a_pippip_yurii(
                b"/mnt/SDCARD/Roms/GBA/Legend of Zelda, The - The Minish Cap (USA).gba"
            ),
            3125401633
        );
        assert_eq!(
            fnv1a_pippip_yurii(b"/mnt/SDCARD/Roms/PS/Crash Bandicoot (USA).chd"),
            1558902532
        );
    }
}
