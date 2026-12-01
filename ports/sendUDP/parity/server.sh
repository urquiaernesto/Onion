# What the cases share, sourced by them: the server `sendUDP` talks to, and
# a clock for what it does when nobody answers.

server=

# A case that ends early leaves no server behind to hold the next one's port.
trap 'if [ -n "$server" ]; then kill "$server" 2> /dev/null; wait "$server"; fi' EXIT

# serve <address> <port> [<reply>...]: starts server.py, which explains the
# replies, and returns once it listens. Where the image is emulated its
# programs crash at random, so a server that dies before it listens is
# started again, twice at most.
serve() {
	local try
	rm -f server.ready
	for try in 1 2 3; do
		python3 "$PARITY_DIR/server.py" "$@" > server.log 2> server.err &
		server=$!
		until [ -e server.ready ]; do
			kill -0 "$server" 2> /dev/null || break
			sleep 0.05
		done
		[ ! -e server.ready ] || return 0
		wait "$server"
		cat server.err >&2
	done
	server=
	echo "the server did not start"
	exit 99
}

# served: stops the server and prints every datagram it received.
served() {
	kill "$server"
	wait "$server"
	server=
	cat server.err >&2
	cat server.log
}

# lasts <milliseconds> <command>...: runs the command, prints its status and
# whether it took at least that long. Never how long, which is the machine's,
# but a run that takes half a minute more is waiting for something else.
lasts() {
	local least=$1 start status=0 took
	shift
	start=$(date +%s%N)
	"$@" || status=$?
	took=$((($(date +%s%N) - start) / 1000000))
	echo "status $status"
	if [ "$took" -lt "$least" ]; then
		echo "took less than $least ms"
	elif [ "$took" -ge $((least + 30000)) ]; then
		echo "took over 30 s more than $least ms"
	else
		echo "took at least $least ms"
	fi
}
