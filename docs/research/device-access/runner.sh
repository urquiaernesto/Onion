#!/bin/sh
# runner.sh <core .so> <rom>: give the screen to RetroArch the way Onion does
# (MainUI ended), without Onion's game launch (which kills dropbear):
#   1. SIGSTOP runtime.sh, so it does not start MainUI again at once;
#   2. end MainUI: SIGTERM (it catches it), then after 5 s SIGKILL, which is
#      what keymon's kill_mainUI() sends (src/common/system/system_utils.h);
#      MainUI ignores SIGINT when runtime.sh starts it;
#   3. run RetroArch with /tmp/ss/ss.cfg appended;
#   4. when RetroArch ends, SIGCONT runtime.sh: it reaps MainUI, runs
#      freemma and starts MainUI again, as after any game.
# LIMIT seconds (default 900) after the start a RetroArch still running is
# quit (QUIT, then SIGTERM, then SIGKILL), so the device never stays without
# MainUI.
S=/tmp/ss
LIMIT=${LIMIT:-900}
log() { echo "$(cut -d' ' -f1 /proc/uptime) $*" >> $S/runner.log; }
export LD_LIBRARY_PATH=/lib:/config/lib:/mnt/SDCARD/miyoo/lib:/mnt/SDCARD/.tmp_update/lib:/mnt/SDCARD/.tmp_update/lib/parasyte
mkdir -p $S/cache $S/saves $S/shots
rm -f $S/runner.done
if pidof retroarch > /dev/null; then log "retroarch already running"; exit 1; fi
rt=$(ps | awk '/[r]untime\.sh/ { print $1; exit }')
[ -n "$rt" ] || { log "no runtime.sh"; exit 1; }
echo "$rt" > $S/runtime.pid
kill -STOP "$rt"
log "runtime.sh $rt stopped"
mainui=$(pidof MainUI)
[ -z "$mainui" ] || kill -TERM $mainui
n=0
while [ -n "$mainui" ] && [ -d /proc/$mainui ] && ! grep -q '^State:.*Z' /proc/$mainui/status 2> /dev/null; do
	sleep 1
	n=$((n + 1))
	if [ $n -eq 5 ]; then kill -KILL $mainui; log "MainUI: SIGKILL"; fi
	if [ $n -ge 12 ]; then log "MainUI did not exit: abort"; kill -CONT "$rt"; touch $S/runner.done; exit 1; fi
done
log "MainUI $mainui ended after ${n}s"
cd /mnt/SDCARD/RetroArch || { kill -CONT "$rt"; exit 1; }
HOME=/mnt/SDCARD/RetroArch LD_PRELOAD=/mnt/SDCARD/miyoo/lib/libpadsp.so ./retroarch -v --appendconfig $S/ss.cfg -L "$1" "$2" > $S/ra.log 2>&1 < /dev/null &
ra=$!
echo $ra > $S/ra.pid
log "retroarch $ra started"
n=0
while kill -0 $ra 2> /dev/null; do
	if [ $n -eq $LIMIT ]; then /mnt/SDCARD/.tmp_update/bin/sendUDP QUIT; log "limit: QUIT"; fi
	if [ $n -eq $((LIMIT + 10)) ]; then kill $ra; log "limit: TERM"; fi
	if [ $n -ge $((LIMIT + 20)) ]; then kill -9 $ra; log "limit: KILL"; fi
	sleep 1
	n=$((n + 1))
done
wait $ra
log "retroarch exit $? after ${n}s"
kill -CONT "$rt"
log "runtime.sh resumed"
touch $S/runner.done
