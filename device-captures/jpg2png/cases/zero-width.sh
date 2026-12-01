# A width of 0: the usage.
# Written from src/jpg2png/jpg2png.c; the capture is of the prebuilt binary
# the Fork ships in .tmp_update/bin, which scales with the hardware. It
# writes <name>.png next to <name>.jpg, scaled to fit 250x360 by default or
# the width and height it is given, and prints the sizes.
program jpg2png
record /mnt/SDCARD/.tmp_update/bin/jpg2png
shell "rm -rf jpg2png && mkdir jpg2png && cp $data/images/landscape.jpg jpg2png/"
run /tmp/onion-capture/jpg2png "jpg2png landscape.jpg 0"
keep /tmp/onion-capture/jpg2png/landscape.png
