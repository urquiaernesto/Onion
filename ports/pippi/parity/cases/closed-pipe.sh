# Writing to a pipe nobody reads kills it with SIGPIPE, silently.
mkfifo pipe
exec 3<> pipe 4> pipe 3<&-
pippi < /dev/null >&4
