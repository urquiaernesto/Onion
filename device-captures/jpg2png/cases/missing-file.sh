# A file that does not exist: the usage.
program jpg2png
record /mnt/SDCARD/.tmp_update/bin/jpg2png
shell "rm -rf jpg2png && mkdir jpg2png"
run /tmp/onion-capture/jpg2png "jpg2png nothing.jpg"
