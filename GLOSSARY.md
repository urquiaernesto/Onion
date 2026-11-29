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
The Upstream commit the migration starts from, and the C against which the Parity of every Port is measured.
_Avoid_: baseline, starting point

**Port**:
A Rust program that replaces one C program as a drop-in: same binary name, arguments, config files and visible behaviour.
_Avoid_: rewrite, redesign

**Parity**:
The property of a Port being indistinguishable from the C program it replaces, as seen by the scripts, MainUI and the person holding the device.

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
