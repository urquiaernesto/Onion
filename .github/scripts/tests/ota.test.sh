#!/bin/bash
# OTA on the device: which repository it reads releases and its bootstrap
# script from. The device script is run whole, with the network and the
# device's commands faked.

. "$(dirname "$0")/lib.sh"

OTA=$ROOT/static/build/.tmp_update/script/ota_update.sh
FORK=urquiaernesto/Onion

device() {
	fake curl <<EOF
#!/bin/sh
$RECORD
case "\$*" in *api.github.com*) echo '{"message": "Not Found"}' ;; esac
EOF
	fake ip <<'EOF'
#!/bin/sh
echo "1.0.0.0 via 10.0.0.1 dev wlan0 src 10.0.0.2"
EOF
	fake mount <<'EOF'
#!/bin/sh
echo "/dev/mmcblk0p1 on /mnt/SDCARD type vfat (rw)"
EOF
	fake df <<'EOF'
#!/bin/sh
echo "Filesystem 1M-blocks Used Available Use% Mounted on"
echo "/dev/mmcblk0p1 60000 1000 59000 2% /mnt/SDCARD"
EOF
	fake cat <<'EOF'
#!/bin/sh
if [ "$1" = /mnt/SDCARD/.tmp_update/config/ota_channel ] && [ -n "$OTA_CHANNEL" ]; then
	echo "$OTA_CHANNEL"
else
	exec /bin/cat "$@"
fi
EOF
	local quiet
	for quiet in wget sleep clear reboot; do
		fake "$quiet" <<'EOF'
#!/bin/sh
exit 0
EOF
	done
}

# ota <script> [check]: the device runs it with busybox ash; bash stands in.
ota() {
	with_fakes bash "$@" < /dev/null > /dev/null 2>&1
	true
}

requests() {
	sed -n 's/^curl .*\(https:[^ ]*\).*/\1/p' "$CALLS"
}

stable_check_reads_the_fork() {
	device
	ota "$OTA" check
	assert_eq "https://api.github.com/repos/$FORK/releases/latest" "$(requests)"
}

beta_check_reads_the_fork() {
	device
	OTA_CHANNEL=beta ota "$OTA" check
	assert_eq "https://api.github.com/repos/$FORK/releases/tags/latest" "$(requests)"
}

bootstrap_comes_from_the_fork() {
	device
	ota "$OTA"
	assert_contains "$(requests)" \
		"https://raw.githubusercontent.com/$FORK/main/static/build/.tmp_update/script/ota_bootstrap.sh"
}

repository_is_named_once() {
	device
	sed 's|^GITHUB_REPOSITORY=.*|GITHUB_REPOSITORY=example/elsewhere|' "$OTA" > ota_elsewhere.sh
	ota ota_elsewhere.sh
	assert_eq "https://raw.githubusercontent.com/example/elsewhere/main/static/build/.tmp_update/script/ota_bootstrap.sh
https://api.github.com/repos/example/elsewhere/releases/latest" "$(requests)"
}

it "an OTA check on the stable channel reads the Fork's latest release" stable_check_reads_the_fork
it "an OTA check on the beta channel reads the Fork's release tagged latest" beta_check_reads_the_fork
it "an OTA update downloads its bootstrap script from the Fork" bootstrap_comes_from_the_fork
it "changing the one line that names the repository moves every OTA request" repository_is_named_once

finish
