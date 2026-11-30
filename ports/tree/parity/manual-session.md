# Manual session of `tree`

On the Miyoo Mini Plus with the build installed, in the Terminal app or a remote shell. It covers what the development machine cannot: the SD card's FAT32 and a real terminal.

- [ ] `tree` alone prints its usage line and `echo $?` gives `1`.
- [ ] `tree /mnt/SDCARD/Themes` prints the folders with their contents nested under them, line by line as they come, and ends with `<n> directories, <m> files`.
- [ ] Those two numbers equal `find /mnt/SDCARD/Themes -mindepth 1 -type d | wc -l` and `find /mnt/SDCARD/Themes -mindepth 1 ! -type d | wc -l`.
- [ ] `tree /mnt/SDCARD/Roms -e "Imgs" -i "zip"` shows no `Imgs` folder and no file that does not end in `.zip`.
- [ ] `tree /mnt/SDCARD/.tmp_update | head -n 3` prints three lines and returns to the prompt with no error text.
- [ ] `tree /mnt/SDCARD/nowhere; echo $?` prints the name, `0 directories, 0 files` and `0`.
