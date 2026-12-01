# batmon ended with SIGTERM: /tmp/percBat goes, the log gets the duration.
# Written from src/batmon/batmon.c: at its start and every 15 seconds it
# reads the battery, writes the percentage to /tmp/percBat when it changed
# and logs it in battery_logs.sqlite; it removes /tmp/percBat when it ends
# on SIGTERM. Low battery, plugging the charger and the shutdown cannot be
# provoked: they are in the manual session.
program batmon
requires file /mnt/SDCARD/Saves/Common/battery_logs/battery_logs.sqlite
protect /mnt/SDCARD/Saves/Common/battery_logs
protect /mnt/SDCARD/.tmp_update/config
record /tmp/deviceSN
daemon /mnt/SDCARD/.tmp_update "batmon"
pause 5
stop
keep /tmp/percBat
keep /mnt/SDCARD/Saves/Common/battery_logs
