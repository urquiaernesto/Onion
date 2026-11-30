# The app's place and the number of apps are used for whatever tab is asked
# for, each with its own page size, also when the apps are fewer than a page.
. "$PARITY_DIR/device.sh"
app app-a app-b app-c app-d app-e app-f
for tab in 0 1 2 3 4; do
	run $tab "$(nth_app 2)"
done
