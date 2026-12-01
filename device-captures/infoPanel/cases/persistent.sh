# --persistent: it stays until /tmp/dismiss_info_panel exists, as runtime.sh
# shows LOADING and SAVING.
# Written from src/infoPanel/infoPanel.c: A and RIGHT go forward, B and
# LEFT back, past either end it ends (B and MENU as cancelled), Y shows or
# hides the theme controls, MENU ends it.
program infoPanel
screen_inputs
shell "rm -f /tmp/dismiss_info_panel"
launch /mnt/SDCARD/.tmp_update "infoPanel --message 'LOADING' --persistent"
pause 1.5
grab loading
shell "touch /tmp/dismiss_info_panel"
ended
grab dismissed
