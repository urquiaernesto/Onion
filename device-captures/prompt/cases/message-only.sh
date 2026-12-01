# A message and no title.
# Written from src/prompt/prompt.c: UP and DOWN move in the list (and wrap
# around), A chooses (the exit status is the index of the item, as status in
# run.txt), B cancels unless --required, SELECT shows the info note of the
# item when --info gives one.
program prompt
screen_inputs
launch /mnt/SDCARD/.tmp_update "prompt -m 'Netplay\\n \\nHost or join a game?' 'Host' 'Join'"
pause 1.5
grab message
stop
