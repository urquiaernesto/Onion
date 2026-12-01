# Setting the clock, never saving it. Written from src/clock/main.c: LEFT
# and RIGHT move between day, month, year, hour, minute and second (and stop
# at either end), UP and DOWN change the field, START sets the system time
# and exits (never pressed: it changes the device's clock), B exits. It
# starts from the time of day, which input/state.txt records, so a Port is
# checked with that time. It is started as App/Clock/launch.sh starts it,
# without the line after it that writes the time into the saves.
program clock
screen_inputs
launch /mnt/SDCARD/.tmp_update "HOME=/mnt/SDCARD ./bin/clock"
pause 1.5
grab day
press UP
grab day-up
press RIGHT
grab month
press DOWN
grab month-down
press RIGHT
grab year
press UP
grab year-up
press RIGHT
grab hour
press RIGHT
grab minute
press RIGHT
grab second
press RIGHT
grab still-second
press LEFT LEFT LEFT LEFT LEFT LEFT
grab still-day
hold UP 2
grab day-held-up
quit B
