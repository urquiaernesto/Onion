# installUI with its arguments: --begin and --total offset the progress and
# --message is the first message, when /tmp/.update_msg does not exist.
program installUI
requires file /mnt/SDCARD/miyoo/app/.tmp_update/bin/installUI
screen_inputs
shell "mkdir -p installui && ln -sfn /mnt/SDCARD/miyoo/app/.tmp_update/res installui/res && rm -f installui/.installed installui/.waitConfirm installui/.installFailed /tmp/.update_msg"
launch /tmp/onion-capture/installui "/mnt/SDCARD/miyoo/app/.tmp_update/bin/installUI --begin 50 --total 2 --message 'Installing themes...'"
pause 1.5
grab message
stop
grab after-sigterm
