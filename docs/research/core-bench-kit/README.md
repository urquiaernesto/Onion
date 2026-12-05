# Core bench kit (#108): any Core of the batch, one kit per `.so`

The record of ticket #108: #104's PicoDrive-only pre-screen and device kit (`third-party/cores/`, record in `docs/research/picodrive-rebuild/README.md`) made to run any row of `cores.tsv`, for the batch of #3: FBA 2012 (CPS1, CPS2, Neo Geo), FCEUmm, MAME 2003-Plus, Snes9x, gpSP and Beetle PCE Fast. Done 2026-12-02. Nothing here was run on the device.

## 1. What changed

| Before (#104) | Now |
|---|---|
| Core options found as `<core>.opt` under `static/configs/Saves/CurrentProfile/config/`, which misses `MAME 2003-Plus.opt`, `Beetle PCE Fast.opt` and the FBA split Cores | a column `options` in `cores.tsv`: the shipped `.opt` from the repository root, or `-` for the Core's defaults. `core-options.sh <core>` reads it, and refuses a Core with no row, rows that name different files, or a missing file |
| one kit, `build/bench-kit/cores-bench/`, replaced on every use | one kit per `.so`, `build/bench-kit/cores-bench/<core>/`; only that folder is replaced, and its `bench.cfg` points at `/mnt/SDCARD/cores-bench/<core>/` |
| one savestate per scene for every Variant | A's savestate by default; a Variant that refuses it takes its own at the same scene: `<X>:state=<file>` in the matrix, `--state <X>:<file>` in the pre-screen |
| one options file for every run, which a newer Core writes its new options to | each run starts from a fresh `run/core.opt`: the Core's options with the scene's extras, `<key>=<value>` for all Variants or `<X>:<key>=<value>` for one, in the matrix; `--option [<X>:]<key>=<value>` in the pre-screen |
| CPU time includes RetroArch's start and exit | after the five rounds, a control round runs each Variant on each timed scene for one frame (`CONTROL_FRAMES`); the report subtracts it |
| every scene timed | a scene marked `smoke` runs once per Variant, in round 1, must leave a screenshot, and is not ranked |
| the report puts failed runs in the median, truncates half-ticks, gives a percentage against A | see section 2 |

The matrix of `bench-kit.sh`: `<scene> <frames> <content> <state or -> [<extra>...]`, the extras being `smoke`, `<X>:state=<file>`, `<key>=<value>` and `<X>:<key>=<value>` (values cannot hold spaces). A #104 matrix, without extras, is still a valid one. *Since #117 every field is separated by a tab, so paths and values can hold spaces, and a space-separated matrix is refused (`docs/research/core-tooling-fixes/README.md`).* *A long scene must run 1800 frames, the device's run length (#108): `bench-kit.sh` refuses any other count unless the scene is `smoke`.* *Since the batch's closing audits, the Core's pins (`third-party/cores/pins.tsv`) go on every scene line of the kit's matrix before the line's own extras, and only an extra marks a scene `smoke` (`docs/research/core-tooling-fixes/README.md`, section 7).* *Since round 3 of those audits a scene's name cannot hold a comma or a slash, a matrix's last line counts with or without its newline, and a session first removes the results, screenshots and logs of the one before (section 8 there).*

`results.csv` gained a last column `kind` (`long`, `smoke` or `control`), its `game` column is now `scene`, and its `shot` is `-` when the run left no screenshot. *Since round 6 of the closing audits it has a thirteenth column, `limit`: `reached` when RetroArch's log has the line it writes at its frame limit, and no run without it is valid, long, control or smoke, since RetroArch exits 0 when it quits early too (`docs/research/core-tooling-fixes/README.md`, section 10).*

## 2. The report

`bench-report.sh results.csv`, per `.so`:

- A long run is valid when it is in rounds 2–5, exited 0, loaded the state it was given (or had none) and logged 1200 MHz. A control is valid when it exited 0 at 1200 MHz. *Since the closing audits' round 3, each of rounds 2–5 owes exactly one valid run per Variant and scene: four valid rows are not enough when two are of the same round.*
- Per Variant and timed scene: the median CPU ticks of the valid runs (an even count keeps its half-tick), less the median of its valid controls, divided by A's corrected value for the scene.
- A scene is flagged `rerun:` with the reasons when one of rounds 2–5 has no valid run (`no valid run of round 5`) or more than one, a long run is of a round outside 1–5, it has no valid control, a corrected time ≤ 0, was never run by the Variant (`missing`), or is flagged for A.
- Ranking: every Variant whose timed scenes are all valid, by the equal-weight geometric mean of its ratios, lowest first; it qualifies at ≤ 0.90, compared unrounded and exactly (0.900025 shows as 0.9000 and does not qualify; a geometric mean of exactly 0.90, which floating point can put a hair above, qualifies). A Variant with a flagged scene is listed with the scenes to rerun, never ranked.

**The control's savestate is not required.** With `--max-frames=1` RetroArch 1.22.2 checks the frame limit before each `runloop_iterate()` and runs `task_queue_check()` after it (`retroarch.c`, `runloop.c` at `69a4f0ea`): the queued savestate load may not have been read when the run quits, so `state` can be `failed` on a control without anything being wrong. If the first session shows controls that never load the state and the subtraction looks off, raise `CONTROL_FRAMES`.

## 3. Tests

- `.github/scripts/tests/cores.test.sh`, in `run.sh` and `ci`: the options lookup (a Core's file, `-`, no row, rows that disagree, a missing file, every real row); the report's arithmetic and flags (rounds 2–5 less the control with half-ticks, a failed run left out of the median, no valid control, corrected time 0, a missing scene, A flagged, the geometric mean and the unrounded 0.90, a geometric mean of exactly 0.90, a smoke scene); two Cores in one kit, each untouched by the other; each Variant's state and extras carried into the kit, and an extra it cannot read refused; the session's plan (rotation, smoke once, controls last); each run's options and state; the pre-screen's verdict for a Variant screened from its own savestate. All pass on macOS (BSD awk, bash) and in Debian 12 (mawk, dash).
- `third-party/cores/tests/screen-faults.sh` (colima): two new fakes, one that loads only savestates it wrote (screened from its own savestate it passes and says so), one that crashes without the Core option `fake_steady=on` (given as `I:fake_steady=on`, to it alone, it passes). Every check passes.
- A whole session in Debian 12 under BusyBox `sh`, with a fake `retroarch` that logs what `device-bench.sh` reads, burns CPU per frame and writes the screenshot: the run order, B's extra option, C's own savestate, the smoke scene once and the controls last came out as planned, and the report read the result.

## 4. PicoDrive (#107)

The `picodrive` rows take `static/configs/Saves/CurrentProfile/config/PicoDrive/PicoDrive.opt`, the file the old lookup found, so the pre-screen and the kit give it the same options.

Run before #109 took miniretro's reset after loading out of the pre-screen (`docs/research/fbalpha2012-rebuild/README.md`), so with the reset; through the new tooling with B rebuilt (its checks all `ok`, as in #104) and a synthetic 32 KB Mega Drive ROM (a 68000 `bra.s *` loop, no game), the outcome was #104's. Run again on 2026-12-02 with the pre-screen as the batch's closing audits left it (finding V1, `docs/research/core-tooling-fixes/README.md`, section 11), without the reset, on that ROM written again (it was not kept: `build/content/bra.md` is the `loop.md` of `docs/research/picodrive-rebuild/README.md` with `60 FE`, `bra.s *`, and zeros in place of its counting loop) and with every Variant built; A and B below, and C to F pass too:

| Screen | Variant | exit | state | peak | guest insns | frames (every 60th) | verdict |
|---|---|---|---|---|---|---|---|
| 300 frames from boot | A | 0 | ok | 21.39 MiB | 334 M | `f95c09b2` | baseline |
| | B | 0 | ok | 21.32 MiB | 260 M | `f95c09b2` | pass |
| 120 frames from A's savestate | A | 0 | ok | 21.50 MiB | 144 M | `6e206477` | baseline |
| | B | 0 | ok | 21.39 MiB | 111 M | `6e206477` | pass |
| the same, B given it as `B:` its own and `B:picodrive_input1=6` | B | 0 | own | 21.52 MiB | 111 M | `6e206477` | pass; from its own savestate |

The peaks are GNU time's `%M`, in KiB, shown in MiB (`build/screen/picodrive/`: `bra.md/screen.csv` A 21 908, B 21 828; `bra.md@bra-A-state.state` A 22 016, B 21 908; B from its own, `bra.md@bra-A-state.state-own`, 22 036). The first run read about 52 MiB for both, counting miniretro's ffmpeg child, and with the reset counted 337 M and 263 M from boot, 147 M and 114 M from the savestate. No verdict changed, every `record_exit` is 0 and the sampled frames (the screen keeps one in every 60) have the first run's hashes; B runs about 22–23 % fewer guest instructions with the ARM assembly, and its audio hash differs from A's (the assembly YM2612 and mixer), as #104 recorded. `bench-kit.sh picodrive` with a #104-style matrix lays out `cores-bench/picodrive/` with Onion's `PicoDrive.opt`, byte for byte, as `core.opt`. Its commands are unchanged except where the kit lives: copy `build/bench-kit/cores-bench/` to the root of the SD card and start `/mnt/SDCARD/cores-bench/picodrive/device-bench.sh`. *Since the retrospective of `cores-1` (2026-12-02), `device-bench.sh` no longer stops MainUI beside RetroArch: on the device that launch hangs forever, RetroArch's SDL waiting in `ioctl(VT_WAITACTIVE)` for the VT the stopped MainUI holds. It stops `runtime.sh` (SIGSTOP), ends MainUI (SIGTERM, then SIGKILL after `KILL_AFTER`) and resumes `runtime.sh` at the end, which starts MainUI again, as `docs/research/device-access/savestate-recipe.md` does. Run `third-party/cores/device-smoke.sh` before any device session.*
