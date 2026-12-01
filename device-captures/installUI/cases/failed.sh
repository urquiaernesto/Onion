# The install screen when the install fails: .installFailed ends it with
# the failed colour.
program installUI
requires file /mnt/SDCARD/miyoo/app/.tmp_update/bin/installUI
screen_inputs
shell "mkdir -p installui && ln -sfn /mnt/SDCARD/miyoo/app/.tmp_update/res installui/res && rm -f installui/.installed installui/.waitConfirm installui/.installFailed"
shell "echo 'Invalid zip file' > /tmp/.update_msg"
launch /tmp/onion-capture/installui "/mnt/SDCARD/miyoo/app/.tmp_update/bin/installUI"
pause 1.5
grab running
shell "touch installui/.installFailed"
ended
grab failed
shell "rm -f /tmp/.update_msg installui/.installFailed"
