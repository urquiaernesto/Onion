# An app named after the tab: the list starts at the app's place among the
# installed apps, or as far down as a page of four allows.
. "$PARITY_DIR/device.sh"
app app-a app-b app-c app-d app-e app-f
for place in 1 2 3 4 5 6; do
	run 5 "$(nth_app $place)"
done
