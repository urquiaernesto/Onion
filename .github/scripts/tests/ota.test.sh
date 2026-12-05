#!/bin/bash
# Runs the OTA script whole. The network and the device commands are faked.

. "$(dirname "$0")/lib.sh"

OTA=$ROOT/static/build/.tmp_update/script/ota_update.sh
FORK=urquiaernesto/Onion

device() {
	export ONION_SYS_DIR=$sandbox/sd/.tmp_update
	mkdir -p "$ONION_SYS_DIR/etc" "$ONION_SYS_DIR/config" "$ONION_SYS_DIR/script" "$ONION_SYS_DIR/bin"
	printf 'x\n' > "$ONION_SYS_DIR/etc/ca-certificates.crt"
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
case "$1" in
	*/.tmp_update/config/ota_channel)
		if [ -n "$OTA_CHANNEL" ]; then
			printf '%s\n' "$OTA_CHANNEL"
			exit 0
		fi
		;;
esac
exec /bin/cat "$@"
EOF
	local quiet
	for quiet in wget sleep clear reboot; do
		fake "$quiet" <<'EOF'
#!/bin/sh
exit 0
EOF
	done
}

run_device() {
	with_fakes bash "$@" < /dev/null >"$sandbox/out" 2>&1
}

ota() {
	run_device "$@" || true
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

remote_script_is_not_run() {
	device
	fake sh <<EOF
#!/bin/sh
$RECORD
exit 0
EOF
	ota "$OTA"
	assert_not_contains "$(requests)" "raw.githubusercontent.com"
	assert_not_contains "$(calls)" "sh "
}

repository_is_named_once() {
	device
	sed 's|^GITHUB_REPOSITORY=.*|GITHUB_REPOSITORY=example/elsewhere|' "$OTA" > ota_elsewhere.sh
	ota ota_elsewhere.sh
	assert_eq "https://github.com
https://api.github.com/repos/example/elsewhere/releases/latest" "$(requests)"
}

check_uses_verified_tls() {
	device
	ota "$OTA" check
	assert_not_contains "$(calls)" "-k"
	assert_not_contains "$(calls)" "--insecure"
	assert_not_contains "$(calls)" "--no-check-certificate"
	assert_contains "$(calls)" "--cacert"
}

ca_bundle_is_shipped() {
	local bundle=$ROOT/static/build/.tmp_update/etc/ca-certificates.crt
	[ -s "$bundle" ] || fail "missing $bundle"
	local n
	n=$(grep -c "BEGIN CERTIFICATE" "$bundle")
	[ "$n" -gt 50 ] || fail "bundle has $n certificates"
}

release_fakes() {
	fake curl <<EOF
#!/bin/sh
$RECORD
url=
out=
prev=
for arg in "\$@"; do
	case "\$prev" in
		--output|-o) out=\$arg ;;
	esac
	case "\$arg" in
		https://*) url=\$arg ;;
	esac
	prev=\$arg
done
case "\$url" in
	*api.github.com*) cat "\$GITHUB/release.json" ;;
	*)
		if [ -n "\$out" ] && [ "\$out" != /dev/null ]; then
			mkdir -p "\$(dirname "\$out")"
			cp "\$GITHUB/payload" "\$out"
		fi
		;;
esac
exit 0
EOF
	fake wget <<EOF
#!/bin/sh
$RECORD
out=
prev=
for arg in "\$@"; do
	case "\$prev" in
		-O) out=\$arg ;;
	esac
	prev=\$arg
done
if [ -n "\$out" ]; then
	mkdir -p "\$(dirname "\$out")"
	cp "\$GITHUB/payload" "\$out"
fi
exit 0
EOF
	fake installUI <<'EOF'
#!/bin/sh
echo 0.0.0.0
EOF
	fake 7z <<EOF
#!/bin/sh
$RECORD
exit 0
EOF
	cat > "$ONION_SYS_DIR/script/shellect.sh" <<'EOF'
#!/bin/sh
nfile=${ONION_SYS_DIR}/shellect.count
n=0
[ -f "$nfile" ] && n=$(cat "$nfile")
printf '%s\n' $((n + 1)) > "$nfile"
if [ "$n" -eq 0 ]; then
	echo stable
else
	echo Yes
fi
EOF
	chmod +x "$ONION_SYS_DIR/script/shellect.sh"
	printf 'hello' > "$GITHUB/payload"
}

write_release() {
	local digest=$1
	if [ "$digest" = omit ]; then
		cat > "$GITHUB/release.json" <<'EOF'
{"assets":[{"name":"Onion-v4.4.0.1.zip","browser_download_url":"https://example.invalid/Onion-v4.4.0.1.zip","size":5,"created_at":"2026-01-01T00:00:00Z"}],"body":"n"}
EOF
	else
		cat > "$GITHUB/release.json" <<EOF
{"assets":[{"name":"Onion-v4.4.0.1.zip","browser_download_url":"https://example.invalid/Onion-v4.4.0.1.zip","size":5,"digest":"$digest","created_at":"2026-01-01T00:00:00Z"}],"body":"n"}
EOF
	fi
}

run_download() {
	run_device "$OTA" || true
}

bad_checksum_is_not_installed() {
	device
	release_fakes
	write_release "sha256:0000000000000000000000000000000000000000000000000000000000000000"
	run_download
	assert_contains "$(cat "$sandbox/out")" "Update stopped: the download does not match the release checksum."
	assert_not_contains "$(calls)" "7z "
	[ ! -f "$ONION_SYS_DIR/download/4.4.0.1.zip" ] || fail "kept a zip that failed the checksum"
}

missing_checksum_is_not_installed() {
	device
	release_fakes
	write_release omit
	run_download
	assert_contains "$(cat "$sandbox/out")" "Update stopped: this release has no SHA-256 checksum."
	assert_not_contains "$(calls)" "7z "
	assert_not_contains "$(calls)" "example.invalid"
}

good_checksum_is_installed() {
	device
	release_fakes
	local hash
	hash=$(sha256sum "$GITHUB/payload" | awk '{print $1}')
	write_release "sha256:$hash"
	run_download
	assert_contains "$(cat "$sandbox/out")" "Checksum OK"
	assert_contains "$(calls)" "7z "
	assert_contains "$(calls)" "--cacert"
	assert_contains "$(calls)" "--continue-at"
	assert_not_contains "$(calls)" "wget "
	assert_not_contains "$(calls)" "-k"
	assert_not_contains "$(calls)" "--no-check-certificate"
}

interrupted_download_is_kept() {
	device
	release_fakes
	local hash
	hash=$(sha256sum "$GITHUB/payload" | awk '{print $1}')
	write_release "sha256:$hash"
	fake curl <<EOF
#!/bin/sh
$RECORD
url=
out=
prev=
for arg in "\$@"; do
	case "\$prev" in
		--output|-o) out=\$arg ;;
	esac
	case "\$arg" in
		https://*) url=\$arg ;;
	esac
	prev=\$arg
done
	case "\$url" in
	*api.github.com*) cat "\$GITHUB/release.json" ;;
	*example.invalid*)
		if [ -n "\$out" ] && [ "\$out" != /dev/null ]; then
			mkdir -p "\$(dirname "\$out")"
			printf 'he' > "\$out"
		fi
		exit 1
		;;
esac
exit 0
EOF
	run_download
	assert_contains "$(cat "$sandbox/out")" "Run OTA update again to resume."
	assert_not_contains "$(calls)" "7z "
	[ -f "$ONION_SYS_DIR/download/4.4.0.1.zip" ] || fail "a short download was deleted"
	[ "$(wc -c < "$ONION_SYS_DIR/download/4.4.0.1.zip")" -lt 5 ] || fail "the partial file is not short"
}

matching_file_is_not_downloaded_again() {
	device
	release_fakes
	local hash
	hash=$(sha256sum "$GITHUB/payload" | awk '{print $1}')
	write_release "sha256:$hash"
	mkdir -p "$ONION_SYS_DIR/download"
	cp "$GITHUB/payload" "$ONION_SYS_DIR/download/4.4.0.1.zip"
	fake curl <<EOF
#!/bin/sh
$RECORD
url=
for arg in "\$@"; do
	case "\$arg" in
		https://*) url=\$arg ;;
	esac
done
case "\$url" in
	*api.github.com*) cat "\$GITHUB/release.json" ;;
	*example.invalid*) exit 1 ;;
esac
exit 0
EOF
	run_download
	assert_contains "$(cat "$sandbox/out")" "Checksum OK"
	assert_contains "$(calls)" "7z "
	assert_not_contains "$(calls)" "example.invalid"
}

same_version_does_not_download() {
	device
	release_fakes
	fake installUI <<'EOF'
#!/bin/sh
echo 4.4.0.1
EOF
	local hash
	hash=$(sha256sum "$GITHUB/payload" | awk '{print $1}')
	write_release "sha256:$hash"
	run_device "$OTA" || true
	assert_contains "$(cat "$sandbox/out")" "Version is up to date"
	assert_not_contains "$(calls)" "example.invalid"
	assert_not_contains "$(calls)" "7z "
}

verify_checks_without_installing() {
	device
	release_fakes
	fake installUI <<'EOF'
#!/bin/sh
echo 4.4.0.1
EOF
	local hash
	hash=$(sha256sum "$GITHUB/payload" | awk '{print $1}')
	write_release "sha256:$hash"
	run_device "$OTA" verify || true
	assert_contains "$(cat "$sandbox/out")" "Checking the published zip. It will not be installed."
	assert_contains "$(cat "$sandbox/out")" "Checksum OK"
	assert_contains "$(cat "$sandbox/out")" "The update was not applied."
	assert_not_contains "$(calls)" "7z "
	assert_not_contains "$(calls)" "reboot"
}

full_bad_file_is_fetched_again() {
	device
	release_fakes
	local hash
	hash=$(sha256sum "$GITHUB/payload" | awk '{print $1}')
	write_release "sha256:$hash"
	mkdir -p "$ONION_SYS_DIR/download"
	printf 'XXXXX' > "$ONION_SYS_DIR/download/4.4.0.1.zip"
	fake curl <<EOF
#!/bin/sh
$RECORD
url=
out=
prev=
nfile="$sandbox/zip.n"
for arg in "\$@"; do
	case "\$prev" in
		--output|-o) out=\$arg ;;
	esac
	case "\$arg" in
		https://*) url=\$arg ;;
	esac
	prev=\$arg
done
case "\$url" in
	*api.github.com*) cat "\$GITHUB/release.json" ;;
	*example.invalid*)
		n=0
		[ -f "\$nfile" ] && n=\$(cat "\$nfile")
		printf '%s\n' \$((n + 1)) > "\$nfile"
		if [ "\$n" -eq 0 ]; then
			exit 1
		fi
		mkdir -p "\$(dirname "\$out")"
		cp "\$GITHUB/payload" "\$out"
		;;
esac
exit 0
EOF
	run_download
	assert_contains "$(cat "$sandbox/out")" "Checksum OK"
	assert_contains "$(calls)" "7z "
	[ "$(grep -c example.invalid "$CALLS")" -eq 2 ] || fail "expected two zip attempts
$(calls)"
}

missing_bundle_stops_before_the_network() {
	device
	rm -f "$ONION_SYS_DIR/etc/ca-certificates.crt"
	run_device "$OTA" check || true
	assert_contains "$(cat "$sandbox/out")" "Update stopped: the certificate bundle is missing."
	assert_not_contains "$(cat "$sandbox/out")" "Press A"
	assert_not_contains "$(calls)" "api.github.com"
}

it "an OTA check on the stable channel reads the Fork's latest release" stable_check_reads_the_fork
it "an OTA check on the beta channel reads the Fork's release tagged latest" beta_check_reads_the_fork
it "an OTA update does not download or run a remote script" remote_script_is_not_run
it "changing the one line that names the repository moves every OTA request" repository_is_named_once
it "an OTA check verifies the server certificate" check_uses_verified_tls
it "the CA bundle is shipped with the update" ca_bundle_is_shipped
it "a download that does not match the release checksum is not installed" bad_checksum_is_not_installed
it "a release without a SHA-256 checksum is not installed" missing_checksum_is_not_installed
it "a download that matches the release checksum is installed" good_checksum_is_installed
it "a short download is kept so the next run can resume" interrupted_download_is_kept
it "a full file that fails the first fetch is downloaded again" full_bad_file_is_fetched_again
it "a file that already matches the checksum is not downloaded again" matching_file_is_not_downloaded_again
it "the same version is not downloaded" same_version_does_not_download
it "verify checks the current release and does not install it" verify_checks_without_installing
it "a missing certificate bundle stops the check before any request" missing_bundle_stops_before_the_network

finish
