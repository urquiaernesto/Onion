#!/bin/sh
# PROTOTYPE. Runs the probe in the place of an app: MainUI has exited, audioserver is running.
# On the device: copy to /tmp, then
#   echo "/tmp/click-app.sh" > /tmp/cmd_to_run.sh; killall MainUI
W=/mnt/SDCARD/miyoo/app/sound/change.wav
{
ps | grep -E "audioserver|MainUI" | grep -v grep
echo "LD_PRELOAD=$LD_PRELOAD"
sleep 1
/tmp/clickprobe --tone 440 1000
sleep 1
/tmp/clickprobe --repeat 3 --gap-ms 800 $W
sleep 1
} > /tmp/click-app.log 2>&1
