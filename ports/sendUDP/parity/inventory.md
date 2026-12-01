# Observable surface of `sendUDP`

Written from `src/sendUDP/sendUDP.c` and `src/common/utils/udp.c` as the Fork adopted them (tag `port-base`), before porting. Every item names the cases in `cases/` that cover it, or is marked **unverified** with the reason.

No script in `static/` or `src/` calls `sendUDP`. It is installed in `.tmp_update/bin`, which is on `PATH` in the Terminal app and in a remote shell, so its callers are people and whatever they script, to drive RetroArch through its command port.

In the cases the other end is `server.py`, started through `server.sh`: it prints every datagram it receives and answers what the case tells it to.

## Arguments and options

| Item | Cases |
| --- | --- |
| No arguments: usage on stderr, exit 1, nothing sent | `no-arguments` |
| `-h` or `--help` as the only argument: usage on stderr, exit 1 | `help` |
| With no `argv[0]` at all the usage names the program `(null)` | **unverified**: the harness cannot start a program without one. The Port prints `(null)` there too. |
| The message is the last argument that is neither an option nor an option's value, sent as its bytes | `message-only`, `message-with-any-bytes`, `options-given-twice` |
| With no option the message goes to `127.0.0.1`, port 55355 | `message-only` |
| `-h <address>` names the address: four decimal numbers with dots, none with a zero in front. Anything else, a name included, fails | `address`, `address-that-is-not-one` |
| `-p <port>` names the port, read as `atoi` reads it: spaces, a sign and digits, then anything | `port`, `port-as-the-c-reads-it` |
| Only the low 16 bits of the port count | `port-as-the-c-reads-it` |
| A port too large for `atoi` is 2147483647, which is port 65535; one too far below zero is port 0 | `port-too-large`, `port-zero` |
| A port that is not a number is port 0, where nothing can be sent | `port-zero` |
| `-r <size>` waits for an answer and prints it; the size is read as `atoi` reads it | `response`, `response-size-zero` |
| `-r 0`, or a size that is not a number, waits for no answer | `response-size-zero` |
| A negative `-r` is a size no memory can hold: exit 1 before anything is sent | `response-size-negative` |
| An option given again replaces the earlier value | `options-given-twice` |
| An option that is the last argument is ignored | `option-without-value` |
| An option takes the argument after it as its value whatever it looks like, and any other argument is the message, `--help` and unknown options included | `option-as-value` |
| No message among the arguments, where the address is not one or the ping is not answered: exit 1, nothing printed | `no-message` |
| No message among the arguments, with a server that answers the ping | **unverified**: the C reads a pointer it never set, so there is nothing to capture. Under qemu it hung. The Port fails at once: see the Intended differences. |
| An empty message, `sendUDP ""`, is sent as an empty datagram | **unverified**: qemu refuses to send an empty datagram (`Bad address`), which the device's kernel does not, so a capture would be of qemu. The Port makes the same call as the C. The manual session sends one. |

## The exchange with the server

| Item | Cases |
| --- | --- |
| Before the message goes a ping, the datagram `VERSION`, and the message goes only once the ping is answered | `message-only`, `ping-never-answered` |
| Any datagram answers the ping: empty, longer than 32 bytes, from another address or port | `ping-answered-with-anything` |
| The ping waits 100 ms for its answer | `nobody-listening`, `ping-never-answered` |
| A try that fails is made again from the start, three in all, with half a second after each, the last included | `nobody-listening`, `ping-never-answered`, `ping-answered-late`, `address-that-is-not-one`, `port-zero` |
| With `-r`, the answer is the next datagram that arrives after the message, whoever sent it | `response`, `response-from-somewhere-else` |
| The answer is printed up to its first NUL byte, as it came, with a newline after it | `response`, `response-with-a-nul`, `response-with-any-bytes`, `response-that-is-empty` |
| An answer longer than the size is cut to it | `response-longer-than-asked` |
| Without `-r` nothing is printed | `message-only` |
| With `-r` and no answer to the message within 60 s the try fails, and the three tries take over three minutes | **unverified**: a case would hold every run of the checks for three minutes. The Port sets the same timeout on the same socket, and the unit tests of `utils/udp` cover the tries. The manual session does not wait for it either. |
| A socket that cannot be created, or whose timeout cannot be set | **unverified**: it cannot be provoked on the development machine. |

## Files read and written

| Item | Cases |
| --- | --- |
| Reads no file and writes none | `writes-no-file` |

## Standard output and standard error

| Item | Cases |
| --- | --- |
| A write to stdout that fails is not an error | `stdout-that-cannot-be-written` |
| A write to stderr that fails is not an error | `stderr-that-cannot-be-written` |
| What is written on stderr (usage, `Ping timeout`, and the `perror` lines for an address that is not one, a ping or a message that cannot be sent, an answer that does not come, memory that cannot be had) | **unverified**: stderr is log, and the checks never compare it. The Port writes the C's texts, read side by side with the C's under qemu when the Port was written; one of them differs on purpose, see the Intended differences. Each case that provokes one checks what goes with it: the status, what stdout holds and what the server received. |

## Screens

None.

## Signals

| Item | Cases |
| --- | --- |
| `SIGPIPE` kills it when it writes the answer to a pipe nobody reads | `closed-pipe` |
| It handles no signal: every other one keeps its default action | **unverified**: a kill while it waits leaves no output to compare. The C installs no handler. The Port installs one, for `SIGPIPE` alone: the shared entry point uses it to give that signal back the default action Rust takes away. |

## Exit codes

| Item | Cases |
| --- | --- |
| 0 once the message is sent and, with `-r`, an answer received | `message-only`, `response` |
| 1 for the usage, for memory that cannot be had and after three failed tries | `no-arguments`, `help`, `response-size-negative`, `nobody-listening`, `ping-never-answered` |
| Killed by `SIGPIPE` (141 to a shell) | `closed-pipe` |
