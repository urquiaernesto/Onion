# System, Startup and Date and time. The date and time menu shows the time
# of day, which run.txt records with each frame.
# Written from src/tweaks (tweaks.c, menus.h, network.h, icons.h): UP and
# DOWN move (and wrap), A enters a menu ending in "..." and toggles or runs
# anything else, SELECT shows the info note of an item, B goes back and
# exits from the top, MENU exits. Only menus are entered with A, always from
# a position counted from the top before any wrap, and never an item that
# runs a tool, a reset, a script or a change: a setting changed would only
# reach the copies, but a tool would write to the SD card. The main menu of
# the Miyoo Mini Plus: System, Network, Button shortcuts, Appearance,
# Advanced, Tools. Each case opens Tweaks afresh with the welcome tooltip
# already seen, in the copy of the settings.
#
# walk <prefix> <n>: DOWN n times, a frame after each.
walk() {
	i=1
	while [ "$i" -le "$2" ]; do
		press DOWN
		grab "$1-$i"
		i=$((i + 1))
	done
}
program tweaks
requires model 354
screen_inputs
shell "touch /mnt/SDCARD/.tmp_update/config/.tweaksHelpCompleted"
launch_app Tweaks
pause 2
press A
grab system
press A
grab startup
walk startup 3
press B
grab system-after-startup
press DOWN
press A
grab date-and-time
walk date-and-time 7
press B
press DOWN
press SELECT
grab note-of-low-battery-warning
press SELECT
grab note-closed
walk system 4
press B
grab main-again
quit MENU
