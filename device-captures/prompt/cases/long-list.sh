# Twelve choices with no message, the ninth selected from the start with
# --selected: the list scrolls.
# Written from src/prompt/prompt.c: UP and DOWN move in the list (and wrap
# around), A chooses (the exit status is the index of the item, as status in
# run.txt), B cancels unless --required, SELECT shows the info note of the
# item when --info gives one.
program prompt
screen_inputs
launch /mnt/SDCARD/.tmp_update "prompt -t 'Netplay' -s 8 'One' 'Two' 'Three' 'Four' 'Five' 'Six' 'Seven' 'Eight' 'Nine' 'Ten' 'Eleven' 'Twelve'"
pause 1.5
grab ninth
press DOWN
press DOWN
press DOWN
grab twelfth
press DOWN
grab wrapped-to-first
hold UP 1.5
grab after-holding-up
quit B
