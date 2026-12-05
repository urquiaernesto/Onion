#!/bin/bash
# The patch-creation script: whose releases it reads.

. "$(dirname "$0")/lib.sh"

CREATE_PATCH=$ROOT/.github/create_patch.sh

reads_the_forks_latest_release() {
	fake curl <<EOF
#!/bin/sh
$RECORD
echo '    "browser_download_url": "https://github.com/OnionUI/Onion/releases/download/v4.3.1-1/Onion-v4.3.1-1.zip"'
echo '    "browser_download_url": "https://github.com/urquiaernesto/Onion/releases/download/v4.4.0.1/Onion-v4.4.0.1.zip"'
EOF
	fake wget <<EOF
#!/bin/sh
$RECORD
EOF
	fake unzip <<'EOF'
#!/bin/sh
exit 0
EOF

	with_fakes bash "$CREATE_PATCH" > /dev/null 2>&1

	assert_contains "$(calls)" "curl -s https://api.github.com/repos/urquiaernesto/Onion/releases/latest"
	assert_contains "$(calls)" \
		"wget -O Onion-latest.zip https://github.com/urquiaernesto/Onion/releases/download/v4.4.0.1/Onion-v4.4.0.1.zip"
}

it "the patch-creation script downloads the Fork's latest release" reads_the_forks_latest_release

finish
