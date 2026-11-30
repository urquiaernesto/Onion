#!/bin/sh
# usage: startup.sh <App folder> <name>   -> time from process start to its first frame being in fb0
app=$1; name=$2
want=$(dd if=/tmp/proto-cap/$name/page1.raw bs=4096 count=75 2>/dev/null | md5sum | cut -c1-32)
up() { cut -d' ' -f1 /proc/uptime | tr -d .; }
key() { printf "\000\000\000\000\000\000\000\000\001\000\\$(printf %03o $1)\000\\00$2\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000" > /dev/input/event0; }
killall -TERM playActivityUI 2>/dev/null
while ! pidof MainUI > /dev/null; do sleep 0.5; done; sleep 3
echo "cd /mnt/SDCARD/App/$app; chmod a+x ./launch.sh; LD_PRELOAD=/mnt/SDCARD/miyoo/app/../lib/libpadsp.so   ./launch.sh" > /tmp/cmd_to_run.sh
t0=$(up); killall MainUI
while ! pidof playActivityUI > /dev/null; do :; done
t1=$(up)
n=0
while [ "$(dd if=/dev/fb0 bs=4096 count=75 2>/dev/null | md5sum | cut -c1-32)" != "$want" ]; do n=$((n+1)); [ $n -gt 400 ] && break; done
t2=$(up)
echo "$name: MainUI killed -> process visible $(( (t1-t0)*10 )) ms; process visible -> first frame on screen $(( (t2-t1)*10 )) ms (samples $n)"
sleep 2; killall -TERM playActivityUI; sleep 1
