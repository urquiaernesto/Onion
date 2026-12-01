# A message of several lines with \n, and no title, cancelled with B.
# Written from src/infoPanel/infoPanel.c: A and RIGHT go forward, B and
# LEFT back, past either end it ends (B and MENU as cancelled), Y shows or
# hides the theme controls, MENU ends it.
program infoPanel
screen_inputs
launch /mnt/SDCARD/.tmp_update "infoPanel -m 'NO GAMES FOUND\\n \\nThere seem to be\\nno valid roms.'"
pause 1.5
grab message
quit B
