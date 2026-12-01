# A message alone goes to RetroArch's command port on this machine, after a
# ping that has to be answered. Nothing is printed.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 55355 "1.16.0%0a"
sendUDP PAUSE_TOGGLE
echo "status $?"
served
