# `bootScreen Boot <message>`: the second argument is drawn as a message.
program bootScreen
screen_inputs
launch /mnt/SDCARD/.tmp_update "bootScreen Boot 'Updating, please wait...'"
ended
grab screen
