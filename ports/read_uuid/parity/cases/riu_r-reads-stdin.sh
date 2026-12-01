# riu_r gets the program's stdin, and its stderr: neither is redirected.
. "$PARITY_DIR/device.sh"
cat > /config/riu_r <<'RIU'
#!/bin/sh
read -r line
echo "riu_r $* says hello on stderr" >&2
printf 'x\n%s\n' "$line"
RIU
printf 'aa\nbb\ncc\n' | read_uuid 2> stderr
echo "status ${PIPESTATUS[1]}"
grep -c 'says hello' stderr
