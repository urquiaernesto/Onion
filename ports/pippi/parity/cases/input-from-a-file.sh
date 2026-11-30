# stdin may be a file.
printf '/mnt/SDCARD/Roms/PS/Doom.chd' > path.txt
pippi < path.txt
echo "status $?"
