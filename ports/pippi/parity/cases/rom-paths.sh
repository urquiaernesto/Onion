# What it is for: the hash of a path, as a script would ask for it. Most
# paths have a length that is not a multiple of four.
#
# Captured on the device: see "Where the captures come from" in inventory.md.
while IFS= read -r path; do
	printf %s "$path" | pippi
	echo "status ${PIPESTATUS[1]}"
done << 'PATHS'
/mnt/SDCARD/Roms/GBA/Legend of Zelda, The - The Minish Cap (USA).gba
/mnt/SDCARD/Roms/PS/Crash Bandicoot (USA).chd
/mnt/SDCARD/Roms/GB/Tetris (World) (Rev 1).gb
/mnt/SDCARD/Roms/FC/Super Mario Bros. 3 (USA) (Rev 1).nes
../../Roms/ARCADE/sf2.zip
PATHS
