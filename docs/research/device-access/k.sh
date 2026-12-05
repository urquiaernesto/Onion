#!/bin/sh
# [HOLD=<s>] k.sh KEY...  press each key, hold it HOLD s (default 0.1), release it on /dev/input/event0 (codes from tools/device/harness.sh)
code() { case $1 in UP) echo 103;; DOWN) echo 108;; LEFT) echo 105;; RIGHT) echo 106;; A) echo 57;; B) echo 29;; X) echo 42;; Y) echo 56;; L1) echo 18;; R1) echo 20;; L2) echo 15;; R2) echo 14;; SELECT) echo 97;; START) echo 28;; MENU) echo 1;; *) return 1;; esac; }
octal() { printf '\\%03o' "$1"; }
event() { printf '\\000\\000\\000\\000\\000\\000\\000\\000'; octal $(($1 & 255)); octal $(($1 >> 8 & 255)); octal $(($2 & 255)); octal $(($2 >> 8 & 255)); octal $(($3 & 255)); printf '\\000\\000\\000'; }
send() { printf "$(event 1 "$1" "$2")$(event 0 0 0)" >> /dev/input/event0; }
for key in "$@"; do c=$(code "$key") || { echo "unknown key $key"; exit 1; }; send "$c" 1; sleep "${HOLD:-0.1}"; send "$c" 0; sleep 0.7; done
