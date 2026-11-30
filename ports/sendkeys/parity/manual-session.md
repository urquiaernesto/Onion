# Manual session of `sendkeys`

On the Miyoo Mini Plus with the build installed, in a remote shell unless the line says otherwise. It covers what the development machine cannot: the real input device, and keymon calling the program.

The program writes no `SYN_REPORT`, as the C does not. The kernel holds written events until one comes, which is the next real button event, so nothing here expects a sent key to act on its own.

- [ ] `sendkeys; echo $?` prints the two lines of the usage and `1`.
- [ ] With MainUI on its main menu, `hexdump -C /dev/input/event0 &` and then `sendkeys 57 1 57 0; echo $?` (A pressed and released): it prints `0` at once, hexdump prints nothing and MainUI does nothing.
- [ ] Pressing and releasing a volume button then makes hexdump print the held events before the button's own: one line whose last 8 bytes are `01 00 39 00 01 00 00 00` and one with `01 00 39 00 00 00 00 00`. MainUI opens the selected tab. `kill %1` afterwards.
- [ ] `sendkeys 57; echo $?` prints the usage and `1`, and a volume button pressed afterwards brings no A.
- [ ] On the device, in a list of games, pressing SELECT does what it did before the Port: keymon answers it by sending MENU through `sendkeys`.
- [ ] On the device, if `drastic` is installed, with a Nintendo DS game running: pressing MENU closes the game as it did before the Port, with its progress saved. keymon sends drastic's own exit combination through `sendkeys`.
