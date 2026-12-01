# The install screen through an update, as install.sh and
# src/installUI/test.sh drive it. Written from src/installUI/installUI.c:
# it reads res/ and its flag files from its folder and the progress from
# /tmp/.update_msg, LEFT and RIGHT change the slide (every 10 seconds it
# changes by itself, so a slide depends on timing), A ends it once
# .waitConfirm exists. It runs from a folder of the harness that links the
# installer's res/, so its flags never touch the SD card.
program installUI
requires file /mnt/SDCARD/miyoo/app/.tmp_update/bin/installUI
screen_inputs
shell "mkdir -p installui && ln -sfn /mnt/SDCARD/miyoo/app/.tmp_update/res installui/res && rm -f installui/.installed installui/.waitConfirm installui/.installFailed"
shell "echo 'Preparing update...' > /tmp/.update_msg"
launch /tmp/onion-capture/installui "/mnt/SDCARD/miyoo/app/.tmp_update/bin/installUI"
pause 1.5
grab preparing
shell "echo '1/2: Updating Onion...  42%' >> /tmp/.update_msg"
pause 1.5
grab progress-42
press RIGHT
grab next-slide
press LEFT
press LEFT
grab previous-slide
shell "echo 'Update complete!' >> /tmp/.update_msg"
pause 1.5
grab complete
shell "touch installui/.waitConfirm && echo 'Press any button to turn off' >> /tmp/.update_msg"
pause 1.5
grab wait-confirm
shell "touch installui/.installed"
pause 1
grab installed
quit A
grab after-a
shell "rm -f /tmp/.update_msg"
