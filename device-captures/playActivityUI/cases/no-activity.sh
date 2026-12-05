# The Activity Tracker with no play activity at all: an empty folder in
# place of the database, which the program then creates in the overlay.
program playActivityUI
screen_inputs
use /mnt/SDCARD/Saves/CurrentProfile/play_activity -
launch_app PlayActivity
pause 2.5
grab empty
press RIGHT
grab empty-after-right
quit B
