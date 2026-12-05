# --persistent with nothing to show draws nothing and waits for the flag,
# as advexec.sh runs it.
# Written from src/infoPanel/infoPanel.c: A and RIGHT go forward, B and
# LEFT back, past either end it ends (B and MENU as cancelled), Y shows or
# hides the theme controls, MENU ends it.
program infoPanel
screen_inputs
shell "rm -f /tmp/dismiss_info_panel"
launch /mnt/SDCARD/.tmp_update "infoPanel --persistent"
pause 1.5
grab waiting
shell "touch /tmp/dismiss_info_panel"
ended
