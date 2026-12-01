# The menus of each network service, which need Wi-Fi on (with it off they
# are hidden, as the address is, and the cursor starts on the first item
# shown: Wi-Fi). Entering one with
# A flips the toggle it shows, and nothing else: the service is changed only
# by LEFT and RIGHT, never pressed here.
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
requires setting wifi 1
program tweaks
requires model 354
screen_inputs
shell "touch /mnt/SDCARD/.tmp_update/config/.tweaksHelpCompleted"
launch_app Tweaks
pause 2
press DOWN
press A
grab network
press A
grab wifi
walk wifi 2
press B
press DOWN
press A
grab samba
press B
press DOWN
press A
grab http
walk http 1
press B
press DOWN
press A
grab ssh
walk ssh 1
press B
press DOWN
press A
grab ftp
walk ftp 1
press B
press DOWN
press DOWN
press A
grab vnc
walk vnc 1
press B
grab network-after
quit MENU
