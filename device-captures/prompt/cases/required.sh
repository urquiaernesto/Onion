# --required: B does nothing, and no hint for it is drawn.
# Written from src/prompt/prompt.c: UP and DOWN move in the list (and wrap
# around), A chooses (the exit status is the index of the item, as status in
# run.txt), B cancels unless --required, SELECT shows the info note of the
# item when --info gives one.
program prompt
screen_inputs
launch /mnt/SDCARD/.tmp_update "prompt -r -m 'Warning: Reinstall will reset everything,\\nremoving any custom emus or apps.' 'Reinstall' 'Cancel'"
pause 1.5
grab required
press B
grab after-b
press DOWN
grab cancel
quit A
