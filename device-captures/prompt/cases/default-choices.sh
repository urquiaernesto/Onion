# No choices given: OK and Cancel, in the language of the device. B cancels.
# Written from src/prompt/prompt.c: UP and DOWN move in the list (and wrap
# around), A chooses (the exit status is the index of the item, as status in
# run.txt), B cancels unless --required, SELECT shows the info note of the
# item when --info gives one.
program prompt
screen_inputs
launch /mnt/SDCARD/.tmp_update "prompt -m 'Are you sure?'"
pause 1.5
grab ok-cancel
press DOWN
grab cancel
quit B
