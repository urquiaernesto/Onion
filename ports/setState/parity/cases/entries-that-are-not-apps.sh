# What counts as an installed app is a real folder with a config.json that
# is a file, or a link to one. Nothing else has a place or is counted, and
# what is in config.json does not matter.
. "$PARITY_DIR/device.sh"
app app-a app-b app-c
touch sdcard/App/a-file
mkdir sdcard/App/no-config
mkdir -p sdcard/App/config-is-a-folder/config.json
ln -s app-a sdcard/App/link-to-app
mkdir sdcard/App/app-empty-config sdcard/App/app-linked-config sdcard/App/dangling-config
: > sdcard/App/app-empty-config/config.json
ln -s ../app-a/config.json sdcard/App/app-linked-config/config.json
ln -s nowhere sdcard/App/dangling-config/config.json
mkdir sdcard/App/.app-hidden
echo 'not json' > sdcard/App/.app-hidden/config.json
for place in 1 2 3 4 5 6; do
	run 5 "$(nth_app $place '^\.\?app-')"
done
for name in a-file no-config config-is-a-folder link-to-app dangling-config . ..; do
	run 5 "$name"
done
