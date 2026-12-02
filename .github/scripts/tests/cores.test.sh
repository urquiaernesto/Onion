#!/bin/bash
# The recipe for libretro Cores: the compiler wrapper and the checks every
# build must pass (third-party/cores/).

. "$(dirname "$0")/lib.sh"

CORES=$ROOT/third-party/cores

# A compiler that prints the arguments it was given, one per line.
fake_compiler() {
	fake cc <<'FAKE'
#!/bin/bash
printf '%s\n' "$@"
FAKE
}

wrap() {
	ONION_CC=cc with_fakes "$CORES/cc-wrapper" "$@"
}

forced_flags_come_after_the_makefiles_own() {
	fake_compiler
	out=$(ONION_FLAGS='-Ofast' wrap -O3 -c a.c -o a.o | tr '\n' ' ')
	assert_eq '-O3 -c a.c -o a.o -Ofast ' "$out"
}

a_flag_marked_with_a_bang_is_removed_from_the_line() {
	fake_compiler
	out=$(ONION_FLAGS='-Ofast !-falign-loops=1 !-fno-unroll-loops' \
		wrap -falign-loops=1 -O3 -fno-unroll-loops -falign-loops=16 -c a.c | tr '\n' ' ')
	assert_eq '-O3 -falign-loops=16 -c a.c -Ofast ' "$out"
}

the_real_line_is_logged_and_a_query_is_not() {
	fake_compiler
	export ONION_CC_LOG=$PWD/lines
	ONION_FLAGS='-Ofast !-O2' wrap -O2 -c a.c -o a.o > /dev/null
	ONION_FLAGS='-Ofast' wrap -dumpversion > /dev/null
	assert_eq 'cc -c a.c -o a.o -Ofast' "$(cat lines)"
}

# A Core as the cross binutils describe it. Each part can be replaced before
# the fakes are written: ATTRIBUTES (readelf -A), NEEDED (readelf -d),
# VERSIONS (objdump -T), SYMBOLS (nm).
ATTRIBUTES='Attribute Section: aeabi
File Attributes
  Tag_CPU_name: "7-A"
  Tag_CPU_arch: v7
  Tag_CPU_arch_profile: Application
  Tag_FP_arch: VFPv4
  Tag_Advanced_SIMD_arch: NEONv1 with Fused-MAC
  Tag_DIV_use: Allowed in v7-A with integer division extension
  Tag_Virtualization_use: TrustZone and Virtualization Extensions'
NEEDED=' 0x00000001 (NEEDED)                     Shared library: [libm.so.6]
 0x00000001 (NEEDED)                     Shared library: [libc.so.6]'
VERSIONS='00000000      DF *UND*	00000000  GLIBC_2.4   memcpy
00000000      DF *UND*	00000000  GLIBC_2.28  fcntl64
00000000      DF *UND*	00000000  GLIBCXX_3.4.21 _ZNSt7__cxx1112basic_stringIcSt11char_traitsIcESaIcEE9_M_createERjj'
SYMBOLS='001439f4 T CycloneRun
00012345 T DrZ80Run
00023456 T retro_run'

binutils() {
	fake arm-linux-gnueabihf-readelf <<FAKE
#!/bin/bash
case \$1 in
	-A) printf '%s\n' "$ATTRIBUTES" ;;
	-d) printf '%s\n' "$NEEDED" ;;
esac
FAKE
	fake arm-linux-gnueabihf-objdump <<FAKE
#!/bin/bash
printf '%s\n' "$VERSIONS"
FAKE
	fake arm-linux-gnueabihf-nm <<FAKE
#!/bin/bash
printf '%s\n' "$SYMBOLS"
FAKE
	touch core.so
}

check() {
	with_fakes "$CORES/check-core.sh" core.so "$@"
}

a_core_built_for_the_device_passes() {
	binutils
	check CycloneRun DrZ80Run || fail "refused a good Core"
}

refused() {
	if out=$(check "$@"); then
		fail "accepted: $out"
	fi
	echo "$out"
}

an_armv6_core_is_refused() {
	ATTRIBUTES='File Attributes
  Tag_CPU_name: "6"
  Tag_CPU_arch: v6
  Tag_FP_arch: VFPv3
  Tag_Advanced_SIMD_arch: NEONv1'
	binutils
	assert_contains "$(refused)" 'FAIL - CPU'
}

a_core_without_divide_or_vfpv4_is_refused() {
	ATTRIBUTES='File Attributes
  Tag_CPU_arch: v7
  Tag_FP_arch: VFPv3-D16
  Tag_Advanced_SIMD_arch: NEONv1'
	binutils
	assert_contains "$(refused)" 'FAIL - CPU'
}

a_core_needing_a_newer_glibc_is_refused() {
	VERSIONS="$VERSIONS
00000000      DF *UND*	00000000  GLIBC_2.29  exp"
	binutils
	assert_contains "$(refused)" 'FAIL - glibc'
}

a_core_needing_a_newer_libstdcxx_is_refused() {
	VERSIONS="$VERSIONS
00000000      DF *UND*	00000000  GLIBCXX_3.4.26 _ZNSt13runtime_errorC1EPKc"
	binutils
	assert_contains "$(refused)" 'FAIL - libstdc++ symbols'
}

glibc_2_28_and_glibcxx_3_4_25_are_enough() {
	VERSIONS="$VERSIONS
00000000      DF *UND*	00000000  GLIBCXX_3.4.25 x
00000000      DF *UND*	00000000  GLIBC_2.3.4 y"
	binutils
	check || fail "refused"
}

a_core_linked_to_the_shared_libstdcxx_is_refused() {
	NEEDED="$NEEDED
 0x00000001 (NEEDED)                     Shared library: [libstdc++.so.6]"
	binutils
	assert_contains "$(refused)" 'FAIL - libstdc++ linked statically'
}

a_core_missing_an_expected_unit_is_refused() {
	SYMBOLS='00012345 T DrZ80Run
         U CycloneRun'
	binutils
	out=$(refused CycloneRun DrZ80Run)
	assert_contains "$out" 'FAIL - unit CycloneRun'
	assert_contains "$out" 'ok - unit DrZ80Run'
}

# Built variants of one Core, as build-core.sh leaves them in build/out/<core>/.
built() {
	mkdir -p "core/$1"
	printf '%s' "$2" > "core/$1/x_libretro.so"
}

same_as() {
	cat "core/$1/same-as.txt" 2> /dev/null
}

two_variants_with_the_same_file_are_recorded_as_equivalent() {
	built B 'one build'
	built D 'another build'
	built F 'another build'
	out=$("$CORES/build-core.sh" --same core F) || fail "failed: $out"
	assert_eq 'D' "$(same_as F)"
	assert_eq 'F' "$(same_as D)"
	assert_eq '' "$(same_as B)"
	assert_eq 'note - same file as D' "$out"
}

a_rebuilt_variant_that_now_differs_is_no_longer_equivalent() {
	built D 'another build'
	built F 'another build'
	"$CORES/build-core.sh" --same core F > /dev/null
	built F 'aligned to 16'
	out=$("$CORES/build-core.sh" --same core F) || fail "failed: $out"
	assert_eq '' "$(same_as F)"
	assert_eq '' "$(same_as D)"
	assert_eq '' "$out"
}

# A pre-screen's results, as screen-core.sh writes them before its verdict.
HEADER='variant,exit,state_from_A,peak_rss_kb,wall_s,insns,frames_sha,audio_sha,checks'

verdict() {
	printf '%s\n' "$HEADER" "$@" > screen.csv
	"$CORES/screen-core.sh" --verdict screen.csv
}

verdict_of() {
	awk -F , -v v="$1" '$1 == v { print $NF }' <<< "$2"
}

a_variant_that_runs_like_the_shipped_file_passes() {
	out=$(verdict 'A,0,ok,50000,10,1000,f1,a1,ok' 'B,0,ok,52000,9,900,f2,a2,ok')
	assert_eq 'baseline' "$(verdict_of A "$out")"
	assert_eq 'pass' "$(verdict_of B "$out")"
}

a_crash_is_a_veto() {
	out=$(verdict 'A,0,ok,50000,10,1000,f1,a1,ok' 'B,139,ok,50000,9,900,f2,a2,ok')
	assert_eq 'veto: crashed (exit 139)' "$(verdict_of B "$out")"
}

a_refused_savestate_is_a_release_note_not_a_veto() {
	# Without --state the measured run went on from boot: it was screened.
	# With --state miniretro stops (255) and the scene was never run.
	out=$(verdict 'A,0,ok,50000,10,1000,f1,a1,ok' 'B,0,fail,50000,9,900,f2,a2,ok' 'C,255,fail,16000,1,100,-,a2,ok')
	assert_eq "pass; release note: refused A's savestate" "$(verdict_of B "$out")"
	assert_eq "not screened: refused A's savestate; screen it from its own" "$(verdict_of C "$out")"
}

a_veto_still_wins_over_a_refused_savestate() {
	out=$(verdict 'A,0,ok,50000,10,1000,f1,a1,ok' 'B,0,fail,50000,9,900,f2,a2,fail')
	assert_eq 'veto: failed check-core.sh' "$(verdict_of B "$out")"
}

much_more_memory_or_a_failed_check_is_a_veto() {
	# A's peak is 100 MB: the margin is its 10 %, 10 MB.
	out=$(verdict 'A,0,ok,100000,10,1000,f1,a1,ok' 'B,0,ok,110000,9,900,f2,a2,ok' \
		'C,0,ok,110001,9,900,f2,a2,ok' 'D,0,ok,90000,9,900,f2,a2,fail')
	assert_eq 'pass' "$(verdict_of B "$out")"
	assert_eq 'veto: peak memory 110001 kB against 100000 kB for A' "$(verdict_of C "$out")"
	assert_eq 'veto: failed check-core.sh' "$(verdict_of D "$out")"
}

a_small_core_gets_a_margin_of_8_mb() {
	out=$(verdict 'A,0,ok,40000,10,1000,f1,a1,ok' 'B,0,ok,48192,9,900,f2,a2,ok' 'C,0,ok,48193,9,900,f2,a2,ok')
	assert_eq 'pass' "$(verdict_of B "$out")"
	assert_eq 'veto: peak memory 48193 kB against 40000 kB for A' "$(verdict_of C "$out")"
}

# RetroArch's log of a game started from a savestate with -e1, as RetroArch
# 1.22.2 (tag v1.22.2, 69a4f0ea) writes it with -v. Each line is copied from
# the source, with its format filled in; every line starts with the tag that
# verbosity.c:278 prints (`fprintf(fp, "%s %s", tag_v, buffer)`) and the
# messages are intl/msg_hash_us.h's.
STATE=/mnt/SDCARD/cores-bench/run/states/vr.state1

# command.c:1455-1463: command_event_load_entry_state() queues the load
# (content_load_state(), which returns true once it has pushed the task,
# tasks/task_save.c:1595-1597), then logs these two lines: "succeeded" says
# only that the load was queued.
queued() {
	echo "[INFO] [State] Found entry state in \"$STATE\"."
	echo "[INFO] [State] Loading entry state from \"$STATE\" succeeded."
}

# tasks/task_save.c:1000-1004: content_load_state_cb(), when the queued task
# runs, before the Core reads the state.
read_by_the_task() {
	echo "[INFO] [State] Loading state \"$STATE\", 1069476 bytes."
}

# tasks/task_save.c:1083 and 1106-1117: content_deserialize_state() failed,
# the Core refused the state.
refused_by_the_core() {
	echo "[ERROR] [State] Failed to load state from \"$STATE\"."
}

state_of() {
	sh "$CORES/device-bench.sh" --state log
}

a_savestate_read_without_an_error_counts_as_loaded() {
	{ queued; read_by_the_task; } > log
	assert_eq loaded "$(state_of)"
}

a_savestate_queued_and_then_refused_counts_as_failed() {
	{ queued; read_by_the_task; refused_by_the_core; } > log
	assert_eq failed "$(state_of)"
}

a_savestate_queued_and_never_read_counts_as_failed() {
	# RetroArch exited (--max-frames) before the task ran.
	queued > log
	assert_eq failed "$(state_of)"
}

# A device session: results.csv as device-bench.sh writes it.
session() {
	echo 'run,round,variant,game,exit,wall_cs,cpu_ticks,peak_kb,mhz,shot,state' > results.csv
	printf '%s\n' "$@" >> results.csv
	"$CORES/bench-report.sh" results.csv
}

row_of() {
	awk -F , -v v="$1" -v g="$2" '$1 == v && $2 == g' <<< "$3"
}

the_report_leaves_out_the_first_round_and_takes_the_median() {
	out=$(session \
		1,1,A,vr,0,9000,9000,30000,1200,s 2,1,B,vr,0,1,1,30000,1200,s \
		3,2,A,vr,0,1000,1000,30000,1200,s 4,2,B,vr,0,800,800,30000,1200,s \
		5,3,A,vr,0,1000,1100,30000,1200,s 6,3,B,vr,0,800,850,31000,1200,s \
		7,4,A,vr,0,1000,1200,30000,1200,s 8,4,B,vr,0,800,900,30000,1200,s)
	assert_eq 'A,vr,3,1100,1000,30000,0.0,0,1200' "$(row_of A vr "$out")"
	assert_eq 'B,vr,3,850,800,31000,-22.7,0,1200' "$(row_of B vr "$out")"
}

a_run_that_crashed_or_refused_its_savestate_counts_as_failed() {
	out=$(session \
		1,2,A,vr,0,1000,1000,30000,1200,s,loaded \
		2,2,B,vr,0,800,800,30000,1200,s,failed \
		3,3,B,vr,139,800,800,30000,1200,s,loaded)
	assert_eq 'B,vr,2,800,800,30000,-20.0,2,1200' "$(row_of B vr "$out")"
}

a_crash_or_a_hang_is_named_before_the_savestate_it_could_not_reach() {
	# Without --state the savestate test is a second run, which crashes or
	# hangs too: the verdict names the crash, not the savestate.
	out=$(verdict 'A,0,ok,50000,10,1000,f1,a1,ok' 'X,139,fail,50000,9,900,f2,a2,ok' 'Y,124,fail,0,0,?,-,-,ok')
	assert_eq 'veto: crashed (exit 139)' "$(verdict_of X "$out")"
	assert_eq 'veto: hung (stopped by SCREEN_TIMEOUT)' "$(verdict_of Y "$out")"
}

no_variant_is_judged_when_a_itself_fails() {
	out=$(verdict 'A,255,fail,21320,1,100,f1,a1,-' 'B,255,fail,21320,1,100,f2,a2,ok')
	assert_eq "baseline failed: refused the savestate" "$(verdict_of A "$out")"
	assert_eq 'no verdict: A failed' "$(verdict_of B "$out")"
}

it "puts the forced flags last, after the Makefile's -O" forced_flags_come_after_the_makefiles_own
it "removes a flag written !-x from the line" a_flag_marked_with_a_bang_is_removed_from_the_line
it "logs each compile line as run, and no query of the compiler" the_real_line_is_logged_and_a_query_is_not
it "passes a Core built for the device's CPU and libraries" a_core_built_for_the_device_passes
it "refuses a Core built for ARMv6" an_armv6_core_is_refused
it "refuses an ARMv7 Core without divide, VFPv4 or NEON" a_core_without_divide_or_vfpv4_is_refused
it "refuses a Core that needs glibc 2.29 or later" a_core_needing_a_newer_glibc_is_refused
it "refuses a Core that needs GLIBCXX_3.4.26 or later" a_core_needing_a_newer_libstdcxx_is_refused
it "accepts the device's glibc 2.28 and GLIBCXX_3.4.25" glibc_2_28_and_glibcxx_3_4_25_are_enough
it "refuses a Core that needs the device's libstdc++.so" a_core_linked_to_the_shared_libstdcxx_is_refused
it "refuses a Core without a unit it should carry" a_core_missing_an_expected_unit_is_refused
it "records two variants that built the same file as equivalent, without failing" two_variants_with_the_same_file_are_recorded_as_equivalent
it "forgets an equivalence once a rebuilt variant differs" a_rebuilt_variant_that_now_differs_is_no_longer_equivalent
it "passes a variant that runs, loads A's savestate and stays near A's memory" a_variant_that_runs_like_the_shipped_file_passes
it "vetoes a variant that crashes" a_crash_is_a_veto
it "notes a refused savestate of A for the release notes, without a veto" a_refused_savestate_is_a_release_note_not_a_veto
it "vetoes a variant that fails another check even when it refused A's savestate" a_veto_still_wins_over_a_refused_savestate
it "vetoes much more memory than A, or a failed check" much_more_memory_or_a_failed_check_is_a_veto
it "allows at least 8 MB more than A" a_small_core_gets_a_margin_of_8_mb
it "counts a savestate read by RetroArch without an error as loaded" a_savestate_read_without_an_error_counts_as_loaded
it "counts a savestate queued and then refused by the Core as failed" a_savestate_queued_and_then_refused_counts_as_failed
it "counts a savestate queued and never read as failed" a_savestate_queued_and_never_read_counts_as_failed
it "reports the median CPU time of rounds 2 on, against A's" the_report_leaves_out_the_first_round_and_takes_the_median
it "counts a run that crashed or refused its savestate as failed" a_run_that_crashed_or_refused_its_savestate_counts_as_failed
it "names a crash or a hang, not the savestate it then could not load" a_crash_or_a_hang_is_named_before_the_savestate_it_could_not_reach
it "judges no variant when A itself fails" no_variant_is_judged_when_a_itself_fails

finish
