# --romscreen behind SAVING, as runtime.sh shows it after a game: the screen
# of the last game in the device's own history, with no footer.
# Written from src/infoPanel/infoPanel.c: A and RIGHT go forward, B and
# LEFT back, past either end it ends (B and MENU as cancelled), Y shows or
# hides the theme controls, MENU ends it.
program infoPanel
requires file /mnt/SDCARD/Saves/CurrentProfile/lists/content_history.lpl
screen_inputs
protect /mnt/SDCARD/Saves/CurrentProfile/lists
record /mnt/SDCARD/Saves/CurrentProfile/romScreens
shell "rm -f /tmp/dismiss_info_panel"
launch /mnt/SDCARD/.tmp_update "infoPanel --message 'SAVING' --persistent --romscreen"
pause 1.5
grab saving
shell "touch /tmp/dismiss_info_panel"
ended
