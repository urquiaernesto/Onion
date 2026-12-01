# `bootScreen End_Save`, as runtime.sh and install.sh call it. Written from
# src/bootScreen/bootScreen.c: it draws once and ends; the harness keeps the
# screen until it is grabbed.
program bootScreen
screen_inputs
launch /mnt/SDCARD/.tmp_update "bootScreen End_Save"
ended
grab screen
