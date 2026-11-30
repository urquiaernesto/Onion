#!/bin/sh
# PROTOTYPE. Direct MI_AO: nothing may hold /dev/mi_ao, so no libpadsp and no audioserver.
cd /mnt/SDCARD/App/PlayActivityRust
unset LD_PRELOAD
pkill -9 -f audioserver
sleep 0.5
for p in /proc/[0-9]*; do ls -l $p/fd 2>/dev/null | grep -q mi_ao && echo "holds mi_ao: $(cat $p/comm)"; done > /tmp/ao-direct.log
LD_LIBRARY_PATH=/mnt/SDCARD/miyoo/lib:/config/lib:/lib ./playActivityUI --sound-probe /mnt/SDCARD/miyoo/app/sound/change.wav >> /tmp/ao-direct.log 2>&1
echo "exit $?" >> /tmp/ao-direct.log
