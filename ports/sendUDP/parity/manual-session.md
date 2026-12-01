# Manual session of `sendUDP`

On the Miyoo Mini Plus with the build installed, in a remote shell. It covers what the development machine cannot: RetroArch itself at the other end, the device's kernel and a real terminal.

With no game running:

- [ ] `sendUDP` alone prints its usage line and `echo $?` gives `1`.
- [ ] `sendUDP QUIT; echo $?` prints `Ping timeout` three times, takes about two seconds and gives `1`.

With a game running in RetroArch (network commands are on in Onion's RetroArch config):

- [ ] `sendUDP -r 64 VERSION; echo $?` prints RetroArch's version and `0`.
- [ ] `sendUDP -r 128 GET_STATUS` prints a line that starts with `GET_STATUS PLAYING` and names the game.
- [ ] `sendUDP PAUSE_TOGGLE; echo $?` pauses the game and gives `0`, with nothing printed; the same command again resumes it.
- [ ] `sendUDP -h 127.0.0.1 -p 55355 PAUSE_TOGGLE` does the same, twice.
- [ ] `sendUDP ""; echo $?` gives `0` and the game goes on undisturbed.
- [ ] `sendUDP -r 64 VERSION | head -n 1` prints the version and returns to the prompt with no error text.
- [ ] `sendUDP QUIT; echo $?` gives `0` and RetroArch closes.
