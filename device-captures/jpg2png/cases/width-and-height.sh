# A 480x640 photo in 400x300: the height limits it.
# Written from src/jpg2png/jpg2png.c; the capture is of the prebuilt binary
# the Fork ships in .tmp_update/bin, which scales with the hardware. It
# writes <name>.png next to <name>.jpg, scaled to fit 250x360 by default or
# the width and height it is given, and prints the sizes.
program jpg2png
record /mnt/SDCARD/.tmp_update/bin/jpg2png
shell "rm -rf jpg2png && mkdir jpg2png && cp $data/images/portrait.jpg jpg2png/"
run /tmp/onion-capture/jpg2png "jpg2png portrait.jpg 400 300"
keep /tmp/onion-capture/jpg2png/portrait.png
