# SELECT released in MainUI: keymon sends MENU to MainUI. B closes what
# MainUI then opens.
# Written from src/keymon/keymon.c. It is the system's keymon, already
# running, over MainUI at its menu; the volume and brightness it saves go to
# a copy of the settings, and every change is undone at the end. Not
# scripted: POWER (alone it puts the device to sleep, held it shuts it down,
# with MENU it takes a screenshot, a combination that mistimed is POWER
# alone), the Konami code (its last key, A, also starts whatever MainUI has
# selected), and what happens in a game: the manual session.
program keymon
screen_inputs
record /mnt/SDCARD/.tmp_update/bin/keymon
pause 1
grab mainui
press SELECT
pause 1
grab after-select
press B
pause 1
grab after-b
