#!/bin/sh
# PROTOTYPE. Same launch.sh as App/PlayActivity, plus a log of the Port's stderr.
echo $0 $*
cd $(dirname "$0")
./playActivityUI 2> /mnt/SDCARD/App/PlayActivityRust/proto.log
