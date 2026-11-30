# -h or --help alone: the usage on stderr, and it fails all the same.
sendUDP -h
echo "status $?"
sendUDP --help
echo "status $?"
