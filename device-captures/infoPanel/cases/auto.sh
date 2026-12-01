# --auto: drawn once, and it ends without waiting.
# Written from src/infoPanel/infoPanel.c: A and RIGHT go forward, B and
# LEFT back, past either end it ends (B and MENU as cancelled), Y shows or
# hides the theme controls, MENU ends it.
program infoPanel
screen_inputs
launch /mnt/SDCARD/.tmp_update "infoPanel --title 'MIGRATION SUCCESSFUL' --message 'mGBA save transferred to gpSP.' --auto"
ended
grab message
