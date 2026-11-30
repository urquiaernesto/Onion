# An app that is not installed: the first place, among the apps there are.
. "$PARITY_DIR/device.sh"
app app-a app-b app-c app-d app-e app-f
run 5 nowhere
run 5 ""
run 5 APP-A
run 5 app-
run 5 app-a/
