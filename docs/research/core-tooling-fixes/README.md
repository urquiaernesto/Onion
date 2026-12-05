# Core tooling fixes (#117): what #104's closing audit found

The record of ticket #117. It fixes the findings of #104's closing audit ([the audit comment](https://github.com/urquiaernesto/Onion/issues/104#issuecomment-7338740367)) that #108 left open, in `third-party/cores/` as #108 left it (record in `docs/research/core-bench-kit/README.md`). Done 2026-12-02. Nothing here was run on the device.

## 1. The fixes

| Finding | Before | Now |
|---|---|---|
| VM memory veto | `screen-core.sh` took the peak from GNU `time %M` of the measured run, which counts miniretro's ffmpeg child (`--dump-audio`): every variant read about 52 MiB, so the max(8 MiB, 10 %) margin was really about 38 MiB (a Core that peaks at 21 MiB had to pass 52 + 8) | the measured run dumps frames only, with no ffmpeg child, and its `%M` is qemu-arm's own peak; the instruction-count run records the audio (the plugin changes nothing the guest does). PicoDrive now peaks at about 21 MiB |
| State-load verdict | without `--state`, any non-zero status of the run that loads A's savestate was `state_from_A=fail`, a refusal that passes with a release note | only miniretro's refusal (exit 255 and `Failed to load savestate` in its log) is `fail`. Any other status is recorded as `exit-<status>` and vetoed: `crashed loading A's savestate (exit <n>)`, or `hung loading A's savestate (stopped by SCREEN_TIMEOUT)` for 124. A crash of the measured run is still named first |
| Device watchdog | `device-bench.sh` sent SIGTERM every second past `RUN_LIMIT`. The shipped SDL turns SIGTERM into an `SDL_QUIT` event, which a Core hung in `retro_run` never reads: the matrix stalled and MainUI stayed stopped | SIGTERM once at `RUN_LIMIT`, then SIGKILL `KILL_AFTER` seconds later (default 5) if RetroArch is still alive; the run is recorded with exit 124. The EXIT trap does the same before it resumes MainUI (*since the retrospective of `cores-1`, `runtime.sh`, which starts MainUI again: see section 2*) |
| Interrupted checks | a `checks.txt` passed unless it had a `FAIL` line or was missing, so an empty or cut-short one passed | `check-core.sh` ends with `end - every check ran`; `screen-core.sh` accepts `checks.txt` only when that is its last line and it has no `FAIL` (`screen-core.sh --checks <file>` prints the reading) |
| Paths with spaces | the matrix was split on whitespace in `bench-kit.sh` and `device-bench.sh` | every field of the matrix, the extras included, is separated by a tab, in the matrix given to `bench-kit.sh`, in the kit's `matrix.txt` and in `device-bench.sh`'s reading of it; both headers say so. A line with fewer than four tab-separated fields is refused. A value of an extra can now hold spaces too |

**A #104 or #108 matrix, space-separated, is refused now:** write its fields with tabs. **A `checks.txt` written before #117 has no last line and vetoes its variant:** build the variant again with `build-core.sh` (or run `check-core.sh` on it) before its pre-screen.

## 2. Tests

Each test failed before its fix and passes after it.

- `.github/scripts/tests/cores.test.sh` (in `run.sh` and `ci`): `check-core.sh` ends with its last line whether a check failed or not; `--checks` accepts only a file that ran to the end without a `FAIL` (empty, cut short, a line after the last, a missing file); the verdict of `exit-139`, `exit-124`, `fail`, and a crash of the measured run named first; `bench-kit.sh` with a content path, a state and an extra's value holding spaces, and a space-separated line refused; the session's plan, options and states read from tab-separated lines (a content path holding the word `smoke` no longer marks its scene as smoke).
- `third-party/cores/tests/screen-faults.sh` (colima, about two and a half minutes): new fakes, a Core 16 MiB over A (vetoed against a margin of 8 MiB; before, every variant read about 52 MiB and it passed), a Core that crashes only after `retro_unserialize` (vetoed as `crashed loading A's savestate (exit 139)` from the start, `crashed (exit 139)` from A's savestate), and an empty and a cut-short `checks.txt` (both vetoed). All 28 checks pass. Peaks read about 17 MiB for a fake, 32 MiB for the +16 MiB one, 97 MiB for the +80 MiB one.
- `third-party/cores/tests/device-session.sh` (colima, about 20 seconds), new: the fake session #108 ran by hand, made repeatable. It lays out a kit with the real `bench-kit.sh` from a tab-separated matrix whose content and state are in `My Games/Race (USA).*`, and runs the real `device-bench.sh` under BusyBox 1.36 `sh` (`busybox:1.36`, pinned by digest) on an SD card of fakes: a `retroarch` that logs its Core, frames, content and options and leaves a screenshot, and a `MainUI` that sleeps. Variant H's RetroArch ignores SIGTERM and hangs. Checked: the session finishes, each of H's runs (long, smoke, control) is recorded with exit 124, A and B run every scene with exit 0, MainUI is running (not stopped) afterwards and no RetroArch is left, the paths with spaces reach RetroArch whole and A's state loads, B's extra reaches B's options; and a session stopped with SIGTERM while H hangs leaves no RetroArch and resumes MainUI. Before the fix the session stalled on H until the test's 90-second timeout. *Since the retrospective of `cores-1` (2026-12-02), `device-bench.sh` no longer stops MainUI beside RetroArch: on the device that launch hangs forever, RetroArch's SDL waiting in `ioctl(VT_WAITACTIVE)` for the VT the stopped MainUI holds. It stops `runtime.sh` (SIGSTOP), ends MainUI (SIGTERM, then SIGKILL after `KILL_AFTER`) and resumes `runtime.sh` at the end, which starts MainUI again, as `docs/research/device-access/savestate-recipe.md` does. Run `third-party/cores/device-smoke.sh` before any device session.* *The session test's fakes now model it: a `runtime.sh` that starts MainUI again, and a RetroArch that hangs while a MainUI is alive, stopped or not.*

Also green: `.github/scripts/tests/run.sh` and `.github/scripts/shellcheck.sh`.

## 3. PicoDrive (#107)

Run before #109 took miniretro's reset after loading out of the pre-screen (`docs/research/fbalpha2012-rebuild/README.md`), so with the reset; again through the tooling, B rebuilt (its checks all `ok`, now ending with `end - every check ran`) and the synthetic 32 KB Mega Drive ROM of #108 (a 68000 `bra.s *` loop at 0x200, no game). The outcome was #108's, except the peak, which no longer counted ffmpeg. Run again for section 11, without the reset, on the ROM written again; the figures below are that screen's, the one of #108's note:

| Screen | Variant | exit | state | peak | guest insns | frames (every 60th) | verdict |
|---|---|---|---|---|---|---|---|
| 300 frames from boot | A | 0 | ok | 21.39 MiB | 334 M | `f95c09b2` | baseline |
| | B | 0 | ok | 21.32 MiB | 260 M | `f95c09b2` | pass |
| 120 frames from A's savestate | A | 0 | ok | 21.50 MiB | 144 M | `6e206477` | baseline |
| | B | 0 | ok | 21.39 MiB | 111 M | `6e206477` | pass |
| the same, B given it as `B:` its own and `B:picodrive_input1=6` | B | 0 | own | 21.52 MiB | 111 M | `6e206477` | pass; from its own savestate |

The peaks in this note are GNU time's `%M`, in KiB, shown in MiB (`build/screen/picodrive/`: `bra.md/screen.csv` A 21 908, B 21 828; `bra.md@bra-A-state.state` A 22 016, B 21 908; B from its own 22 036). #117's own run, with the reset, read 21.2–21.5 MiB and counted 337 M and 263 M from boot, 147 M and 114 M from the savestate.

No verdict changed. `bench-kit.sh picodrive` with a tab-separated matrix lays out `cores-bench/picodrive/` with Onion's `PicoDrive.opt`, byte for byte, as `core.opt`, and a tab-separated `matrix.txt`.

## 4. An optional check for the device session (#115): Restart

#109 took miniretro's reset after loading out of the pre-screen (`docs/research/fbalpha2012-rebuild/README.md`), so `retro_reset` now runs nowhere: not in the pre-screen, and not in `device-bench.sh`'s runs. #115 does not ask for a Restart, so this is **an optional check of the device session, not timed and not a scene**: one Restart (RetroArch's Quick Menu) per Variant, on any scene, to see that the game starts again, with picture and sound. If it is done, a Variant that crashes or hangs on Restart where A does not falls under #115's veto of a game that works on A and breaks on the Variant.

## 5. After the batch's code review: an A that cannot save

`screen-core.sh` marked A's savestate `ok` without looking, so an A that dumped none sent every Variant to load a missing file, and each was vetoed as `crashed loading A's savestate`. Now A without its dump is `baseline failed: dumped no savestate` and every Variant `no verdict: A failed`. miniretro also wrote the dump when `retro_serialize` failed, a file of garbage the Variants would have loaded: a third patch in `third-party/cores/Dockerfile` writes none. The patch changes nothing for a Core that saves, so the figures in the notes stand. Tested by a fake that cannot save (`tests/screen-faults.sh`, now 31 checks, with two more fakes for #109's patches: a Core that crashes on a reset before its first frame and one at 31842.1 Hz both pass).

## 6. Cores screened before #117

The pre-screens recorded in `docs/research/fceumm-rebuild/`, `docs/research/fbalpha2012-rebuild/`, `docs/research/snes9x-rebuild/`, `docs/research/mame2003-plus-rebuild/` (#111) and `docs/research/gpsp-rebuild/` (#113) were run with the old peak (about 52–53 MiB for every Variant, 111–112 MiB for Neo Geo, 62–67 MiB for MAME 2003-Plus) and the old `checks.txt` reading. Their memory veto was in effect about 38 MiB, so their `pass` verdicts are not yet proof against the 8 MiB margin: build each Variant again (for the new `checks.txt`) and run its pre-screen again before the device session (#115).

Done on 2026-12-02, with PicoDrive's Variants too: every Variant built again, its `checks.txt` ends with `end - every check ran`, and its pre-screen ran again. The figures are in each note. No verdict changed: every Variant stays inside the max(8 MiB, 10 %) margin, the closest Snes9x D at 3.27 MiB above A (9.6 %); in the screens of section 11, 3.62 MiB (10.8 %), inside the margin, which is 8 MiB at that size.

## 7. After the batch's closing audits, round 1

The tooling findings of the closing audits of #117 and #104 (A1–A4), of #113 (G3), and the options sweep of every Core. Each test failed before its fix and passes after it.

| Finding | Before | Now |
|---|---|---|
| A1, a rebuild cut short | `build-core.sh` copied the new `.so` before `check-core.sh` rewrote `checks.txt`: a rebuild stopped in between left the old build's complete, passing `checks.txt` beside a Core it never checked | the build first removes the Variant's `checks.txt` and `same-as.txt`, and the Variant from the others' `same-as.txt` (`build-core.sh --forget`); a rebuild cut short leaves no `checks.txt`, which the pre-screen vetoes |
| A2, the recording run | `screen-core.sh` discarded the status of the run that records the audio and counts the instructions: a Variant could pass with those missing | `raw.csv` and `screen.csv` gain `record_exit`; after a measured run that exited 0, any other status is `veto: crashed recording the audio and instructions (exit <n>)`, or `hung …` for 124, and for A a failed baseline |
| A3, scene names | `device-bench.sh` looked for `smoke` in every field, so a timed scene named `smoke` ran once; `bench-report.sh` split scene names on spaces, so `Finish Line` became two missing scenes and nothing was ranked | only an extra (the fifth field on) marks a smoke scene; the report keeps its scenes in a tab-separated list, and joins the scenes to rerun with `; ` |
| A4, the session's fake | `tests/device-session.sh`'s fake RetroArch reported a loaded state on any `-e1` | it loads only a `run/states/<content>.state1` that is there, and logs RetroArch's failure otherwise; with the state copied under another name, the check fails |
| G3, the GBA cartridge's test | `gba-rom.test.sh` found BX lr and BX r6 anywhere in the ROM | it decodes the call (`ADD r6, pc, #<imm>`, `MOV lr, pc`, `BX r6`) and checks that the target has bit 0 set and is the Thumb loop |
| Pins | options a Variant needs to run as A does were in the notes only, typed by hand as `--option` and as extras on every scene line | `third-party/cores/pins.tsv`: one pin per line, `<core> <variant or all> <key>=<value> <why>`. `core-options.sh --pins <core>` reads it (refusing a pin for A alone, for a Variant without a row, or without a value); `screen-core.sh` passes the pins before any `--option`, and `bench-kit.sh` puts them on every scene line of the kit's matrix before the line's own extras: a later value of the same key wins in both |

**The pins**, from the sweep of each Core's options at its Variants' commits: PicoDrive D and F `picodrive_fmchip=ym3438`; FCEUmm D `fceumm_overscan_v_top=0` and `_v_bottom=0`; gpSP D `gpsp_sound_rate=65536` (moved from the note) and `gpsp_rtc_time_source=system`; Beetle PCE Fast D its 20 renamed keys (moved, #114); MAME 2003-Plus every Variant `mame2003-plus_cyclone_mode=default` (moved). Snes9x and FBA 2012 need none. Each Core's note says why. The common cause: RetroArch answers a key missing from the `.opt` with the Core's declared default, miniretro with no value, so a renamed key or a new default made a Variant run otherwise on the device than in the VM.

**Re-screened with the pins** (2026-12-02): PicoDrive (both screens), FCEUmm and gpSP. No verdict changed; FCEUmm D run once at the unpinned crop of 8 draws other frames, the drift the pins close. The figures are in each note.

Tests: `cores.test.sh` (`run.sh`, `ci`) has the units of A1, A2, A3 and the pins; `tests/screen-faults.sh` gains a pin of a test `pins.tsv` that a fake needs to run (two more checks, 33 in all); `tests/device-session.sh` has A4's fake. Also green: `.github/scripts/tests/run.sh`, `.github/scripts/shellcheck.sh`.

## 8. After the batch's closing audits, round 3

The tooling findings of the closing audits of #108 (H2–H6), #109 (B1) and #114 (P2), on `integration/cores-1` at `8dc5407a`. Each test failed before its fix and passes after it; P2 is a test alone, which fails when IRQ1 is pointed at the empty handler.

| Finding | Before | Now |
|---|---|---|
| H2, the rounds of a scene | `bench-report.sh` counted valid rows: rounds 2, 3, 4, 4 with no round 5, or a round 6 in place of round 5, were four valid runs and could qualify | each of rounds 2–5 owes exactly one valid long run per Variant and scene; the flag names the rounds without one (`no valid run of round 5`) and those with more than one, and a long run outside rounds 1–5 is counted nowhere and flagged. The count `<n> valid runs of 4` is gone from the flag; the `valid` column still gives it |
| H3, the matrix's last line | `bench-kit.sh` dropped the last line of a matrix that ended without a newline: the scene was missing from the kit, with no message | the last line is read with or without its newline |
| H4, screenshots of an earlier session | `device-bench.sh` names a run's screenshot by its number, Variant and scene, which repeat from one session to the next: a run that exited 0 and wrote none was recorded with the earlier session's image | once it knows RetroArch is not running, a session removes `finished`, `results.csv`, `shots/`, `logs/` and `run/` of the one before. **Collect a session's results before starting the next in the same kit** |
| H5, a comma in a scene name | the scene's name went into `results.csv` as it was: the kit took `Race, Final` and the report read every column one place off | `bench-kit.sh` refuses a scene name with a comma or a slash (the name is also part of the screenshot's and the log's file names); spaces stay allowed |
| H6, `--state A:<file>` | `screen-core.sh` took it for a savestate of A's own: A's row said `own`, the verdict read a refusal and no Variant was judged | `A:<file>` means what `<file>` alone does, A's savestate that every Variant without its own loads |
| B1, a comparison that cannot be made | `compare-core.sh` exited 0 with `same - names: 0 of 0 as A` for a missing names file, and certified a Core `nm` could not read with zero exports | exit 2, a line that says what could not be read, no line that says `same` and no `compare.txt` for that Variant: a names file missing or with no name, a Core `nm` or `strings` cannot read or that exports nothing, a Core with no built Variant. 0 is still all `same`, 1 a `differs` |
| P2, the PCE card's interrupt | with IRQ1 pointed at the empty handler, the three tests of `pce-rom.sh` stayed green | a fourth test reads the IRQ1 vector: a handler no other interrupt shares, with the code that acknowledges the VDC, counts the frame and writes the scroll and the pitch; the other three vectors point at a lone RTI |

Tests: `cores.test.sh` (`run.sh`, `ci`) has the units of H2, H3, H5 and B1, and `pce-rom.test.sh` P2's; `tests/device-session.sh` (colima) runs its kit a second time with a RetroArch that leaves no screenshot (H4, three more checks); `tests/screen-faults.sh` (colima) names A's savestate `A:<file>` in the screen that gives H its own (H6, one more check). The changed report prints the same under BSD awk and Debian 12's mawk. Also green: `.github/scripts/tests/run.sh`, `.github/scripts/shellcheck.sh`.

The note corrections of the same round (B2 and B3 for FBA 2012, P1 and P3 for Beetle PCE Fast) are in each Core's note: the timed scenes are now #115's exactly, the peaks are in MiB, and A is said to dump the savestate the others load.

## 9. After the re-audits of round 3: what the notes hand to #115

The re-audits of #110 (E1–E3) and #113 (T1–T3), and the two findings they made of the whole batch. E3 is a test alone: `nes-rom.test.sh` now reads the NMI vector (a handler the IRQ does not share, with the code that counts the frame and writes the scroll and the pitch) and finds the write that turns the NMI on. Each of the two failed against a `nes-rom.sh` changed that way: the vector pointed at the IRQ's lone RTI, and `$00` written to PPUCTRL.

The rest is the notes, all nine read again against #115:

| Note | The hand-off now |
|---|---|
| FBA 2012 | as before, Final Fight's stage 1 boss, Alien vs. Predator's stage 1 with four enemies or more, Metal Slug 3's stage 1; and #115's condition that each set match its Core's version |
| FCEUmm | Super Mario Bros. 3 World 1-1 and Zelda no Densetsu on the disk system with `disksys.rom`; the expansion-audio game is gone |
| MAME 2003-Plus | `sf2`, a fight, and `dino`, stage 1; the third scene, a driver without a 68000 or Z80, is gone |
| Snes9x | Star Fox's first stage and Donkey Kong Country 1-1, timed; a Satellaview and a Sufami Turbo game as smoke scenes, with `BS-X.bin` and `STBIOS.bin`; the SA-1 game is gone |
| gpSP | unchanged: Mario Kart: Super Circuit, a race, the one timed scene; its three other scenes were already optional smoke |
| Beetle PCE Fast | unchanged: Air Zonk's stage 1 and Rondo of Blood with its CD music |
| PicoDrive | to #107, not #115, which leaves it out: #107's three scenes, unchanged |
| this note | the Restart of section 4 is an optional check, since #115 does not ask for it |

No matrix is in the repository (the driver writes one per `.so` from the content), nothing in `pins.tsv` or `cores.tsv` names a scene, and `cores.tsv` already keeps MAME 2003-Plus F out of the timing as #115 does, so no tooling changed for the scenes.

Three records were wrong in more than one note and are corrected in all of them:

- **The frames.** `screen-core.sh` keeps one frame in every 60 and hashes those: ten of a 600-frame run. The notes said every Variant drew the same frames; they now say the same ten sampled frames, and the tables' column says `frames (every 60th)`.
- **The peaks.** GNU time's `%M` is in KiB. The notes divided it by 1000 and called it MB; they now give MiB, from the `screen.csv` retained in `third-party/cores/build/screen/` where a run's file was kept, and converted from the note's own figure, and said to be, where it was not. `screen-core.sh` said kB and MB too: its veto now reads `peak memory <n> KiB against <n> KiB for A`, and its header gives the margin as max(8 MiB, 10 %), the 8192 KiB it always compared with.
- **A's savestate.** From boot, A dumps the savestate and the other Variants load it; A's `ok` says only that it dumped one. A loads a savestate only when the screen is given one (`--state`), as PicoDrive's second screen is.

## 10. After the re-audits of round 6

The tooling findings of the re-audits of #109 (V2–V4), #108 (W1–W4) and #117/#104 (X1–X4), on `integration/cores-1` at `fa9a5fd2`. V1, running the retained screens again with the current tooling, was a task of its own (section 11). Each test failed before its fix and passes after it, except the two that are corrections of a test and of a note.

| Finding | Before | Now |
|---|---|---|
| V2, lines before the file | with a folder it could not write in, `compare-core.sh` printed both `same` lines through `tee` and then exited 2 | the lines go to `compare.txt.new`, which is moved into place, and are printed after: a comparison that is not on record is not said |
| V3, a names file of blanks | spaces and tabs alone gave `same - names: 0 of 0 as A`, exit 0 | a blank line is no name; a file that names nothing is exit 2 |
| V4, a stale comparison | a rebuild kept the `compare.txt` of the binary it replaced | `build-core.sh --forget` removes it with `checks.txt` and `same-as.txt` |
| W1 and X2, an early exit | RetroArch exits 0 when it quits before `--max-frames` too: four such rows, with no screenshot, gave B `0.8000 qualifies`, and the smoke launch passed on exit 0 and MainUI's return | `results.csv` gains the column `limit`: `reached` when RetroArch's log has the line it writes at its frame limit (`[Screenshot] Taking a screenshot before exiting...`, `runloop.c:5921-5942` at v1.22.2, logged with `--max-frames-ss` only when `frame_count >= max_frames`), `early` otherwise, `unread` when the log could not be read. `bench-report.sh` takes a long run, a control or a smoke run as valid only with `reached`; the smoke launch passes only with it. **A `results.csv` from before the column has no valid run** |
| W2, two scenes of one name | the kit took a smoke `Boss` and a timed `Boss`; the report kept the first kind it saw, dropped the timed one, and B qualified on the other scene alone | `bench-kit.sh` refuses a scene name used twice; `bench-report.sh` flags a name that smoke and timed runs share as a timed scene to rerun |
| W3, the clock's pipeline | `sed … | tail -1` gave `tail`'s status: a `sed` that printed 1200 and failed left a clock the report ranks | one `awk` reads the last clock set, and its failure leaves the field empty. Each row of `results.csv` is made by one function, `row`, which the tests run as `device-bench.sh --row` |
| W4, a savestate in a folder | a content file's folder is copied whole, so a savestate missing from a folder that was there passed | `bench-kit.sh` asks for the file itself; it also refuses a matrix without a scene |
| W4 and X4, an apostrophe | `device-smoke.sh` put `CONTENT` between single quotes in the remote command: `Bonk's Adventure.pce` broke it | every word that is not a constant of the script is quoted for the device's shell, apostrophes escaped |
| X1, verdicts before success | `awk` printed B's `pass`, failed, and `tee` had already saved it in `screen.csv` | the verdicts are taken whole from `awk`, written to `screen.csv.new`, moved into place and printed after. A failed screen leaves `raw.csv` and no `screen.csv` |
| X3, an unknown savestate | an empty or unknown `state_from_A` gave `pass; release note: refused A's savestate`, and for A a failed baseline | only `fail` is a refusal, and only `ok` or `own` a savestate that loaded: anything else is `no verdict: re-screen needed` |
| X4, `dev.exp` | after ssh was killed by a signal, `dev.exp` exited 0 | it exits 1: `expect`'s `wait` gives 0 as the status of a killed child |
| X4, the options-drift test | the plain passing case used a value its fixture declares under `#ifdef C_MODE` | that case uses an unconditional value; a test of its own, and the script's header, state the limit: every `#if` branch is read |
| X4, PicoDrive's note | section 5 said MainUI is stopped with SIGSTOP | it says what `device-bench.sh` does since `beddbac2`: `runtime.sh` stopped, MainUI ended, `runtime.sh` resumed |

Three classes came back in every round, so each is now a rule of `docs/agents/dev-environment.md` that the fault-injection tests of `cores.test.sh` enforce on every scenario, rather than a fix of the reported case:

- **Output published before success.** A scenario names the signs of a pass, and each is read on its own: the exit status, a line on stdout, a file. Every file the run without a fault creates must be absent after every fault, and every folder the script writes in is made read-only in turn. It found a kit left in part (`bench-kit.sh` now lays it out as `build/bench-kit/<core>.new` and moves it into `cores-bench/` whole), `same-as.txt` of another Variant rewritten before the later comparisons (every Core is compared first; a record that cannot be moved takes the Variant out of all of them), `checks.txt` written by `tee` as the checks ran (**it is now kept only of a Core that passed `check-core.sh`**; a failed or cut-short check prints its lines and leaves no file, which the pre-screen vetoes as before), and a report printed ahead of `awk`'s failure. The fakes of the binutils now fail on a Core they have no permission to read.
- **Missing or unknown evidence.** Every evidence file is removed, emptied and blanked, and every field a verdict rests on is emptied and set to a word no script knows. It found a row of no known `kind` counted as a long run, a control without a round, a smoke run whose screenshot was any word, and a CSV with a header and no row.
- **An early exit.** The line at the frame limit, the line that says the savestate loaded and the clock's line are each taken out of the run's log.

Tests: `cores.test.sh` (`run.sh`, `ci`) has the units of every row above and injects 635 faults, over 19 scenarios and the harness's own tests; the new scenarios are the step that writes `screen.csv`, `build-core.sh --check`, a run's row of `results.csv` and the smoke verdict; `device-access.test.sh` has `dev.exp`'s, skipped where `expect` is not installed; `tests/device-session.sh` (colima) has a Variant E whose RetroArch exits 0 before its first frame: its rows are `early` and its smoke launch fails.

## 11. The screens run again (V1 of round 6)

Several screens kept in `third-party/cores/build/screen/` predated `record_exit`: `screen-core.sh --verdict` on their `raw.csv` said `no verdict: re-screen needed` while the notes reported passes. On 2026-12-02 every screen the Core notes record was run again with the pre-screen at `23a8f94a`, on the Cores already built (the Build IDs of each note; none was built again, so the `checks` column reads the `checks.txt` of the builds after #117):

| Core | Screens under `build/screen/<core>/` | Verdicts |
|---|---|---|
| PicoDrive | `loop.md`, `loop.md@A-state.state`, `…-own`; `bra.md`, `bra.md@bra-A-state.state`, `…-own` | B to F pass; in each `-own`, B passes from its own savestate |
| FCEUmm | `synthetic.nes`, `….unpinned`, `….crop8` | B, C, D pass |
| Snes9x | `240pSuite.sfc` | B, C pass; D passes, release note: refused A's savestate |
| FBA 2012 CPS1, CPS2, Neo Geo | `ffight.zip`, `avsp.zip`, `mslug3.zip` | B, C pass |
| MAME 2003-Plus | `sf2.zip`, `dino.zip` | B, C pass; D, E, F pass, release note: refused A's savestate |
| gpSP | `synthetic.gba`, `….pre-s11`, `….d32768` | B, C, D pass |
| Beetle PCE Fast | `synthetic.pce`, `….unpinned` | B, C, D pass |

`--verdict` on each of the 20 `raw.csv` gives the verdicts of its `screen.csv`, every `record_exit` is 0, and no verdict differs from what the notes recorded. The figures are in each note.

- **Without pins** (`.unpinned`, `.pre-s11`) means `CORES_PINS` naming an empty file.
- **The `bra.s *` ROM** of #108 and #117 had not been kept; `bra.md` is written from `loop.md` (the bench kit's note, section 4). Its savestate, `picodrive/states/bra-A-state.state`, is A's dump at frame 150 wrapped as `RASTATE`, as `A-state.state` is of `loop.md`'s, whose dump came out byte-identical to the one kept.
- **Set a screen aside by copying its folder.** The first pass renamed the folders on the host, and the next screen of the same name emptied the renamed one: the VM still reached it under the old name. Those groups ran again, copying.
