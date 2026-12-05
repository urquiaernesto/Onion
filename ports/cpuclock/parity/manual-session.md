# Manual session of `cpuclock`

On the device with the build installed, in the Terminal app or a remote shell, as root. It covers what the development machine cannot: the PLL's real registers, the kernel's cpufreq files and the two models.

Setting the clock writes the hardware's registers. Stay between 600 and 1500 MHz, the range the scripts use; never try the extremes by hand.

On a Miyoo Mini Plus:

- [ ] `cpuclock; echo $?` prints a clock in MHz (1200 on a device left alone) and `0`.
- [ ] `cpuclock 600; echo $?` prints `600` and `0`. `cpuclock` alone then prints `600`.
- [ ] `cat /sys/devices/system/cpu/cpufreq/policy0/scaling_governor /sys/devices/system/cpu/cpufreq/policy0/scaling_setspeed` prints `userspace` and `600000`.
- [ ] `cpuclock 1500` prints `1500`; the menus are no slower than before. Then `cpuclock 1200` prints `1200`.
- [ ] `cpuclock 50; echo $?` prints `usage: cpuclock freq[MHz, 100 - 2400]` and `1`, and `cpuclock` still prints `1200`.
- [ ] A game of the Drastic package starts and plays (its launcher runs `cpuclock 1500`).
- [ ] The screen recorder starts and stops a recording (`cpuclock 1600`, then `1200`).

On a Miyoo Mini, then on a Miyoo Mini Flip:

- [ ] `cat /tmp/deviceModel` prints the device's model; `cpuclock` prints a clock and `cpuclock 1200` prints `1200`.

As a user other than root, if the device has one:

- [ ] `cpuclock` dies from `SIGSEGV` (status 139), as the C does: it may not open `/dev/mem`.

Not in this session: the signal the C dies from when no register holds an LPF (`SIGSEGV` or `SIGFPE`, see `intended-differences.md`). A running CPU never has its LPF at zero, and making the C read a zero would mean writing the PLL's registers, which stops the CPU, or mounting a fake over `/dev/mem`, which every program of the system that maps the hardware would read while it is there. Neither is safe for the device.
