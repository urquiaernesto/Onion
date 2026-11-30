#!/bin/sh
# PROTOTYPE. The C programs path: /dev/dsp through libpadsp (preloaded by the launch command) to audioserver.
cd /mnt/SDCARD/App/PlayActivityRust
ps | grep audioserver | grep -v grep > /tmp/dsp.log
./playActivityUI --dsp-probe /mnt/SDCARD/miyoo/app/sound/change.wav >> /tmp/dsp.log 2>&1
echo "exit $?" >> /tmp/dsp.log
