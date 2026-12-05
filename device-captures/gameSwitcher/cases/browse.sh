# The games of the device's own history, every view and the menu.
# Written from src/gameSwitcher (gs_keystate.h, gs_popMenu.h): LEFT and
# RIGHT change game, SELECT cycles the header (time, then total, then
# neither), Y toggles the minimal view and held toggles full screen, X asks
# to remove the game from the history (B keeps it), START opens the menu
# (UP and DOWN move, B closes), UP and DOWN change the brightness, B exits
# to MainUI. A and MENU leave by resuming the game: never pressed, they
# write the game's command for runtime.sh, which would start it outside the
# overlays. It is started as runtime.sh starts it. The history, play activity,
# its settings and the screens of the games are the device's own.
program gameSwitcher
# B removes the flag runtime.sh starts gameSwitcher from: a device that has
# one is left alone.
requires no-file /mnt/SDCARD/.tmp_update/.runGameSwitcher
requires file /mnt/SDCARD/Saves/CurrentProfile/lists/content_history.lpl
screen_inputs
protect /mnt/SDCARD/Saves/CurrentProfile/lists
protect /mnt/SDCARD/Saves/CurrentProfile/config
record /mnt/SDCARD/Saves/CurrentProfile/romScreens
record /mnt/SDCARD/Saves/CurrentProfile/play_activity
list /mnt/SDCARD/Saves/CurrentProfile/states
launch /mnt/SDCARD/.tmp_update "LD_PRELOAD=/mnt/SDCARD/miyoo/lib/libpadsp.so gameSwitcher"
pause 2
grab first
press RIGHT
grab second
press RIGHT
grab third
press LEFT
grab second-again
press SELECT
grab header-time
press SELECT
grab header-time-and-total
press SELECT
grab header-none
press Y
grab minimal
press Y
grab normal
hold Y 3
grab full-screen
press Y
grab out-of-full-screen
press START
grab menu
press DOWN
grab menu-second
press DOWN
grab menu-third
press B
grab menu-closed
press X
grab remove-dialog
press B
grab kept
press UP
grab brightness-up
press DOWN
grab brightness-down
quit B
