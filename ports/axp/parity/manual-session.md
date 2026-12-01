# Manual session of `axp`

On the Miyoo Mini Plus with the build installed, in the Terminal app or a remote shell. It covers what the development machine cannot: the I2C bus and the power chip on it.

Writing to the power chip can break the device. Every write below gives a register the value it already holds, and nothing else may be tried. Before installing the build, on the Base, run `axp` and `axp 21` and keep their output: the build must print the same.

- [ ] `axp` prints `Usage: axp reg_addr [+][write_val]`, a blank line, `Registers:` and 16 lines from `00 :` to `F0 :`, each with 16 values in two capital hex digits, and `echo $?` gives `0`. The registers that do not change by themselves (`21`, `10`, `12`) hold what the Base showed.
- [ ] `axp 21` prints `Read /dev/i2c-1-34 reg 21, read value:<v>`, `<v>` in lower-case hex, the same as on the Base, and `echo $?` gives `0`.
- [ ] `axp 0x21`, `axp " 21"` and `axp 121` print the same line as `axp 21`, the last with `reg 121`.
- [ ] `axp B9` prints the battery's percentage in hex, near what the battery icon shows.
- [ ] `axp 21 <v>`, with the `<v>` read above, prints `Write /dev/i2c-1-34 reg 21, write value:<v>` and `0`; `axp 21` still reads `<v>`; the screen does not change.
- [ ] `axp 21 +0` prints `Bit Write /dev/i2c-1-34 reg 21, write value:<v>` and `0`; `axp 21` still reads `<v>`.
- [ ] `axp 21 zz; echo $?` prints `Error on written value zz`, `axp write error: -1 Invalid argument` and `1`, and `axp 21` still reads `<v>`: an argument that is no number never reaches the chip.
- [ ] `axp | head -n 3` prints three lines and returns to the prompt with no error text.
