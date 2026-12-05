# Browsing the installed themes and the details of one, never installing.
# Written from src/themeSwitcher/themeSwitcher.c: it opens at the installed
# theme, RIGHT and LEFT change theme and stop at either end, A opens the
# details, X there toggles "Apply icons", B goes back and B again exits. A
# on the details installs the theme: not scripted, it writes the theme into
# the device's settings and icons. The themes are recorded by their
# config.json and preview.png, and listed whole.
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
pause 0.2
grab loading
pause 4
grab installed
press RIGHT
grab next
press LEFT
press LEFT
grab previous
press A
grab details
press X
grab icons-toggled
press X
grab icons-toggled-back
press B
grab back-to-list
quit B
