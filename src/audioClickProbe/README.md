# PROTOTYPE: click through audioserver's pipe

Throwaway code for the wayfinder ticket [Play a click through the audio pipe on the device](https://github.com/urquiaernesto/Onion/issues/23). It lives on the `prototype/device-port` branch and is never merged. The results are in the ticket.

`clickprobe` is one `std`-only Rust file. It decodes a PCM WAV (or makes a sine tone), converts it to S16LE 48 kHz stereo and writes it to `/tmp/audio_fifo_server`, opened read-write with `std::fs::OpenOptions`. `--route dsp` takes the fallback instead: `/dev/dsp` through `libpadsp.so`. The options are listed at the top of `src/main.rs`.

## Run it

`IP` is the Miyoo Mini Plus (SSH on, `root`, empty password). Everything goes to `/tmp` on the device, which is RAM; nothing is written to the SD card.

```sh
./build.sh
ssh root@IP 'cat > /tmp/clickprobe && chmod +x /tmp/clickprobe' < target/armv7-unknown-linux-gnueabihf/release/clickprobe
ssh root@IP 'cat > /tmp/click-app.sh && chmod +x /tmp/click-app.sh' < click-app.sh

# In the place of an app (MainUI exits and comes back by itself): one beep, three clicks.
ssh root@IP 'echo "/tmp/click-app.sh" > /tmp/cmd_to_run.sh; killall MainUI; sleep 9; cat /tmp/click-app.log'

# From a shell, next to MainUI.
ssh root@IP '/tmp/clickprobe /mnt/SDCARD/miyoo/app/sound/change.wav'
ssh root@IP 'LD_PRELOAD=/mnt/SDCARD/miyoo/lib/libpadsp.so /tmp/clickprobe --route dsp /mnt/SDCARD/miyoo/app/sound/change.wav'
```

Never `kill -9` MainUI and never kill `audioserver` from a shell.
