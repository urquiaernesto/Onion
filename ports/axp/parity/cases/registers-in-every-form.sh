# The register is read as `sscanf` reads hex: blanks, a sign, `0x`, digits up
# to the first byte that is none, and a number past a byte. None of it shows
# here but in the status, since no read can work: each is 1.
. "$PARITY_DIR/fakes.sh"
bus_a_file
for register in 0x21 0X21 " 21" "21 trailing" 21zz -1 +21 100 ffffffffff 0x ""; do
	echo "register '$register'"
	axp_run "$register"
	axp_run "$register" 0C
	axp_run "$register" +0C
done
bus_after
