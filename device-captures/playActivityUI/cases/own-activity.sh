# The Activity Tracker over the device's own play activity, its first page:
# the thumbnails the device has, which the test data does not reach.
program playActivityUI
requires file /mnt/SDCARD/Saves/CurrentProfile/play_activity/play_activity_db.sqlite
screen_inputs
protect /mnt/SDCARD/Saves/CurrentProfile/play_activity
launch_app PlayActivity
pause 2.5
grab page1
quit B
