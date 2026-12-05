# The easter egg, started the way keymon starts it after the Konami code.
# Written from src/easter/easter.c: a logo bounces until any key, which
# clears the screen and ends it. Where the logo is in a grab depends on
# timing. The ending screen comes only when the logo hits a corner, at a
# time set by the speed of the drawing: not scripted.
program easter
screen_inputs
launch /mnt/SDCARD/.tmp_update/bin "./easter"
pause 1
grab bouncing1
pause 1
grab bouncing2
press A
ended
grab after-a-key
