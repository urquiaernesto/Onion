# infoPanel with a title and a message, waiting for a key, as scripts call
# it ("File not found", "RANDOM GAME"). A confirms.
# Written from src/infoPanel/infoPanel.c: A and RIGHT go forward, B and
# LEFT back, past either end it ends (B and MENU as cancelled), Y shows or
# hides the theme controls, MENU ends it.
program infoPanel
screen_inputs
launch /mnt/SDCARD/.tmp_update "infoPanel --title 'File not found' --message 'The requested file was not found.'"
pause 1.5
grab message
press Y
grab without-controls
press Y
grab with-controls
press RIGHT
grab after-right
quit A
