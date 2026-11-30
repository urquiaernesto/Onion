# The directory most cases list, sourced by them. Every name is there for
# something `tree` does with it: the order of bytes, the extension after the
# last dot, the kind of entry, a directory to leave out.

mkdir -p sd/.tmp_update "sd/App/With Space" sd/Roms/GBA sd/Roms/empty \
	sd/Roms/logs sd/Saves/states sd/logs

touch sd/.tmp_update/config.json "sd/App/With Space/launch.sh" \
	sd/Roms/GBA/Mario.GBA sd/Roms/GBA/metroid.zip sd/Roms/GBA/zelda.gba \
	sd/Roms/logs/old.log sd/Roms/notes.txt sd/Roms/readme \
	sd/Saves/logs sd/Saves/states/zelda.state1 sd/logs/boot.log \
	sd/.txt sd/9lives.txt sd/Zebra.txt sd/apple.txt sd/archive.tar.gz \
	sd/noext sd/photo.PNG sd/photo.png sd/trailingdot. "sd/two words.txt" \
	"sd/ñandú.png"

# Entries that are neither a directory nor a regular file.
ln -s Roms sd/link-to-dir
ln -s apple.txt sd/link-to-file
ln -s nowhere sd/dangling
mkfifo sd/fifo
