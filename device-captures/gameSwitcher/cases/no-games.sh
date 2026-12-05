# An empty history.
# Written from src/gameSwitcher (gs_keystate.h, gs_popMenu.h): LEFT and
# RIGHT change game, SELECT cycles the header (time, then total, then
# neither), Y toggles the minimal view and held toggles full screen, X asks
# to remove the game from the history (B keeps it), START opens the menu
# (UP and DOWN move, B closes), UP and DOWN change the brightness, B exits
# to MainUI and MENU exits. A resumes the game: never pressed, it starts the
# game. It is started as runtime.sh starts it. The history, play activity,
# its settings and the screens of the games are the device's own.
program gameSwitcher
# B removes the flag runtime.sh starts gameSwitcher from: a device that has
# one is left alone.
requires no-file /mnt/SDCARD/.tmp_update/.runGameSwitcher
screen_inputs
use /mnt/SDCARD/Saves/CurrentProfile/lists empty-lists
protect /mnt/SDCARD/Saves/CurrentProfile/config
launch /mnt/SDCARD/.tmp_update "LD_PRELOAD=/mnt/SDCARD/miyoo/lib/libpadsp.so gameSwitcher"
pause 2
grab empty
press RIGHT
grab empty-after-right
quit B
