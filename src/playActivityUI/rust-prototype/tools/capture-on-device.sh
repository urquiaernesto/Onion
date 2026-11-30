#!/bin/sh
# PROTOTYPE. Runs ON the Miyoo Mini Plus. Launches one app the way MainUI does
# (cmd_to_run.sh), walks its pages with injected key presses and saves the
# framebuffer, memory and timing of each step under /tmp/proto-cap/<name>/.
#
# usage: capture-on-device.sh <App folder> <name>
app=$1
name=$2
out=/tmp/proto-cap/$name
mkdir -p $out
rm -f $out/*

grab() {
    cat /sys/class/graphics/fb0/pan > $out/$1.pan 2> /dev/null
    cat /dev/fb0 > $out/$1.raw
    pid=$(pidof playActivityUI)
    grep -E "VmRSS|VmHWM|VmSize|Threads" /proc/$pid/status > $out/$1.mem 2> /dev/null
}
# One key event plus the SYN_REPORT that makes evdev deliver it.
# (Onion's `sendkeys` writes no SYN_REPORT, so readers never wake up.)
key() {
    printf "\000\000\000\000\000\000\000\000\001\000\\$(printf %03o $1)\000\\00$2\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000" > /dev/input/event0
}
press() {
    key $1 1
    sleep 0.1
    key $1 0
    sleep 0.7
}

while ! pidof MainUI > /dev/null; do sleep 0.5; done
sleep 2
echo "cd /mnt/SDCARD/App/$app; chmod a+x ./launch.sh; LD_PRELOAD=/mnt/SDCARD/miyoo/app/../lib/libpadsp.so   ./launch.sh" > /tmp/cmd_to_run.sh
start=$(date +%s)
killall MainUI
i=0
while ! pidof playActivityUI > /dev/null; do
    sleep 0.2
    i=$((i + 1))
    [ $i -gt 100 ] && echo "never started" && exit 1
done
sleep 2.5
cat /proc/$(pidof playActivityUI)/maps > $out/maps.txt
grab page1
press 106; press 106          # right, right
grab page3
press 56                      # Y: raw names
grab page3-raw
press 105                     # left
grab page2-raw
press 29                      # B: exit
i=0
while pidof playActivityUI > /dev/null; do
    sleep 0.2
    i=$((i + 1))
    [ $i -gt 50 ] && echo "did not exit on B" && break
done
i=0
while ! pidof MainUI > /dev/null; do
    sleep 0.5
    i=$((i + 1))
    [ $i -gt 60 ] && echo "MainUI did not come back" && break
done
sleep 3
grab mainui-after
echo "done $name"
