#!/bin/bash
# Regression checks for one lab, run in the CEP container from the lab's
# directory:   ./cep.sh check tp3 [group...]   (in the container: ../checks/run.sh [group...])
#
# verif_etud.sh runs each exercise once, on one fixed input. These checks go
# after what that misses (see bugbuster.md for the bugs behind each one):
#   abi    tp1-tp4: every call between C and assembly goes through a wrapper
#          (ld --wrap) that loads known values into s0-s11, checks them and
#          sp after the call, and scrambles t0-t6/a2-a7 on return. The output
#          must match the unwrapped program's.
#   sort   tp3, tp4: the sorts against qsort, on edge cases and 300 random
#          arrays.
#   edge   tp2, tp3: val_binaire with bytes >= 0x80, decoupe_liste with
#          negative values, against their C versions.
#   perf   tp4: comparer_nains with enough RAM, under -icount (virtual time
#          follows the instruction count), so the "optimised" sorts can be
#          compared.
#   isr    tp5: each button handler is entered the way a trap enters it,
#          once for each button combination (REG_PINS_ADDR moved to a RAM
#          word); every register must be unchanged after mret.
#   btn    tp5: the programs run with button presses sent through the QEMU
#          monitor; QEMU's device-access trace shows the PLIC claim/complete
#          and the LED values.
#   reveil tp5: reveil() against a fake timer, driven by gdb watchpoints,
#          whose low word wraps between two of its reads.
#   build  tp5: `make timer` alone, on a clean tree.
# Nothing is written into the lab directory except the normal make outputs.

set -u
CHECKS=$(cd "$(dirname "$0")" && pwd)
LAB=$(basename "$PWD")
if [ ! -f Makefile ] || [ ! -f ../common/rules.mk ]; then
   echo "usage: run from a lab directory (tp1 ... tp5): ../checks/run.sh" >&2
   exit 2
fi
RVDIR=${RVDIR:-/matieres/3MMCEP/riscv32}
export RVDIR
TOOL=$RVDIR/bin/riscv32-unknown-elf
QEMU="$RVDIR/bin/qemu-system-riscv32 -machine cep -nographic -bios none"
FAULTS='(access fault)|(^Illegal instruction)'
B=$(mktemp -d)
trap 'kill $(jobs -p) 2> /dev/null; rm -rf "$B"' EXIT

RED='\033[0;31m'; GREEN='\033[0;32m'; NC='\033[0m'
npass=0; nfail=0
pass() { printf "${GREEN}PASS${NC} %s\n" "$*"; npass=$((npass + 1)); }
fail() { printf "${RED}FAIL${NC} %s\n" "$*"; nfail=$((nfail + 1)); }
indent() { sed 's/^/       /'; }

# The x86-64 toolchain can crash at random under emulation (Apple Silicon
# without Rosetta): retry a build step before calling it a failure.
retry() {
   local i
   for i in 1 2 3; do
      "$@" > "$B/last.log" 2>&1 && return 0
   done
   return 1
}
build_failed() { fail "$1: build failed"; tail -5 "$B/last.log" | indent; }

mkvar() { make -s --no-print-directory -f Makefile -f "$CHECKS/vars.mk" "print-$1"; }
CC=$(mkvar CC); CFLAGS=$(mkvar CFLAGS); ASFLAGS=$(mkvar ASFLAGS)
LDFLAGS=$(mkvar LDFLAGS); BINS=$(mkvar BINS)

# Object files a binary is linked from, as the lab's Makefile says.
prereqs() {
   make -pnq -- "$1" 2> /dev/null |
      awk -v t="$1:" '$1 == t && $3 !~ /^[:+?]?=$/ { for (i = 2; i <= NF; i++) { if ($i == "|") break; if (!seen[$i]++) print $i }; exit }'
}

# run NAME KERNEL [QEMU OPTIONS] -> $B/NAME.out, $B/NAME.err, exit status in rc
run() {
   local name=$1 kernel=$2
   shift 2
   timeout 60 $QEMU "$@" -kernel "$kernel" > "$B/$name.out" 2> "$B/$name.err" < /dev/null
   rc=$?
}
faulted() { grep -aEq "$FAULTS" "$B/$1.err"; }

# ---------------------------------------------------------------- abi
abi_check() {
   local bin=$1 o syms f n
   local objs=() asm=() wraps=()
   retry make -s "$bin" || { build_failed "abi $bin"; return; }
   for o in $(prereqs "$bin"); do
      objs+=("$o")
      [ -f "${o%.o}.s" ] && asm+=("$o")
   done
   [ ${#asm[@]} -gt 0 ] || { echo "     - abi $bin: no assembly in it"; return; }
   # functions the assembly defines or calls that are code in the program
   syms=$({ $TOOL-nm -g --defined-only "${asm[@]}" | awk '$2 == "T" { print $3 }'
            $TOOL-nm -u "${asm[@]}" | awk '{ print $NF }'; } | sort -u |
          grep -Fx -f <($TOOL-nm "$bin" | awk '$2 ~ /^[Tt]$/ { print $3 }'))
   {
      echo ".include \"$CHECKS/abi_wrap.inc\""
      for f in $syms; do echo "ABIWRAP $f"; done
   } > "$B/abiw_$bin.s"
   for f in $syms; do wraps+=("-Wl,--wrap=$f"); done
   retry $CC $ASFLAGS -o "$B/abiw_$bin.o" "$B/abiw_$bin.s" || { build_failed "abi $bin"; return; }
   retry $CC $CFLAGS -c -o "$B/abi_report.o" "$CHECKS/abi_report.c" || { build_failed "abi $bin"; return; }
   retry $CC $LDFLAGS "${objs[@]}" "$B/abiw_$bin.o" "$B/abi_report.o" "${wraps[@]}" -o "$B/$bin.abi" ||
      { build_failed "abi $bin"; return; }
   run "$bin.plain" "$bin"
   run "$bin.abi" "$B/$bin.abi"
   n=$(echo $syms | wc -w)
   if grep -aq '^\[ABI\]' "$B/$bin.abi.out"; then
      fail "abi $bin: a callee-saved register is not given back"
      grep -a '^\[ABI\]' "$B/$bin.abi.out" | sort -u | indent
   elif [ $rc -eq 124 ]; then
      fail "abi $bin: timed out"
   elif faulted "$bin.abi"; then
      fail "abi $bin: crashed"
      grep -aE "$FAULTS" "$B/$bin.abi.err" | head -3 | indent
   elif ! cmp -s "$B/$bin.plain.out" "$B/$bin.abi.out"; then
      fail "abi $bin: output changes when t0-t6/a2-a7 are scrambled across calls"
      diff "$B/$bin.plain.out" "$B/$bin.abi.out" | head -6 | indent
   else
      pass "abi $bin ($n function(s) wrapped)"
   fi
}

# ---------------------------------------------------------------- sort
sort_check() {
   local fn=$1 obj=$2
   retry make -s "$obj" || { build_failed "sort $fn"; return; }
   retry $CC $CFLAGS -DSORT="$fn" -c -o "$B/sort_$fn.o" "$CHECKS/sorts.c" || { build_failed "sort $fn"; return; }
   retry $CC $LDFLAGS "$B/sort_$fn.o" "$obj" -o "$B/sort_$fn" || { build_failed "sort $fn"; return; }
   run "sort_$fn" "$B/sort_$fn"
   if [ $rc -eq 124 ]; then
      fail "sort $fn: no result after 60 s, in group '$(grep -a '^group ' "$B/sort_$fn.out" | tail -1 | cut -c7-)'"
   elif faulted "sort_$fn"; then
      fail "sort $fn: crashed"
      grep -aE "$FAULTS" "$B/sort_$fn.err" | head -3 | indent
   elif ! grep -aq '^ALL OK' "$B/sort_$fn.out"; then
      fail "sort $fn: wrong result"
   else
      pass "sort $fn"
   fi
   grep -av '^group \|^checking \|^ALL OK\|^SOME FAILED' "$B/sort_$fn.out" | indent
}

# ---------------------------------------------------------------- edge
# edge_check FN OBJ: checks/edge_FN.c compares FN with its C version on
# inputs the lab's test never uses.
edge_check() {
   local fn=$1 obj=$2
   retry make -s "$obj" || { build_failed "edge $fn"; return; }
   retry $CC $CFLAGS -c -o "$B/edge_$fn.o" "$CHECKS/edge_$fn.c" || { build_failed "edge $fn"; return; }
   retry $CC $LDFLAGS "$B/edge_$fn.o" "$obj" -o "$B/edge_$fn" || { build_failed "edge $fn"; return; }
   run "edge_$fn" "$B/edge_$fn"
   if grep -aq '^ALL OK' "$B/edge_$fn.out"; then
      pass "edge $fn: same results as the C version ($(grep -a 'wrong$' "$B/edge_$fn.out"))"
   elif [ $rc -eq 124 ]; then
      fail "edge $fn: no result after 60 s"
   else
      fail "edge $fn: $(grep -a 'wrong$' "$B/edge_$fn.out")"
      grep -aEv '^(ALL OK|SOME FAILED|.*wrong)$' "$B/edge_$fn.out" | head -8 | indent
      grep -aE "$FAULTS" "$B/edge_$fn.err" | head -2 | indent
   fi
}

# ---------------------------------------------------------------- perf
perf_check() {
   local t
   retry make -s comparer_nains || { build_failed "perf comparer_nains"; return; }
   # 1 MiB of RAM (the 80 KB of arrays do not fit the default 32 KB);
   # -icount shift=0: one instruction per virtual nanosecond. comparer_nains
   # prints ticks of the 10 MHz timer (it calls them "nsec"), so one tick is
   # 100 instructions; the counts repeat to within a tick from run to run.
   timeout 600 $QEMU -m 1M -icount shift=0 -kernel comparer_nains > "$B/perf.out" 2> "$B/perf.err" < /dev/null
   rc=$?
   t=$(grep -a 'nsec' "$B/perf.out" | sed 's/.*: *//; s/ nsec\.//')
   set -- $t
   if [ $rc -ne 0 ] || faulted perf; then
      fail "perf comparer_nains: exit status $rc"
      tail -3 "$B/perf.out" | indent
   elif [ $# -ne 4 ] || ! [[ "$1$2$3$4" =~ ^[0-9]+$ ]]; then
      fail "perf comparer_nains: the timings are not numbers"
      grep -a nsec "$B/perf.out" | indent
   elif [ "$4" -ge "$3" ]; then
      fail "perf comparer_nains: super-optimised ($4) is not faster than optimised ($3)"
   else
      pass "perf comparer_nains: nain $2, opt $3, superopt $4 timer ticks (100 instructions each)"
   fi
}

# ---------------------------------------------------------------- isr
isr_check() {
   local h=$1 d=$B/isr_$1
   mkdir -p "$d"
   # The handler reads the buttons from a RAM word (0x90000, above all that
   # cep.ld places, hence -m 1M) that isr_main.c sets before each probe, so
   # every path through the handler runs.
   cp "fct_$h.s" "$d/fct.s"
   cat > "$d/cep_platform.h" << HDR
#include "$PWD/cep_platform.h"
#undef REG_PINS_ADDR
#define REG_PINS_ADDR 0x90000
HDR
   retry make -s crt.o || { build_failed "isr $h"; return; }
   retry $CC $ASFLAGS -o "$d/fct.o" "$d/fct.s" || { build_failed "isr $h"; return; }
   retry $CC $CFLAGS -c -o "$d/isr_main.o" "$CHECKS/isr_main.c" || { build_failed "isr $h"; return; }
   retry $CC $ASFLAGS -o "$d/isr_probe.o" "$CHECKS/isr_probe.s" || { build_failed "isr $h"; return; }
   retry $CC $LDFLAGS "$d/isr_main.o" "$d/isr_probe.o" "$d/fct.o" -o "$d/isr" || { build_failed "isr $h"; return; }
   run "isr_$h" "$d/isr" -m 1M
   if grep -aq '^ISR preserved all registers' "$B/isr_$h.out"; then
      pass "isr $h: every register comes back after mret, for each button combination"
   else
      fail "isr $h: the handler changes registers it does not save"
      cat "$B/isr_$h.out" "$B/isr_$h.err" | head -6 | indent
   fi
}

# ---------------------------------------------------------------- btn
# keys NAME KERNEL SYNC "T:KEY ..." END starts KERNEL, waits for a line
# matching SYNC in its output (QEMU's start-up time varies a lot under
# emulation), presses KEY T seconds after that line, and stops the program
# END seconds after it. On the board model, right/left/up/down are push
# buttons 0/1/2/3 (bits 16-19 of the pins register).
sleep_until() { sleep "$(awk -v s="$1" -v t="$2" -v n="$(date +%s.%N)" 'BEGIN { d = s + t - n; print (d > 0 ? d : 0) }')"; }
keys() {
   local name=$1 kernel=$2 sync=$3 events=$4 end=$5 port=$((20000 + RANDOM % 20000)) t0 ev i pid
   $QEMU -kernel "$kernel" -monitor tcp:127.0.0.1:$port,server,nowait \
      -trace 'memory_region_ops_*' -trace riscv_trap > "$B/$name.out" 2> "$B/$name.trace" < /dev/null &
   pid=$!
   for i in $(seq 200); do
      grep -aq "$sync" "$B/$name.out" && break
      kill -0 $pid 2> /dev/null || break
      sleep 0.1
   done
   t0=$(date +%s.%N)
   if ! grep -aq "$sync" "$B/$name.out"; then
      kill $pid 2> /dev/null; wait $pid 2> /dev/null
      echo "no '$sync' from $kernel after 20 s" | indent
      return 1
   fi
   exec 3<> /dev/tcp/127.0.0.1/$port
   for ev in $events; do
      sleep_until "$t0" "${ev%%:*}"
      printf 'sendkey %s 100\n' "${ev#*:}" >&3
   done
   sleep_until "$t0" "$end"
   exec 3>&-
   kill $pid 2> /dev/null
   wait $pid 2> /dev/null
   return 0
}
# Claim register accesses: "R W B" = claim reads, complete writes, and
# completes that do not write back the value the last claim returned.
# (In QEMU 7.0 the PLIC's pending bit follows the button line: a handler that
# reads the buttons before claiming gets 0 from the claim. Both orders are
# accepted; the complete must echo what the claim gave.)
plic_acks() {
   awk '/addr 0xc200004 value/ {
           v = $0; sub(/.* value /, "", v); sub(/ .*/, "", v)
           if ($0 ~ /memory_region_ops_read/) { r++; last = v } else { w++; if (v != last) b++ }
        }
        END { printf "%d %d %d", r, w, b }' "$B/$1.trace"
}
# external interrupts taken (mcause 11)
ext_traps() { grep -c "riscv_trap .*cause:11," "$B/$1.trace"; }
# LED values written, consecutive repeats removed
leds() {
   grep -o "memory_region_ops_write .* addr 0x30000000 value 0x[0-9a-f]*" "$B/$1.trace" |
      awk '{ v = strtonum($NF) % 256; if (NR == 1 || v != last) printf "%d ", v; last = v }'
}
# timer output as a token list: a number per "timer" line, B per "btns" line
ticks() {
   grep -a 'Appel n' "$B/$1.out" | awk '/btns/ { printf "B "; next } { printf "%s ", $NF }'
}
# NAME PRESSES: one external interrupt per press, each claimed and completed
acked() {
   local x ok=0
   set -- "$1" "$2" $(plic_acks "$1")
   x=$(ext_traps "$1")
   if [ "$x" -gt $(($2 * 2)) ]; then
      echo "interrupt storm: $x external interrupts for $2 button press(es)" | indent
      ok=1
   fi
   if [ "$3" -lt "$2" ] || [ "$4" -lt "$2" ]; then
      echo "PLIC: $3 claim(s) and $4 complete(s) for $2 button press(es)" | indent
      ok=1
   fi
   if [ "$5" -ne 0 ]; then
      echo "PLIC: $5 complete(s) write a value other than the one the claim returned" | indent
      ok=1
   fi
   return $ok
}

btn_it() {
   local got
   retry make -s it || { build_failed "btn it"; return; }
   keys it it "Début de l'attente" "0.5:right 1.5:left 2.5:up" 3.5 || { fail "btn it: did not start"; return; }
   got=$(leds it)
   if acked it 3 && [ "$(echo $got | wc -w)" -eq 3 ] && [ "${got%% *}" = "$(echo $got | cut -d' ' -f3)" ] &&
         ! grep -aq alteree "$B/it.out"; then
      pass "btn it: each press toggles the LEDs ($got) and is claimed/completed at the PLIC"
   else
      fail "btn it: LED values '$got' for 3 presses"
   fi
}

btn_it_incr_decr() {
   local got
   retry make -s it_incr_decr || { build_failed "btn it_incr_decr"; return; }
   keys it_incr_decr it_incr_decr "Début de l'attente" "0.5:right 1.5:right 2.5:left 3.5:up" 4.5 ||
      { fail "btn it_incr_decr: did not start"; return; }
   got=$(leds it_incr_decr)
   if acked it_incr_decr 4 && [ "$got" = "1 2 1 " ] && ! grep -aq alteree "$B/it_incr_decr.out"; then
      pass "btn it_incr_decr: BTN0 +1, BTN0 +1, BTN1 -1, BTN2 no change -> LEDs 1 2 1"
   else
      fail "btn it_incr_decr: LEDs '$got', expected '1 2 1 ' (BTN0 +1, BTN0 +1, BTN1 -1, BTN2 no change)"
   fi
}

btn_timer() {
   local t last
   retry make -s crt.o timer || { build_failed "btn timer"; return; }
   keys timer timer "Appel n° 0" "1.5:up" 4.5 || { fail "btn timer: no tick"; return; }
   t=$(ticks timer); last=$(echo $t | awk '{ print $NF }')
   if acked timer 1 && [ "${last:-0}" -ge 3 ]; then
      pass "btn timer: a button press is acknowledged and the ticks go on ($t)"
   else
      fail "btn timer: ticks '$t'"
   fi
}

# timer_raz: any button sets the counter back to 0
btn_timer_raz() {
   local t
   retry make -s crt.o timer_raz || { build_failed "btn timer_raz"; return; }
   keys timer_raz timer_raz "Appel n° 0" "2.5:up" 5.5 || { fail "btn timer_raz: no tick"; return; }
   t=$(ticks timer_raz)
   if acked timer_raz 1 && [[ "$t" =~ ^0\ 1\ ([0-9]+\ )*B\ 0\ 1\  ]]; then
      pass "btn timer_raz: the press resets the counter ($t)"
   else
      fail "btn timer_raz: '$t', expected 0 1 ... B 0 1 ..."
   fi
}

# timer_raz_btn0: only BTN0 resets
btn_timer_raz_btn0() {
   local t
   retry make -s crt.o timer_raz_btn0 || { build_failed "btn timer_raz_btn0"; return; }
   keys timer_raz_btn0 timer_raz_btn0 "Appel n° 0" "1.5:left 3.5:right" 6 ||
      { fail "btn timer_raz_btn0: no tick"; return; }
   t=$(ticks timer_raz_btn0)
   if acked timer_raz_btn0 2 && echo "$t" | awk '
         { n = split($0, a, " "); seg = 0; prev = -1; ok = 1; seen = 0
           for (i = 1; i <= n; i++) {
              if (a[i] == "B") { seg++; continue }
              v = a[i] + 0
              if (seg < 2) { if (v != prev + 1) ok = 0 }
              else if (!seen) { if (v != 0) ok = 0; seen = 1 }
              else if (v != prev + 1) ok = 0
              prev = v
           }
           exit !(ok && seg == 2 && seen) }'; then
      pass "btn timer_raz_btn0: BTN1 leaves the counter alone, BTN0 resets it ($t)"
   else
      fail "btn timer_raz_btn0: '$t', expected counting through B (BTN1), then 0 after B (BTN0)"
   fi
}

# timer_papl: BTN2 counts down, BTN3 stops, BTN0 resets, BTN1 counts up
btn_timer_papl() {
   local t
   retry make -s crt.o timer_papl || { build_failed "btn timer_papl"; return; }
   keys timer_papl timer_papl "Appel n° 0" "3.5:up 6.5:down 9.5:right 12.5:left" 15 ||
      { fail "btn timer_papl: no tick"; return; }
   t=$(ticks timer_papl)
   if acked timer_papl 4 && echo "$t" | awk '
         { n = split($0, a, " "); seg = 0; k = 0; ok = 1
           step[0] = 1; step[1] = -1; step[2] = 0; step[3] = 0; step[4] = 1
           for (i = 1; i <= n; i++) {
              if (a[i] == "B") { seg++; k = 0; continue }
              v = a[i] + 0; k++
              if (seg == 3 && v != 0) ok = 0
              if (seg == 4 && k == 1 && v != 0) ok = 0
              if (k > 1 && v != prev + step[seg]) ok = 0
              cnt[seg]++; prev = v
           }
           for (s = 1; s <= 4; s++) if (cnt[s] < 2) ok = 0
           exit !(ok && seg == 4) }'; then
      pass "btn timer_papl: down, stop, reset, up ($t)"
   else
      fail "btn timer_papl: '$t', expected counting up, B down, B constant, B 0 0, B up"
   fi
}

# ---------------------------------------------------------------- reveil
# reveil_run DIR: QEMU waits for gdb (-s -S); reveil.gdb drives the fake timer
reveil_run() {
   local d=$1 qpid i
   $QEMU -m 1M -s -S -kernel "$d/test" > "$d/out" 2> "$d/err" < /dev/null &
   qpid=$!
   for i in $(seq 100); do                      # wait for the gdb port to listen
      grep -q ':04D2 00000000:0000 0A' /proc/net/tcp && break
      sleep 0.1
   done
   timeout 120 $TOOL-gdb -batch -x "$CHECKS/reveil.gdb" "$d/test" > "$d/gdb.log" 2>&1
   kill $qpid 2> /dev/null
   wait $qpid 2> /dev/null
   grep -aqE '^(ALL OK|SOME FAILED)' "$d/out"
}

reveil_check() {
   local v=$1 d=$B/reveil_$1 i
   mkdir -p "$d"
   cp "fct_$v.s" "$d/fct.s"
   cat > "$d/cep_platform.h" << HDR
#include "$PWD/cep_platform.h"
#undef CLINT_TIMER_CMP
#undef CLINT_TIMER_CMP_LO
#undef CLINT_TIMER_CMP_HI
#undef CLINT_TIMER
#undef CLINT_TIMER_LOW
#undef CLINT_TIMER_HI
#define CLINT_TIMER_CMP    0x84000
#define CLINT_TIMER_CMP_LO 0x84000
#define CLINT_TIMER_CMP_HI 0x84004
#define CLINT_TIMER        0x8bff8
#define CLINT_TIMER_LOW    0x8bff8
#define CLINT_TIMER_HI     0x8bffc
HDR
   ln -sf "$PWD/cep.ld" "$d/cep.ld"            # linked in $d: the library crt.o, no interrupts
   retry $CC $ASFLAGS -o "$d/fct.o" "$d/fct.s" || { build_failed "reveil $v"; return; }
   retry $CC $CFLAGS -c -o "$d/test.o" "$CHECKS/reveil_test.c" || { build_failed "reveil $v"; return; }
   retry bash -c "cd '$d' && $CC $LDFLAGS test.o fct.o -o test" || { build_failed "reveil $v"; return; }
   for i in 1 2 3; do reveil_run "$d" && break; done
   if grep -aq '^ALL OK' "$d/out"; then
      pass "reveil $v: right deadline even when the timer's low word wraps between two reads"
   elif grep -aq '^SOME FAILED' "$d/out"; then
      fail "reveil $v"
      grep -a '^FAIL' "$d/out" | indent
   else
      fail "reveil $v: the gdb-driven test did not finish"
      cat "$d/out" "$d/gdb.log" | tail -4 | indent
   fi
}

# ---------------------------------------------------------------- build
clean_build_check() {
   make -s clean > /dev/null 2>&1
   retry make -s timer || { build_failed "build timer"; return; }
   timeout 4 $QEMU -kernel timer > "$B/timer_clean.out" 2> "$B/timer_clean.err" < /dev/null
   if grep -aq 'Appel n° 0' "$B/timer_clean.out" && ! faulted timer_clean; then
      pass "build: 'make timer' on a clean tree gives a timer that ticks"
   else
      fail "build: 'make timer' on a clean tree gives a timer that does not tick"
      cat "$B/timer_clean.out" "$B/timer_clean.err" | head -4 | indent
   fi
}

abi_all() {
   local bin
   for bin in $BINS; do
      [ "$bin" = comparer_nains ] && continue          # checked by perf
      abi_check "$bin"
   done
}

# Optional arguments name the groups to run (abi sort edge perf isr btn reveil build).
ONLY=" $* "
want() { [ "$ONLY" = "  " ] || [[ "$ONLY" == *" $1 "* ]]; }

echo "Checks for $LAB"
case $LAB in
   tp1)
      want abi && abi_all
      ;;
   tp2)
      want abi && abi_all
      want edge && edge_check val_binaire fct_val_binaire.o
      ;;
   tp3)
      want abi && abi_all
      want sort && sort_check tri_min fct_tri_min.o
      want edge && edge_check decoupe_liste fct_decoupe_liste.o
      ;;
   tp4)
      want abi && abi_all
      if want sort; then
         for f in tri_nain tri_nain_opt tri_nain_superopt; do sort_check $f fct_$f.o; done
      fi
      want perf && perf_check
      ;;
   tp5)
      if want isr; then
         for h in it it_incr_decr; do isr_check $h; done
      fi
      if want btn; then
         btn_it
         btn_it_incr_decr
         btn_timer
         btn_timer_raz
         btn_timer_raz_btn0
         btn_timer_papl
      fi
      if want reveil; then
         for v in timer timer_raz timer_raz_btn0 timer_papl; do reveil_check $v; done
      fi
      want build && clean_build_check
      ;;
   *)
      echo "nothing to check in $LAB"
      ;;
esac
echo "$LAB: $npass passed, $nfail failed"
[ $nfail -eq 0 ]
