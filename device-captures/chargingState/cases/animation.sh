# The charging animation, as runtime.sh starts it at boot when the charger is
# in. Written from src/chargingState/chargingState.c. It shuts the device
# down when the charger is out, and on the Miyoo Mini Plus after 15 seconds
# without a key, so the script needs the charger and ends it with SIGTERM
# within 10 seconds. The frames are an animation: which frame each grab
# catches depends on timing, so a Port's frame is compared with the frame of
# the theme it shows. POWER is not pressed: keymon acts on it too and would
# put the device to sleep.
program chargingState
requires charging
screen_inputs
launch /mnt/SDCARD/.tmp_update "chargingState"
pause 1
grab frame1
pause 0.3
grab frame2
pause 0.3
grab frame3
pause 0.3
grab frame4
stop
grab after-sigterm
