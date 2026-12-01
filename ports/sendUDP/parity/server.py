"""The other end of `sendUDP` in the cases: a UDP server that says what it
received and answers what it is told to.

    server.py <address> <port> [<reply>...]

It prints one line per datagram, in the order they came. The first datagram
is answered with the first reply, the second with the second, and so on; a
datagram with no reply left gets none. A reply is text with `%xx` for any
byte, or:

    -              no answer
    other:<text>   <text>, sent from a second socket: an answer that does
                   not come from where the datagram went

Once it listens it creates the file `server.ready`. It runs until SIGTERM,
and first reads what is still waiting in its socket.
"""

import signal
import socket
import sys
from urllib.parse import unquote_to_bytes

stopping = False


def stop(signum, frame):
    # Only a note: a datagram being printed when the signal comes is still
    # printed whole.
    global stopping
    stopping = True


def main():
    address, port, replies = sys.argv[1], int(sys.argv[2]), sys.argv[3:]
    server = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    server.bind((address, port))
    server.settimeout(0.05)
    other = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    signal.signal(signal.SIGTERM, stop)
    open("server.ready", "w").close()

    while True:
        try:
            data, sender = server.recvfrom(65536)
        except socket.timeout:
            # Told to stop and nothing left to read.
            if stopping:
                break
            continue
        print("received %r" % data, flush=True)
        reply = replies.pop(0) if replies else "-"
        if reply == "-":
            continue
        if reply.startswith("other:"):
            other.sendto(unquote_to_bytes(reply[len("other:"):]), sender)
        else:
            server.sendto(unquote_to_bytes(reply), sender)


main()
