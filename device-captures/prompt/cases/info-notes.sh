# --info: the second half of the items are the info notes of the first
# half, shown with SELECT and closed with A, B or SELECT.
# Written from src/prompt/prompt.c: UP and DOWN move in the list (and wrap
# around), A chooses (the exit status is the index of the item, as status in
# run.txt), B cancels unless --required, SELECT shows the info note of the
# item when --info gives one.
program prompt
screen_inputs
launch /mnt/SDCARD/.tmp_update "prompt -i -t 'GAME CORE' 'gpSP' 'mGBA' 'Fast, for most games.' 'Accurate, slower.'"
pause 1.5
grab list
press SELECT
grab note-of-first
press B
grab closed
press DOWN
press SELECT
grab note-of-second
press SELECT
grab closed-again
quit A
