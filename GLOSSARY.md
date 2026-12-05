# Onion

Onion is a custom firmware for the Miyoo Mini family of handhelds. This repo is a fork that ports Onion's native programs from C to Rust.

## Language

### Project

**Upstream**:
The original `OnionUI/Onion` project, which this repo follows but never writes to.
_Avoid_: original, origin

**Fork**:
This repo, a permanent and independent line of Onion that is not meant to be merged back into Upstream.

**Base**:
The Upstream commit the migration starts from. It never moves.
_Avoid_: baseline, starting point

**Sync**:
Bringing the Fork up to a newer Upstream commit, including carrying every change that touches a Port into that Port.
_Avoid_: update, rebase, pull

**Port**:
A Rust program that replaces one C program as a drop-in: same binary name, arguments, config files and visible behaviour.
_Avoid_: rewrite, redesign

**Parity**:
The property of a Port being indistinguishable from the C program it replaces, as seen by the scripts, MainUI and the person holding the device. It is measured against the Upstream C the Fork has adopted: the Base plus every Upstream change brought in by a Sync. An Intended difference does not break Parity, and neither does text whose glyph edges are smoothed differently while its content, position and size match.

**Reference capture**:
The saved output of a program for a fixed input, which a Port is checked against to establish Parity. It is taken from the Upstream C the Fork has adopted or, for a screen with text, from the Port once that screen has been approved against the C.
_Avoid_: golden file, snapshot, fixture

**Intended difference**:
A behaviour in which a Port departs from the C program on purpose, recorded with its reason.
_Avoid_: deviation, known issue

**Wave**:
A group of Ports that are ported together because they introduce the same part of the shared Rust code. Waves follow a fixed order; the order of the Ports inside one does not matter.
_Avoid_: phase, stage, batch

**Candidate**:
A published build of the Fork that is waiting for its session on the device. It becomes a stable release unchanged, or is replaced by a later Candidate.
_Avoid_: RC, prerelease, nightly

**MainUI**:
Miyoo's closed-source launcher, shipped inside Onion as a prebuilt binary per device model. Onion has no source for it.
_Avoid_: launcher, frontend, menu

### Devices

**Miyoo Mini**:
The original handheld Onion runs on, device model 283.
_Avoid_: MM

**Miyoo Mini Plus**:
The larger Wi-Fi model of the Miyoo Mini, device model 354.
_Avoid_: MMP, Plus

**Miyoo Mini Flip**:
The clamshell model of the Miyoo Mini family, device model 285.
_Avoid_: Flip

**Miyoo Flip**:
A different clamshell handheld outside the Miyoo Mini family, which Onion does not run on.
_Avoid_: Flip, Flip V1

**Stock firmware**:
Miyoo's own system on the device's internal flash, which Onion runs on top of and never modifies.
_Avoid_: firmware (alone), system, rootfs

### SD card

**Leftover**:
A file or folder on the SD card that the operating system of a computer (macOS, Windows or Linux) wrote there on its own while the card was mounted, or keeps there in its trash after a person deleted something. Nothing on the device reads it: it is junk.
_Avoid_: dot file, hidden file, macOS file, metadata

### Emulation

**Core**:
A libretro library that RetroArch loads to emulate one system. Groups of Cores are named by listing them, never as a Wave.
_Avoid_: emulator, plugin

**Rebuild**:
Compiling a Core again from the commit it was already built from, with different compiler options.
_Avoid_: recompile, update

**Version bump**:
Compiling a Core from a newer commit than the one it was built from.
_Avoid_: update, upgrade

**Variant**:
A named configuration of a Core under test, identified by its binary and the Core options used for the comparison.
_Avoid_: flavour
