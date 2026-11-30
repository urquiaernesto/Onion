# While its command runs, the program ignores SIGINT and SIGQUIT, as every
# caller of the C library's `system` does: an interrupt that arrives then
# ends neither the program nor its status of 0. The command itself is run
# with both signals as the program had them when it started: here, not
# ignored.
. "$PARITY_DIR/fakes.sh"
mkdir -p fakes
cat > fakes/pkill <<- FAKE
	#!/bin/bash
	# What this process was started with, which is what bash hands on to
	# the programs it runs: the ignored signals are a set of bits, SIGINT
	# the second and SIGQUIT the third.
	ignored=\$((16#\$(sed -n 's/^SigIgn:[[:space:]]*//p' /proc/self/status)))
	echo "pkill started with SIGINT ignored: \$((ignored >> 1 & 1)), SIGQUIT ignored: \$((ignored >> 2 & 1))" >> "$PWD/killed"
	kill -INT "\$(cat "$PWD/pid")"
	kill -QUIT "\$(cat "$PWD/pid")"
	# Time for both to arrive while the program still waits.
	sleep 1
	echo "pkill ran to its end" >> "$PWD/killed"
FAKE
chmod +x fakes/pkill
PATH=$PWD/fakes:$PATH
event $EV_KEY $MENU $PRESSED > "$device"

# In the foreground, where both signals have their default action, and
# under a process number the fake `pkill` can find.
bash -c 'echo $$ > pid; exec pressMenu2Kill retroarch'
echo "status $?"
killed
