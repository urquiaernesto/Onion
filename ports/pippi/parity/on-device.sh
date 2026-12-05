#!/bin/bash
# Runs the device's own `pippi` in place of a binary under qemu, for the
# cases the C can only answer on the device: see "Where the captures come
# from" in inventory.md. It is a PARITY_RUNNER of tools/parity.sh.
#
#   PARITY_DEVICE=root@<address> PARITY_RUNNER=ports/pippi/parity/on-device.sh ...
#
# The binary the harness names is not used: the device has the C installed.

set -euo pipefail

shift
exec ssh "${PARITY_DEVICE:?the device to log in to, as ssh names it}" \
	/mnt/SDCARD/.tmp_update/bin/pippi "$@"
