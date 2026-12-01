# Every tab, moving and marking packages, then leaving without applying.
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
launch_app PackageManager
pause 0.2
grab loading
pause 4
grab verified
press DOWN
grab verified-second
press DOWN DOWN DOWN DOWN DOWN DOWN
grab verified-scrolled
press R2
grab verified-next-page
press L2
grab verified-previous-page
press UP
press A
grab marked
press A
grab unmarked
press RIGHT
grab marked-to-install
press LEFT
grab unmarked-again
press X
grab all-marked
press START
grab summary-with-changes
press DOWN
grab summary-scrolled
press L1
grab expert
press Y
grab expert-reset
press L1
grab apps
press DOWN
grab apps-second
press L1
grab verified-again
press Y
grab verified-reset
press L1
grab summary-from-the-left
press R1
grab verified-from-the-right
quit B
