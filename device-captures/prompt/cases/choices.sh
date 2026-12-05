# A title, a message and three choices, as install.sh asks.
# Written from src/prompt/prompt.c: UP and DOWN move in the list (and wrap
# around), A chooses (the exit status is the index of the item, as status in
# run.txt), B cancels unless --required, SELECT shows the info note of the
# item when --info gives one.
program prompt
screen_inputs
launch /mnt/SDCARD/.tmp_update "prompt -t 'Onion' -m 'Welcome to the Onion installer!\\nPlease choose an action:' 'Install' 'Repair' 'Exit'"
pause 1.5
grab first
press DOWN
grab second
press DOWN
grab third
press DOWN
grab wrapped-to-first
press UP
grab wrapped-to-third
press UP
grab second-again
quit A
