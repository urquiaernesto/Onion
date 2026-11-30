# Manual session of `pressMenu2Kill`

On the Miyoo Mini Plus with the build installed, in a remote shell unless the line says otherwise. It covers what the development machine cannot: the real input device, the device's own `pkill`, and the scripts that use the program.

- [ ] `pressMenu2Kill; echo $?` prints `Usage: pressMenu2Kill program_name` and `1`.
- [ ] `sleep 600 &` and then `pressMenu2Kill "sleep 600"; echo $?`: pressing A, B, START, SELECT and the volume buttons does nothing; it is still waiting.
- [ ] Pressing MENU then ends it at once, on the press and not on the release, and `pgrep -f "sleep 600"` prints nothing. The shell may report the program itself as `Killed`, with `137`: `pkill -f` matches the program's own command line, as it does with the C.
- [ ] `pressMenu2Kill nothing-by-this-name &`, then `pkill -9 pressMenu2Kill; sleep 1; pgrep pressMenu2Kill` prints nothing: the scripts' way of ending it works.
- [ ] `pressMenu2Kill nothing-by-this-name; echo $?`, then MENU: it prints `0` and the prompt is back.
- [ ] On the device, Apps → Display Calibration (240pSuite, installed from the Package Manager): the suite starts, and a press of MENU closes it and returns to the list of apps.
- [ ] After that, `pgrep pressMenu2Kill` prints nothing.
