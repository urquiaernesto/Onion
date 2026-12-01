# The ends of the list: no arrow on the side where it ends.
program themeSwitcher
# On every start the C runs script/themes_extract_previews.sh, which deletes
# a theme archive in Themes that is already installed and unpacks the
# others into Themes/.previews. With no archive it writes nothing; a copy
# of Themes, every theme whole, would not fit in the device's /tmp.
requires no-file '/mnt/SDCARD/Themes/*.zip'
requires no-file '/mnt/SDCARD/Themes/*.7z'
requires no-file '/mnt/SDCARD/Themes/*.rar'
screen_inputs
record /mnt/SDCARD/Themes config.json
record /mnt/SDCARD/Themes preview.png
list /mnt/SDCARD/Themes
launch_app ThemeSwitcher
pause 4
hold LEFT 4
grab first
press LEFT
grab still-first
hold RIGHT 4
grab last
press RIGHT
grab still-last
quit B
