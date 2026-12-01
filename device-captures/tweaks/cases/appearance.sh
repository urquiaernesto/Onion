# Appearance, Blue light filter, Theme overrides, Battery percentage and the
# icon menus. Inside an icon menu nothing is pressed but B: A there applies
# an icon pack or an icon.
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
press DOWN DOWN DOWN
press A
grab appearance
press DOWN DOWN DOWN
press A
grab blue-light-filter
walk blue-light-filter 6
press B
press DOWN
press A
grab theme-overrides
press A
grab battery-percentage
walk battery-percentage 7
press B
walk theme-overrides 4
press B
press DOWN
press A
grab icons
press A
grab icon-packs
press B
press DOWN
press A
grab console-icons
press B
press DOWN
press A
grab app-icons
press B
press DOWN
press A
grab expert-icons
press B
quit MENU
