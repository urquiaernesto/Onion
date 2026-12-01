//! What the C gets from `<sys/mman.h>`: a file mapped into memory, read and
//! written as a C program does through a `volatile` pointer. On the device
//! the file is `/dev/mem` and the memory is the hardware's registers.

use std::fs::OpenOptions;
use std::io;
use std::path::Path;

use memmap2::{MmapOptions, MmapRaw};

/// The C's `mmap(0, len, PROT_READ | PROT_WRITE, MAP_SHARED, fd, offset)`
/// of a file opened with `O_RDWR`. It is unmapped when dropped, as
/// `munmap` does.
pub struct Mapping {
    map: MmapRaw,
}

impl Mapping {
    /// Maps `len` bytes of the file from `offset`, which is a multiple of
    /// the page size.
    pub fn map(path: impl AsRef<Path>, offset: u64, len: usize) -> io::Result<Self> {
        let file = OpenOptions::new().read(true).write(true).open(path)?;
        let map = MmapOptions::new().offset(offset).len(len).map_raw(&file)?;
        // The mapping stays when the file is closed.
        Ok(Mapping { map })
    }

    /// The address of the `T` at `index`, which lies inside the mapping.
    fn address<T>(&self, index: usize) -> *mut T {
        let size = size_of::<T>();
        assert!(
            index < self.map.len() / size,
            "index {index} past a mapping of {} bytes",
            self.map.len()
        );
        // SAFETY: the assertion above keeps the offset inside the mapping,
        // which is one allocation of `self.map.len()` bytes.
        unsafe { self.map.as_mut_ptr().add(index * size).cast::<T>() }
    }

    /// The C's `((volatile uint8_t *)map)[index]`.
    pub fn read_u8(&self, index: usize) -> u8 {
        // SAFETY: the address lies inside the mapping, which lives as long
        // as `self`, and a byte is always aligned. The read is volatile
        // because the hardware changes this memory on its own.
        unsafe { self.address::<u8>(index).read_volatile() }
    }

    /// The C's `((volatile uint16_t *)map)[index]`.
    pub fn read_u16(&self, index: usize) -> u16 {
        // SAFETY: the address lies inside the mapping, which lives as long
        // as `self`. The mapping starts on a page, so an even offset is
        // aligned for a `u16`.
        unsafe { self.address::<u16>(index).read_volatile() }
    }

    /// The C's `((volatile uint16_t *)map)[index] = value`.
    pub fn write_u16(&mut self, index: usize, value: u16) {
        // SAFETY: as for `read_u16`. Nothing in Rust holds a reference to
        // this memory: it is only reached through these volatile accesses.
        unsafe { self.address::<u16>(index).write_volatile(value) }
    }
}

/// What a C program gets for reading or writing through a mapping that
/// failed, the `MAP_FAILED` that `mmap` returns: it is killed by `SIGSEGV`.
/// A program that goes on without its mapping calls this where the C would
/// touch it.
pub fn fault() -> ! {
    let _ = signal_hook::low_level::emulate_default_handler(signal_hook::consts::SIGSEGV);
    // The signal is blocked or caught by someone: the process ends anyway.
    std::process::abort()
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use std::path::PathBuf;

    /// A file of its own for each test, removed when the test ends.
    struct TestFile(PathBuf);

    impl TestFile {
        fn new(test: &str, contents: &[u8]) -> Self {
            let path = std::env::temp_dir().join(format!("onion-{}-{test}", std::process::id()));
            fs::write(&path, contents).unwrap();
            TestFile(path)
        }
    }

    impl Drop for TestFile {
        fn drop(&mut self) {
            let _ = fs::remove_file(&self.0);
        }
    }

    const PAGE: usize = 4096;

    /// Two pages: the second starts with 0x11 0x22 0x33 0x44.
    fn two_pages(test: &str) -> TestFile {
        let mut contents = vec![0; 2 * PAGE];
        contents[PAGE..PAGE + 4].copy_from_slice(&[0x11, 0x22, 0x33, 0x44]);
        TestFile::new(test, &contents)
    }

    #[test]
    fn reads_the_file_from_the_offset() {
        let file = two_pages("mman-read");
        let map = Mapping::map(&file.0, PAGE as u64, PAGE).unwrap();

        assert_eq!(map.read_u8(0), 0x11);
        assert_eq!(map.read_u8(3), 0x44);
        // Little-endian, as on the device.
        assert_eq!(map.read_u16(0), 0x2211);
        assert_eq!(map.read_u16(1), 0x4433);
    }

    #[test]
    fn writes_reach_the_file() {
        let file = two_pages("mman-write");
        let mut map = Mapping::map(&file.0, PAGE as u64, PAGE).unwrap();

        map.write_u16(1, 0xBEEF);
        assert_eq!(map.read_u16(1), 0xBEEF);
        drop(map);

        let contents = fs::read(&file.0).unwrap();
        assert_eq!(&contents[PAGE..PAGE + 4], &[0x11, 0x22, 0xEF, 0xBE]);
        assert!(contents[..PAGE].iter().all(|&byte| byte == 0));
    }

    #[test]
    fn a_file_that_cannot_be_opened_is_an_error() {
        let file = two_pages("mman-missing");
        let missing = file.0.with_extension("missing");

        assert!(Mapping::map(&missing, 0, PAGE).is_err());
    }

    /// Runs this test binary again for the test `fault_child` alone, which
    /// faults when it is the child.
    #[test]
    #[cfg_attr(
        target_arch = "arm",
        ignore = "qemu under an emulated image hangs on a SIGSEGV of its guest"
    )]
    fn fault_kills_the_process_with_sigsegv() {
        use std::os::unix::process::ExitStatusExt;

        let status = std::process::Command::new(std::env::current_exe().unwrap())
            .args(["--exact", "mman::tests::fault_child", "--nocapture"])
            .env("ONION_MMAN_FAULT_CHILD", "1")
            .stdout(std::process::Stdio::null())
            .stderr(std::process::Stdio::null())
            .status()
            .unwrap();

        assert_eq!(status.signal(), Some(signal_hook::consts::SIGSEGV));
    }

    #[test]
    fn fault_child() {
        if std::env::var_os("ONION_MMAN_FAULT_CHILD").is_some() {
            fault();
        }
    }

    #[test]
    #[should_panic]
    fn an_index_past_the_mapping_panics() {
        let file = two_pages("mman-past");
        let map = Mapping::map(&file.0, PAGE as u64, PAGE).unwrap();

        map.read_u16(PAGE / 2);
    }
}
