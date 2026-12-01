# The pages of the Activity Tracker over 13 games of test data (4 pages),
# with names as they are stored and as shown, accented and CJK included.
# Written from src/playActivityUI/playActivityUI.c: RIGHT and LEFT turn the
# page and stop at either end, Y shows the raw names, B exits.
program playActivityUI
screen_inputs
use /mnt/SDCARD/Saves/CurrentProfile/play_activity play_activity
launch_app PlayActivity
pause 2.5
grab page1
press RIGHT
grab page2
press RIGHT
grab page3
press RIGHT
grab page4
press RIGHT
grab page4-at-the-end
press Y
grab page4-raw-names
press LEFT
grab page3-raw-names
press LEFT
grab page2-raw-names
press LEFT
grab page1-raw-names
press LEFT
grab page1-at-the-start
quit B
