# The ends of the list: no arrow on the side where it ends.
program themeSwitcher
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
