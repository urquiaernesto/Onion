# --confirm, as the installer runs it: every verified package starts marked,
# and leaving asks to confirm doing nothing. B keeps the list, A confirms
# and leaves without applying.
# Written from src/packageManager (keystateHandler.h): R1 and L1 change
# tab (VERIFIED, APPS, EXPERT, SUMMARY, round), UP and DOWN move (and wrap),
# R2 and L2 move by a page, A toggles a package, RIGHT marks it to install
# and LEFT back, X marks every package of the tab and Y undoes the tab,
# START goes to the summary, B exits without applying anything. A or START
# on the summary applies the changes: never pressed. The packages are
# recorded by their config.json and listed whole, and so are the folders
# their installed state is read from.
program packageManager
screen_inputs
record /mnt/SDCARD/App/PackageManager/data config.json
list /mnt/SDCARD/App/PackageManager/data
list /mnt/SDCARD/Emu
list /mnt/SDCARD/App
list /mnt/SDCARD/RApp
launch /mnt/SDCARD/App/PackageManager "/mnt/SDCARD/.tmp_update/bin/packageManager --confirm"
pause 4
grab all-verified-marked
press Y
grab reset
press B
grab confirm-do-nothing
press B
grab back-to-list
press B
grab confirm-again
quit A
