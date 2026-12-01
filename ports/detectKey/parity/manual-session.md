# Manual session of `detectKey`

On the Miyoo Mini Plus with the build installed, in a remote shell unless the line says otherwise. It covers what the development machine cannot: a device that answers which keys are held, which is everything the program is for, and the two scripts that ask it.

- [ ] `detectKey; echo $?` prints `Usage: detectKey [KEY] - Example (MENU button): detectKey 1` and `1`.
- [ ] With no button held, `detectKey 1; echo $?` prints `1` and nothing else.
- [ ] With MENU held down on the device, the same command prints `0`. After letting go, `1` again.
- [ ] With L2 held, `detectKey 15; echo $?` prints `0`, and `detectKey 14; echo $?` (R2, the bit next to it) and `detectKey 1; echo $?` print `1`.
- [ ] With L2 and R2 both held, `detectKey 15; echo $?` and `detectKey 14; echo $?` both print `0`.
- [ ] With MENU held, `detectKey 768; echo $?`, `detectKey -8; echo $?` and `detectKey 99999999999; echo $?` each print `1` and no error text (an Intended difference: the C answers whatever its memory holds, or crashes).
- [ ] On the device: start a game, turn the device off from inside it, and turn it on again without touching MENU: the game resumes.
- [ ] Turn it off from inside the game again and turn it on with MENU held until the main menu shows: the game does not resume.
- [ ] With the installer on the SD card over an installed Onion (the session of `installUI` has this step), turning on with MENU held brings up "Welcome to the Onion installer!" with its three choices; without MENU it updates without asking.
