//! Port of `src/cpuclock/cpuclock.c`.

//
//	miyoomini over/underclocking tool
//
use std::ffi::OsString;
use std::fs::OpenOptions;
use std::io::Write;
use std::os::unix::ffi::OsStrExt;

use onion_platform::mman::{Mapping, fault};
use onion_platform::stdio::print;
use onion_platform::stdlib::atoi;
use onion_system::system::device_model::{MIYOO283, MIYOO354, get_device_model};

const BASE_REG_RIU_PA: u64 = 0x1F000000;
const BASE_REG_MPLL_PA: u64 = BASE_REG_RIU_PA + 0x103000 * 2;
const PLL_SIZE: usize = 0x1000;

/// The C's `pll_map`, read as bytes (`p8`) and as 16-bit registers (`p16`).
/// The Port's tests put a fake in place of the mapping.
pub trait PllMap {
    fn p8(&self, index: usize) -> u8;
    fn p16(&self, index: usize) -> u16;
    fn set_p16(&mut self, index: usize, value: u16);
}

impl PllMap for Mapping {
    fn p8(&self, index: usize) -> u8 {
        self.read_u8(index)
    }

    fn p16(&self, index: usize) -> u16 {
        self.read_u16(index)
    }

    fn set_p16(&mut self, index: usize, value: u16) {
        self.write_u16(index, value);
    }
}

/*
 * Calculate LPF value for DFS
 * LPF_value(5.19) = (432MHz / Ref_clk) * 2^19  =>  it's for post_div=2
 * Ref_clk = CPU_CLK * 2 / 32
 */
const DIVSRC: u64 = 432000000 * 524288;

/// The clock in MHz that `print_clock` prints, or `None` where the C
/// divides by zero.
fn clock_mhz(pll_map: &impl PllMap) -> Option<u32> {
    //get LPF / post_div
    let mut lpf_value =
        u32::from(pll_map.p16(0x2A4)).wrapping_add(u32::from(pll_map.p16(0x2A6)) << 16);
    let post_div = u32::from(pll_map.p16(0x232)) + 1;
    if lpf_value == 0 {
        lpf_value = (u32::from(pll_map.p8(0x2C2 << 1)) << 16)
            + (u32::from(pll_map.p8(0x2C1 << 1)) << 8)
            + u32::from(pll_map.p8(0x2C0 << 1));
    }

    // The C's arithmetic is on 64 bits and its result kept in 32.
    let rate = DIVSRC.checked_div(u64::from(lpf_value))? * 2 / u64::from(post_div) * 16;
    Some(rate as u32 / 1000000)
}

pub fn print_clock(pll_map: &impl PllMap) {
    // The C divides by zero when no register holds an LPF, and the process
    // dies of it: from `SIGSEGV` under qemu, where its captures come from.
    let Some(mhz) = clock_mhz(pll_map) else {
        fault()
    };
    // print MHz
    print(format!("{}\n", mhz as i32).as_bytes());
}

/// Writes `str` into a file that exists, with one `write`, and says nothing
/// when it cannot.
pub fn writefile(fname: &str, str: &[u8]) {
    if let Ok(mut fd) = OpenOptions::new().write(true).open(fname) {
        // The C looks at the result of neither.
        let _ = fd.write(str);
    }
}

//
//	set cpu clock
//		set governor = userspace, clk = 1200000 before call
//
pub fn set_cpuclock(pll_map: &mut impl PllMap, clock: i32) {
    let post_div: u32 = if clock >= 800000 {
        2
    } else if clock >= 400000 {
        4
    } else if clock >= 200000 {
        8
    } else {
        16
    };

    // The C multiplies in an `int`, which on the device wraps past 2147 MHz,
    // and goes on in `unsigned` from the multiplication by `post_div`.
    let rate = ((clock.wrapping_mul(1000) / 16) as u32).wrapping_mul(post_div) / 2;
    let lpf = (DIVSRC / u64::from(rate)) as u32;

    let cur_post_div = u32::from(pll_map.p16(0x232) & 0x0F) + 1;
    let mut tmp_post_div = cur_post_div;
    if post_div > cur_post_div {
        while tmp_post_div != post_div {
            tmp_post_div <<= 1;
            set_post_div(pll_map, tmp_post_div);
        }
    }

    pll_map.set_p16(0x2A8, 0x0000); //reg_lpf_enable = 0
    pll_map.set_p16(0x2AE, 0x000F); //reg_lpf_update_cnt = 32
    pll_map.set_p16(0x2A4, lpf as u16); //set target freq to LPF high
    pll_map.set_p16(0x2A6, (lpf >> 16) as u16); //set target freq to LPF high
    pll_map.set_p16(0x2B0, 0x0001); //switch to LPF control
    let from_low_to_high = pll_map.p16(0x2B2) | 0x1000;
    pll_map.set_p16(0x2B2, from_low_to_high); //from low to high
    pll_map.set_p16(0x2A8, 0x0001); //reg_lpf_enable = 1
    while pll_map.p16(0x2BA) & 1 == 0 {} //polling done
    pll_map.set_p16(0x2A0, lpf as u16); //store freq to LPF low
    pll_map.set_p16(0x2A2, (lpf >> 16) as u16); //store freq to LPF low

    if post_div < cur_post_div {
        while tmp_post_div != post_div {
            tmp_post_div >>= 1;
            set_post_div(pll_map, tmp_post_div);
        }
    }
}

/// The C's `p16[0x232] = (p16[0x232] & 0xF0) | ((tmp_post_div - 1) & 0x0F)`.
/// A divider shifted to zero is one less than zero, as in the C's
/// `uint32_t`.
fn set_post_div(pll_map: &mut impl PllMap, tmp_post_div: u32) {
    let value = (pll_map.p16(0x232) & 0xF0) | (tmp_post_div.wrapping_sub(1) & 0x0F) as u16;
    pll_map.set_p16(0x232, value);
}

/// The registers, where the C reads them through `pll_map`. When the
/// mapping failed the C reads through `MAP_FAILED`, and dies of it.
fn mapped(pll_map: &Option<Mapping>) -> &Mapping {
    pll_map.as_ref().unwrap_or_else(|| fault())
}

fn mapped_mut(pll_map: &mut Option<Mapping>) -> &mut Mapping {
    pll_map.as_mut().unwrap_or_else(|| fault())
}

pub fn main(argv: &[OsString]) -> i32 {
    let device_id = get_device_model();
    if device_id != MIYOO354 && device_id != MIYOO283 {
        print(b"This tool is only for Miyoo Mini\n");
        return 1;
    }

    // The C maps the registers whatever the arguments, and only finds out
    // that it could not where it reads them.
    let mut pll_map = Mapping::map("/dev/mem", BASE_REG_MPLL_PA, PLL_SIZE).ok();

    let mut clock = 0;
    if argv.len() == 1 {
        print_clock(mapped(&pll_map));
        return 0;
    }
    if argv.len() == 2 {
        clock = atoi(argv[1].as_bytes());
    }

    if !(100..=2400).contains(&clock) {
        print(b"usage: cpuclock freq[MHz, 100 - 2400]\n");
        return 1;
    }

    let fn_governor = "/sys/devices/system/cpu/cpufreq/policy0/scaling_governor";
    let fn_setspeed = "/sys/devices/system/cpu/cpufreq/policy0/scaling_setspeed";
    let clockstr = format!("{}", clock * 1000);
    writefile(fn_governor, b"userspace");
    writefile(fn_setspeed, clockstr.as_bytes());

    let pll_map = mapped_mut(&mut pll_map);
    set_cpuclock(pll_map, clock * 1000);
    print_clock(pll_map);

    0
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::cell::Cell;
    use std::collections::HashMap;

    /// Registers that remember every write, in order, and set the PLL's
    /// done bit once it has been polled `polls_until_done` times.
    #[derive(Default)]
    struct FakePll {
        registers: HashMap<usize, u16>,
        writes: Vec<(usize, u16)>,
        polls_until_done: usize,
        polls: Cell<usize>,
    }

    impl FakePll {
        fn with(registers: &[(usize, u16)]) -> Self {
            FakePll {
                registers: registers.iter().copied().collect(),
                ..Default::default()
            }
        }
    }

    impl PllMap for FakePll {
        fn p8(&self, index: usize) -> u8 {
            self.p16(index / 2).to_le_bytes()[index % 2]
        }

        fn p16(&self, index: usize) -> u16 {
            if index == 0x2BA {
                self.polls.set(self.polls.get() + 1);
                return u16::from(self.polls.get() > self.polls_until_done);
            }
            self.registers.get(&index).copied().unwrap_or(0)
        }

        fn set_p16(&mut self, index: usize, value: u16) {
            self.registers.insert(index, value);
            self.writes.push((index, value));
        }
    }

    fn set(pll: &mut FakePll, clock: i32) {
        set_cpuclock(pll, clock);
    }

    // 1200 MHz from a post divider of 2: LPF 432 MHz * 2^19 / 75 MHz =
    // 3019898 = 0x2E147A, worked out by hand.
    #[test]
    fn a_clock_is_set_through_the_lpf_in_the_order_of_the_c() {
        let mut pll = FakePll::with(&[(0x232, 0x0001), (0x2B2, 0x0040)]);
        set(&mut pll, 1200000);

        assert_eq!(
            pll.writes,
            vec![
                (0x2A8, 0x0000),
                (0x2AE, 0x000F),
                (0x2A4, 0x147A),
                (0x2A6, 0x002E),
                (0x2B0, 0x0001),
                (0x2B2, 0x1040),
                (0x2A8, 0x0001),
                (0x2A0, 0x147A),
                (0x2A2, 0x002E),
            ]
        );
    }

    // 600 MHz needs a post divider of 4: from 2 it doubles before the LPF.
    // LPF 432 MHz * 2^19 / (600 MHz / 16 * 4 / 2) = 3019898 again.
    #[test]
    fn a_larger_post_divider_comes_before_the_lpf() {
        let mut pll = FakePll::with(&[(0x232, 0x00A1)]);
        set(&mut pll, 600000);

        assert_eq!(pll.writes[0], (0x232, 0x00A3));
        assert_eq!(pll.writes[1], (0x2A8, 0x0000));
        assert_eq!(pll.writes.len(), 10);
    }

    // Back to 1200 MHz from a post divider of 4: it halves after the LPF.
    #[test]
    fn a_smaller_post_divider_comes_after_the_lpf() {
        let mut pll = FakePll::with(&[(0x232, 0x0003)]);
        set(&mut pll, 1200000);

        assert_eq!(pll.writes[0], (0x2A8, 0x0000));
        assert_eq!(pll.writes.last(), Some(&(0x232, 0x0001)));
        assert_eq!(pll.writes.len(), 10);
    }

    // 100 MHz from 2: the divider goes 2, 4, 8, 16, one write each.
    #[test]
    fn the_post_divider_moves_one_power_of_two_at_a_time() {
        let mut pll = FakePll::with(&[(0x232, 0x0001)]);
        set(&mut pll, 100000);

        assert_eq!(
            &pll.writes[..3],
            &[(0x232, 0x0003), (0x232, 0x0007), (0x232, 0x000F)]
        );
    }

    #[test]
    fn the_lpf_is_stored_only_once_the_pll_is_done() {
        let mut pll = FakePll::with(&[(0x232, 0x0001)]);
        pll.polls_until_done = 3;
        set(&mut pll, 1200000);

        assert_eq!(pll.polls.get(), 4);
        assert_eq!(pll.writes[7], (0x2A0, 0x147A));
    }

    #[test]
    fn the_clock_is_read_from_the_lpf_and_the_post_divider() {
        let pll = FakePll::with(&[(0x2A4, 0x147A), (0x2A6, 0x002E), (0x232, 0x0001)]);
        // 432 MHz * 2^19 / 0x2E147A = 75000002, * 2 / 2 * 16 Hz.
        assert_eq!(clock_mhz(&pll), Some(1200));
    }

    #[test]
    fn without_an_lpf_the_clock_is_read_from_the_bytes_of_another() {
        // 0x2E147A in the bytes 0x2C0 to 0x2C2 of the 16-bit registers.
        let pll = FakePll::with(&[(0x2C0, 0x007A), (0x2C1, 0x0014), (0x2C2, 0x002E)]);
        assert_eq!(clock_mhz(&pll), Some(1200 * 2));
    }

    #[test]
    fn without_any_lpf_there_is_no_clock() {
        let pll = FakePll::default();
        assert_eq!(clock_mhz(&pll), None);
    }
}
