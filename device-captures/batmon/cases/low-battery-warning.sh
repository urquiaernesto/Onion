# The low battery warning batmon draws over a program, provoked by raising
# the threshold to 100% in a copy of the settings: any percentage below it
# warns (not at 100%). MainUI hides it, so a held boot screen stands in for
# a program. It is the system's batmon, already running, that draws.
# Written from src/batmon/batmon.c: at its start and every 15 seconds it
# reads the battery, writes the percentage to /tmp/percBat when it changed
# and logs it in battery_logs.sqlite; it removes /tmp/percBat when it ends
# on SIGTERM. Low battery, plugging the charger and the shutdown cannot be
# provoked: they are in the manual session.
program bootScreen
screen_inputs
shell "mkdir -p /mnt/SDCARD/.tmp_update/config/battery && echo 100 > /mnt/SDCARD/.tmp_update/config/battery/warnAt"
record /mnt/SDCARD/.tmp_update/bin/batmon
launch /mnt/SDCARD/.tmp_update "bootScreen Boot"
ended
pause 3
grab warning
