# Manual session of `pippi`

On the Miyoo Mini Plus with the build installed, in the Terminal app or a remote shell. It covers what the development machine cannot: a real terminal, a stdin that is really closed, and the processor that refuses the C its unaligned reads.

- [ ] `printf abc | pippi; echo $?` prints `2275822004` and `0`.
- [ ] `printf %s "/mnt/SDCARD/Roms/PS/Crash Bandicoot (USA).chd" | pippi` prints `1558902532`.
- [ ] `printf %s "from stdin" | pippi` prints `1225175639`.
- [ ] `pippi <&-; echo $?` prints `1493889190` and `0`.
- [ ] `pippi < /dev/null` prints `1493889190`.
- [ ] `pippi` alone waits. Type `abc`, Enter, then Ctrl-D: it prints `3154589615` and returns to the prompt.
- [ ] `printf abc | pippi extra arguments | head -n 1` prints `2275822004` and returns to the prompt with no error text.
