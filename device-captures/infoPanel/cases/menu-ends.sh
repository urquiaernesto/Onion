# MENU ends any panel as cancelled.
# Written from src/infoPanel/infoPanel.c: A and RIGHT go forward, B and
# LEFT back, past either end it ends (B and MENU as cancelled), Y shows or
# hides the theme controls, MENU ends it.
program infoPanel
screen_inputs
launch /mnt/SDCARD/.tmp_update "infoPanel -t 'Gallery' -m 'No screenshots found'"
pause 1.5
grab message
quit MENU
