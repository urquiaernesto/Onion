# With no message among the arguments it fails and prints nothing, whether
# the address is not one or nobody answers the ping. How long that takes and
# what it logs is an Intended difference.
sendUDP -h --help
echo "status $?"
sendUDP -p 41000
echo "status $?"
sendUDP -r 64 -h 127.0.0.1
echo "status $?"
