# BusyBox under qemu-arm against the Stock firmware's 1.20.2

2026-12-04 20:36 UTC, qemu-busybox.sh, qemu-arm version 3.1.0 (Debian 1:3.1+dfsg-8+deb10u12).

| Variant | Cases | Same as 1.20.2 | Expected differences | Unexpected differences |
|---|---|---|---|---|
| Os | 70 | 66 | 4 |  none |
| O2 | 70 | 66 | 4 |  none |
| O3 | 70 | 66 | 4 |  none |
| Os-lto | 70 | 66 | 4 |  none |
| O2-lto | 70 | 66 | 4 |  none |
| O3-lto | 70 | 66 | 4 |  none |

## Expected differences

- `sed-E-disc`: 1.20.2 has no sed -E (only -r); 1.38.0 accepts it. A fix, as sed-E-strip
- `sed-E-strip`: 1.20.2 has no sed -E (only -r) and prints its usage; 1.38.0 accepts -E. A fix: cue_gen.sh calls sed -E, which fails on the device today
- `timeout`: 1.20.2 wants timeout -t SECS PROG, 1.38.0 timeout SECS PROG. No script under static/ calls timeout
- `xargs-I`: 1.20.2 has no xargs -I. No script under static/ uses it
- `xargs-head`: head closes the pipe early: 1.38.0's xargs says on stderr that its child died of SIGPIPE (signal 13), 1.20.2's says nothing; stdout and the status are the same. No script under static/ pipes xargs into head

## Deferred to the device script

- `mount -o bind`, `mount -o loop`, `umount`: a container cannot mount. device-busybox.sh runs them on the device (2026-12-04, O2: bind passed; loop skipped, the kernel has no loop driver). Here only the listing, `mount | grep`, is compared.

## sh -n on every script under static/

| Variant | Scripts | Result |
|---|---|---|
| Os | 280 | all pass |
| O2 | 280 | all pass |
| O3 | 280 | all pass |
| Os-lto | 280 | all pass |
| O2-lto | 280 | all pass |
| O3-lto | 280 | all pass |

## Cases

Every case, by name; the command lines are in qemu-busybox.sh. A case not in a variant's <variant>-diff.txt gave 1.20.2's output and status.

`sed-E-strip` `sed-E-disc` `sed-r` `sed-n-p` `sed-ne-alt` `sed-tr` `sed-d` `sed-i` `sed-i-append` `sed-json` `grep-cut` `grep-q` `grep-E` `grep-v-i-c-n` `awk-F` `awk-v-printf` `awk-skip` `awk-split` `awk-fields` `awk-nr-end` `awk-builtins` `awk-gsub-match` `cut` `tr` `sort` `sort-o` `find-iname` `find-not` `find-type` `find-exec` `stat` `basename-dirname` `unzip-count` `unzip-list` `unzip-extract` `sums` `sha256sum-c` `seq-expr` `printf-dd` `echo` `head-tail-wc` `date` `readlink-realpath` `cp-mv` `ls` `touch-test-mkdir` `mktemp` `utf8` `sh-expansions` `sh-control` `sh-read-set` `sh-trap-test` `sh-words` `tar-gzip-base64` `xargs-head` `uniq-tac-rev` `xargs-I` `diff-cmp-du` `df` `timeout` `sleep-nice` `hexdump-od-dd` `env-true-false` `rm` `mount` `ps` `top` `pgrep` `pkill` `killall` 

## What 1.20.2 printed in the cases added since 2026-12-01

### rm (rc=0)

```
rm -f file: rc=0
rm -f missing: rc=0
rm: can't remove 'rmcase/missing': No such file or directory
rm missing: rc=1
rm -rf dir/: rc=0
rm -f several: rc=0
rm -rf glob: rc=0
rm -r dirs: rc=0
rm dir without -r: rc=1
```

### mount (rc=0)

```
mount lists /: yes
1
```

### ps (rc=0)

```
PID USER TIME COMMAND
PID USER TIME COMMAND
ps | grep: running
ps | grep none: empty
/tmp/qemu-busybox/p/bbtsleepf 600 
ps -e pid: its pid
user: root
```

### top (rc=0)

```
pid first, command: 600 /tmp/qemu-busybox/p/bbtsleept
columns: 9
```

### pgrep (rc=0)

```
pgrep name: its pid
pgrep none: rc=1
pgrep -f: its pid
if pgrep: yes
```

### pkill (rc=0)

```
pkill -9: rc=0 gone, other name running
pkill -2 -f: rc=0 gone
pkill -3: rc=0 gone
pkill: rc=0 gone
pkill -9 -f: rc=0 gone
pkill none: rc=1
```

### killall (rc=0)

```
killall -9: rc=0 gone
killall -2: rc=0 gone
killall -SIGUSR1: rc=0 gone
killall: rc=0 gone
killall -q none: rc=1
killall: bbtsleepz: no process killed
killall none: rc=1
```
