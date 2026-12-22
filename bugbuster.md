# bugbuster.md

The bugs found in these labs, why the graded tests (`verif_etud.sh`) let them
through, and the rule behind each fix.

Bugs 1 to 8, 10 and 11 were caught by a check in `checks/run.sh`. The check was
written before the fix: it failed on the old code and passed on the fixed code.
Bug 9 turned up when `comparer_nains` was run by hand. Bugs 12 to 15 were found
in review. Of those, only 12 is fixed: 13 to 15 are still in the code, and each
entry says why. Every message quoted below is real output.

Each entry has the same parts: **symptom**, **root cause** (the code as it
was), **rule**, **why the tests missed it**, **fix**, **replay** and
**takeaway**.

| # | Bug | Where | The lesson |
|---|-----|-------|------------|
| 1 | [A live register reused as a temporary](#1-a-live-register-reused-as-a-temporary) | tp3 `tri_min` | One register, one value at a time |
| 2 | [s-registers written but not saved](#2-s-registers-written-but-not-saved) | tp4 `tri_nain_superopt` | s0-s11 belong to the caller |
| 3 | [A t-register kept across a call](#3-a-t-register-kept-across-a-call) | tp3 `palin` | After a call, t0-t6 and a0-a7 are garbage |
| 4 | [An interrupt handler that saves too little](#4-an-interrupt-handler-that-saves-too-little) | tp5 `it_incr_decr` | A handler saves everything it writes |
| 5 | [Reading the switches instead of the buttons](#5-reading-the-switches-instead-of-the-buttons) | tp5 `it_incr_decr` | Check the device's register layout |
| 6 | [Interrupts never acknowledged at the PLIC](#6-interrupts-never-acknowledged-at-the-plic) | tp5 `it`, `it_incr_decr`, `timer` | Claim, handle, complete |
| 7 | [A torn 64-bit timer read](#7-a-torn-64-bit-timer-read) | tp5 `reveil` | Read hi, lo, hi again |
| 8 | [The wrong `crt.o`, picked silently by the linker](#8-the-wrong-crto-picked-silently-by-the-linker) | tp5 `Makefile` | Files the linker script pulls in are dependencies too |
| 9 | [32 KB of RAM for a 512 KB program](#9-32-kb-of-ram-for-a-512-kb-program) | QEMU, tp4 `comparer_nains` | The emulator must provide the memory the linker script assumes |
| 10 | [Signed instructions on unsigned data](#10-signed-instructions-on-unsigned-data) | tp2 `val_binaire`, tp1/tp2 branches | Loads, branches and results follow the C type |
| 11 | [C's `%` on negative numbers](#11-cs--on-negative-numbers) | tp3 `decoupe_liste` | Translate what the C does, not what it seems to mean |
| 12 | [A check that never ran the code it checked](#12-a-check-that-never-ran-the-code-it-checked) | `checks/run.sh`, isr | Plant a bug, and see the check fail |
| 13 | [A stack pointer that is not a multiple of 16](#13-a-stack-pointer-that-is-not-a-multiple-of-16) | tp5 `timer`, six others | Round frames up to a multiple of 16 |
| 14 | [An unsigned length minus one](#14-an-unsigned-length-minus-one) | tp3 `palin` | Unsigned 0 - 1 is 2^32 - 1 |
| 15 | [An assignment where a comparison was meant](#15-an-assignment-where-a-comparison-was-meant) | `common/ordre_etiquettes.awk` | Test the checker too |

After the entries: [smaller things](#smaller-things-found-on-the-way), the
[debugging toolkit](#debugging-toolkit) and a [pre-submit checklist](#pre-submit-checklist).

## How to replay a bug

Each fix is its own commit, so you can see a bug again:

1. put the file back as it was just before its fix;
2. run the check, which fails;
3. restore the fixed file.

These commands overwrite the file. Commit or stash your own changes to it
first: the first command must print nothing.

```bash
git status --short tp3/fct_tri_min.s                                   # nothing: no local changes
c=$(git log -1 --format=%h --grep='^tp3 tri_min: keep taille-1')       # the commit that fixed it
git restore --source="${c:?no commit matches}^" -- tp3/fct_tri_min.s   # the file as it was before
./cep.sh check tp3 sort                                                # the check fails
git restore -- tp3/fct_tri_min.s                                       # back to the fixed version
```

If no commit matches the pattern, the third command stops with
`c: no commit matches` and changes nothing.

Each entry's **Replay** line gives the three things to change in these
commands:

- the start of the commit's subject (for `--grep`);
- the file;
- the check to run.

Entries 12 to 15 give their own commands.

---

## 1. A live register reused as a temporary

**Symptom.** `tri_min` sorted `2 3 1` into `1 3 2`. The sort check found these
failures:

- 8 of its 18 edge cases wrong;
- 68 of 200 random arrays wrong. These come from `tri_min.c`'s own generator,
  with seeds 1 to 200.
- On random sizes from 1 to 64, no result within the check's 60 s.

**Root cause.** `t4` holds the outer loop's bound, `taille - 1`, from line 36
to the loop test on line 81. The swap on lines 73-74 used `t4` as its
temporary:

```asm
    addi t4, a1, -1        # line 36: t4 = taille - 1, needed until the end
boucle_externe:
    bgeu t0, t4, fin
    ...
    # tab[i] = tab[ix_min];
    slli t6, t2, 2
    add t6, a0, t6
    lw t4, 0(t6)           # line 73: t4 = tab[ix_min], the bound is lost
    sw t4, 0(t5)
    ...
skip_2:
    addi t0, t0, 1
    bltu t0, t4, boucle_externe   # line 81: i is compared with an array value
```

For `2 3 1`, `taille - 1` is 2. The first swap leaves `t4 = 1`, the value it
moved, so the test `1 < 1` ends the loop after one turn.

When the last value moved was negative, `bltu` read it as a number close to
2^32. Once `i` passed the end of the array, the loop body did nothing, but the
loop went on counting up to that bound.

**Rule.** A register holds one value at a time. Before using one as a
temporary, check that nothing later reads the value it holds. The context block
is the register map. `t4` was missing from it, which hid the conflict.

**Why the tests missed it.** `tri_min.c` sorts a single array of 23 values,
generated after `srandom(666)`, and on that array the bug does not show. The
sort check (`checks/sorts.c`) compares the result with `qsort` on:

- 18 edge cases;
- 300 random arrays (the 200 above, plus 100 of random sizes from 1 to 64);
- 3 arrays of negative values only.

**Fix.** The swap goes through `a2`, a free register:

```asm
    # tab[i] = tab[ix_min];  (via a2 : t4 contient taille - 1, il sert encore)
    slli t6, t2, 2
    add t6, a0, t6
    lw a2, 0(t6)
    sw a2, 0(t5)
```

The comparison is now the C's strict `<` (`bge t6, t5, skip`). The old `bgt`
took `<=`, which only made equal values swap for nothing.

**Replay.** `tp3 tri_min: keep taille-1`, `tp3/fct_tri_min.s`, `./cep.sh check tp3 sort`.

**Takeaway.** List every register you use in the context block, temporaries
included, and look for two lifetimes sharing one register.

---

## 2. s-registers written but not saved

**Symptom.** `comparer_nains` printed nonsense for two of its four timings:

```
Tri de reference :              -0)- nsec.
Tri par le nain :               5955628 nsec.
Tri par le nain optimisé:       4049848 nsec.
Tri par le nain super-optimisé: /00,-)-/ nsec.
```

The sort check crashed (`Load access fault: badaddr=00000002`). The ABI check
said `[ABI] tri_nain_superopt changed: s0 s3 s4`.

**Root cause.** The prologue saves `s1` and `s2` only, but the body also writes
`s0`, `s3` and `s4`:

```asm
tri_nain_superopt:
    addi    sp, sp, -8
    sw      s1, 0(sp)            # line 47
    sw      s2, 4(sp)            # line 48
    addi    s0, a1, -1           # line 51: s0 overwritten, not saved
    ...
    lw      s3, 0(s2)            # lines 59-60: s3, s4 overwritten, not saved
    lw      s4, 4(s2)
```

`comparer_nains.c` is compiled with `-O3`. gcc keeps the CLINT's address in
`s0` across the call, and reads the timer through it:

```asm
    lui     s0,0x200c          # mtime is at -8(s0), 0x200bff8
    lw      s6,-8(s0)          # start time
    lw      s7,-4(s0)
    jal     tri_nain_superopt
    lw      a4,-8(s0)          # end time: s0 is now 9999, so this reads address 9991
    lw      a5,-4(s0)
```

After the call, `s0` held `taille - 1` = 9999. Three timer readings came from
addresses 9991 and 9995 instead of the timer:

- the super-optimised sort's end time;
- the reference sort's start time;
- the reference sort's end time.

**Rule.** `s0`-`s11` (and `sp`) belong to the caller. A function that writes
one saves it in its prologue and restores it in its epilogue. A leaf function
has 15 registers that need no saving (`t0`-`t6`, `a0`-`a7`): use those first.

**Why the tests missed it.** The graded driver, `tri_nain_superopt.c`, happens
not to need `s0`, `s3` or `s4` after the call: whether a caller does depends on
how gcc compiled it. The ABI check calls each assembly function through a
wrapper (`ld --wrap`). The wrapper puts known values (`0x5EED00nn`) in
`s0`-`s11` before the call, and checks them after.

**Fix.** A rewrite that uses only `t0`-`t3` and `a0`-`a1`, so there is nothing
to save and no stack. It is also faster:

- a pointer compared with `&tab[taille - 1]` replaces the index;
- the neighbour already read stays in a register, so each step does one load;
- the test sits at the bottom of the loop, so stepping forward needs no jump.

The perf check runs `comparer_nains` under `-icount shift=0`, where virtual
time advances one nanosecond per instruction. `comparer_nains` prints ticks of
the 10 MHz timer (it calls them "nsec"), so one tick is 100 instructions. The
counts repeat to within a tick from run to run.

| Sort | Timer ticks | Instructions |
|------|------------:|-------------:|
| tri_nain | 5,955,629 | about 596 million |
| tri_nain_opt | 4,049,847 | about 405 million |
| tri_nain_superopt | 2,620,631 | about 262 million |

**Replay.** `tp4 tri_nain_superopt: t/a registers only`, `tp4/fct_tri_nain_superopt.s`,
`./cep.sh check tp4 abi sort perf`.

**Takeaway.** In a leaf function, never touch an s-register. In any other
function, check that each s-register in the body has its `sw` in the prologue.

---

## 3. A t-register kept across a call

**Symptom.** Under the ABI check, `palin` crashed:
`Load access fault: badaddr=bad00007` (followed by a `pc` that depends on the
build).

**Root cause.** `ch` is copied to `t2` before `jal strlen`, then used through
`t2` after the call:

```asm
    mv t2, a0           # line 39: t2 = ch
    jal strlen          # line 40: strlen may overwrite t2
    ...
    add t3, t2, t0      # line 51: &ch[inf], through t2
```

**Rule.** `t0`-`t6` and `a0`-`a7` are caller-saved: after any `jal`/`call`,
assume they hold garbage. A value that must survive a call lives in one of two
places:

- the stack frame, reloaded after the call (the course's *traduction
  systématique*);
- an s-register that you save.

**Why the tests missed it.** libfemto's `strlen` happens to use only `a0`, `a4`
and `a5`:

```asm
strlen: mv a5,a0 ; lbu a4,0(a5) ; beqz a4,... ; addi a5,a5,1 ; j ... ; sub a0,a5,a0 ; ret
```

Any other `strlen` may break it. Whenever a wrapped function returns, the ABI
check's wrapper puts `0xBAD000nn` in `t0`-`t6` and `a2`-`a7`, `nn` being the
register's number. `t2` is x7, hence the address `0xbad00007`.

**Fix.** `ch` is already saved at `0(sp)`. Reload it after the call:

```asm
    jal strlen
    lw t2, 0(sp)          # ch : t2 n'est pas préservé par l'appel, on le recharge
```

**Replay.** `tp3 palin: reload ch`, `tp3/fct_palin.s`, `./cep.sh check tp3 abi`.

**Takeaway.** Draw a line under every call. Above it, a t- or a-register is
yours; below it, it is not, unless you reloaded it.

---

## 4. An interrupt handler that saves too little

**Symptom.** The ISR check said
`ISR changed x28 (t3): a500001c -> 00000000`.

**Root cause.** `mon_vecteur` saves `t0`-`t2`, then also writes `t3`:

```asm
    addi sp, sp, -12
    sw   t0, 0(sp)
    sw   t1, 4(sp)
    sw   t2, 8(sp)
    ...
    andi t3, t2, 0x1     # line 34: t3 written, never saved or restored
    bnez t3, incrementer
```

**Rule.** An interrupt arrives between any two instructions of the interrupted
code. That code saved nothing for it, since there was no call. A handler must:

- save *every* register it writes, t- and a-registers included;
- restore them before `mret`.

`cep_excp.s` does this once, for all the registers a C handler may use, then
calls the C-ABI function `gestion_interruptions`.

**Why the tests missed it.** tp5 has no graded test. The waiting loop the
course provides, `attente_infinie`, checks only `t0`, `t1` and `t2`.

The ISR check (`checks/isr_probe.s`) enters the handler the way a trap would:

- it sets `mepc` to a return point and `MPP` to machine mode;
- it puts `0xA50000nn` in every register except `zero` and `sp`, `nn` being the
  register's number.

After the handler's `mret`, the check compares all 32 registers. It does this
once for each button combination: `REG_PINS_ADDR` is moved to a RAM word that
the test sets before each entry, so every path through the handler runs.

**Fix.** The handler works with `t0`-`t2` only.

**Replay.** `tp5 it_incr_decr: no t3`, `tp5/fct_it_incr_decr.s`,
`./cep.sh check tp5 isr`.

**Takeaway.** In a handler, the save list is the list of registers written,
with nothing left out.

---

## 5. Reading the switches instead of the buttons

**Symptom.** In `it_incr_decr`, BTN0, BTN0, BTN1, BTN2 gave the LEDs
`15 14 13 12`: every press decremented. The check expected `1 2 1`.

**Root cause.** The handler took BTN0 and BTN1 from bits 0 and 1 of `REG_PINS`
(`0x30000008`), as its comment says:

```asm
    /* BTN0 (bit 0) → incrémenter, BTN1 (bit 1) → décrémenter */
    andi t2, t2, 0x3
    andi t3, t2, 0x1
    bnez t3, incrementer
    addi t0, t0, -1
```

On this board, bits 0-3 of `REG_PINS` are the switches, which are all off in
the test. So every press, BTN2 included, took the decrement path.

The push buttons BTN0-BTN3 are bits 16-19. The QEMU monitor's
`sendkey right`, `left`, `up` and `down` press BTN0, BTN1, BTN2 and BTN3, and
set bits 16, 17, 18 and 19.

**Rule.** Take a device's register layout from the device, and check it. One
read after one known button press shows it.

**Why the tests missed it.** There is no graded test. `cep_platform.h` names
the register but not its bits. The C version of the handler in `timer.c` sits
under `#if 0`, so nothing ever compiles it. It reads a `REG_BTNS_ADDR` that no
header defines.

**Fix.**

```asm
    srli t2, t2, 16
    andi t2, t2, 0x3
    beqz t2, fin_traitant       /* ni BTN0 ni BTN1 */
    andi t2, t2, 0x1
    bnez t2, incrementer        /* BTN0 */
    addi t0, t0, -1             /* BTN1 */
```

**Replay.** `tp5 it_incr_decr: no t3`, `tp5/fct_it_incr_decr.s`,
`./cep.sh check tp5 btn`.

**Takeaway.** A bit mask is a claim about the hardware. Test it with a known
input.

---

## 6. Interrupts never acknowledged at the PLIC

**Symptom.** In `it`, `it_incr_decr` and `timer`, the btn check counted no
claim and no complete at the PLIC, for any press. For example:
`PLIC: 0 claim(s) and 0 complete(s) for 3 button press(es)`.

- In `it` and `it_incr_decr`, this had no visible effect.
- In `timer`, it did. After one press, the trap handler ran 380,011 times
  before the test ended 3 s later:
  `interrupt storm: 380011 external interrupts for 1 button press(es)`.

**Root cause.** In `fct_timer.s`, the external interrupt branch did nothing.
Nothing lowered the button line, so each `mret` went straight back into the
trap:

```asm
interruption_externe:
    /* Pour plus tard : gestion des boutons poussoirs */
retour:
```

`fct_it.s` and `fct_it_incr_decr.s` read the buttons but never touched the
PLIC. Their header comment lists the claim (*lecture du registre claim pour
acquitter l'interruption au niveau du contrôleur*) but not the complete, and
their code did neither:

```asm
    /* lecture des boutons poussoirs pour acquitter l'interruption niveau périphérique */
    li   t1, REG_PINS_ADDR
    lw   t2, 0(t1)
    /* blink = ~blink; */
```

**Rule.** An external interrupt is acknowledged in three steps:

1. **Claim, at the PLIC.** Read `PLIC_IRQ_CLAIM` (`0x0c200004`). It returns the
   source's number (2, the buttons) and clears that source's pending bit.
2. **At the device.** Here, reading `REG_PINS` lowers the button line.
3. **Complete, at the PLIC.** Write the claimed number back to
   `PLIC_IRQ_CLAIM`. Until then, the PLIC forwards nothing more from that
   source.

**Why the tests missed it.** tp5 has no graded test, and QEMU 7.0's PLIC is
more forgiving than the specification:

- **Specification:** the claim clears the pending bit; the line going low does
  not.
- **QEMU:** the pending bit simply follows the line, so reading the buttons
  alone ends the interrupt.

Measured with two presses:

| Order | What the claim reads, both times |
|-------|-------------------------------|
| claim first | `0x2` |
| buttons first (the order in the course's comment) | `0x0`: nothing is pending any more |

Neither order causes a storm.

The `btn` check reads QEMU's trace (`-trace 'memory_region_ops_*' -trace
riscv_trap`). Per press, it counts the external interrupts, the claims and the
completes. It also checks that each complete writes back what its claim
returned.

**Fix.** Claim first, read the device, complete:

```asm
    li   t1, PLIC_IRQ_CLAIM
    lw   t0, 0(t1)          /* claim : numéro de la source (2) */
    li   t2, REG_PINS_ADDR
    lw   t2, 0(t2)          /* les boutons : la ligne retombe */
    sw   t0, 0(t1)          /* complete : on rend ce numéro */
```

**Replay.**

- `it`: `tp5 it: claim the button interrupt`, `tp5/fct_it.s`,
  `./cep.sh check tp5 btn`.
- The storm: `tp5 timer: read mtime hi/lo/hi`, `tp5/fct_timer.s`, same check.

**Takeaway.** An unacknowledged level interrupt fires again as soon as you
return. Acknowledge it in two places:

- where it was raised (the device);
- where it was routed (the PLIC).

---

## 7. A torn 64-bit timer read

**Symptom.** None in a normal run. Once every 2^32 ticks (about 7 minutes at
10 MHz), `reveil` could set the next alarm 2^32 ticks too late, and the timer
would then stop ticking for 7 minutes. The reveil check said:

```
FAIL low word wraps after read 1: mtime=00000004_ffffffff mtimecmp=00000006_0098967f (expected mtime at a read + 10000000)
```

**Root cause.** `mtime` is 64 bits, and RV32 reads it in two loads:

```asm
    li   t0, CLINT_TIMER_LOW
    lw   t1, 0(t0)       # line 8: low word, 0xffffffff
    lw   t2, 4(t0)       # line 9: high word, read after the carry: 5, not 4
```

So `0x4_ffffffff` was read as `0x5_ffffffff`, and the alarm went to
`0x6_0098967f` instead of `0x5_0098967f`.

**Rule.** To read a 64-bit counter on a 32-bit machine:

1. read the high word;
2. read the low word;
3. read the high word again, and start over if it changed.

The write side was already right. To set `mtimecmp`:

1. make its high word huge;
2. write the low word;
3. write the real high word.

That way, no half-written value can be at or below `mtime` and fire at once.

**Why the tests missed it.** The wrap happens every 429 s; a lab run lasts a
few seconds.

The reveil check builds `reveil` with the CLINT addresses moved to plain RAM.
Under gdb, a read watchpoint moves the fake `mtime` one tick forward after each
of reveil's reads, so a test can put the wrap between any two of them.

CEP's QEMU stops on any access fault instead of passing it to the program, so
the timer cannot be faked by catching faults.

**Fix.**

```asm
    li   t0, CLINT_TIMER_LOW
relire_timer:
    lw   t2, 4(t0)       # partie haute
    lw   t1, 0(t0)       # partie basse
    lw   t3, 4(t0)       # partie haute, relue
    bne  t2, t3, relire_timer
```

**Replay.** `tp5 timer: read mtime hi/lo/hi`, `tp5/fct_timer.s`,
`./cep.sh check tp5 reveil`.

**Takeaway.** Any value wider than one load can change between the loads.

---

## 8. The wrong `crt.o`, picked silently by the linker

**Symptom.** On a clean tree, `make timer` gave a program that printed
`C'est parti!`, then stopped at the first timer interrupt with
`Instruction access fault: pc=00000000`. Built after `it`, as a plain `make`
does, `timer` worked.

**Root cause.** `common/cep.ld` line 3 says `INPUT(crt.o setup.o)`. ld looks
for `crt.o` first in the current directory, then in the `-L` directories
(`$(RVDIR)/lib` and `$(RVDIR)/lib/cep_riscv_no_it`).

There are two different `crt.o`:

- **tp5's own** puts `mon_vecteur` in `mtvec`.
- **The library's** is for programs without interrupts, and writes no
  `mtvec`.

The Makefile built tp5's `crt.o` only as a prerequisite of the `it` objects:

```make
crt.o : crt.s cep_platform.h

fct_it.o : cep_platform.h crt.o
...
fct_timer.o : cep_platform.h
timer: timer.o fct_timer.o cep_excp.o
```

So on a clean tree, `make timer` linked the library's `crt.o`. `mtvec` stayed
0, and the first interrupt jumped to address 0.

**Rule.** Every file a link uses is a prerequisite of the link, including the
files the linker script pulls in, which make cannot see.

Here the prerequisite is *order-only* (`| crt.o`): `crt.o` must not appear in
`$^`, or it would be linked twice.

**Why the tests missed it.** tp5 has no graded test, and a plain `make` builds
`it` first.

**Fix.** In `tp5/Makefile`, after the include of `rules.mk`, which adds `it`
and `timer` (from `BADGES_TARGET`) to `BINS`:

```make
$(BINS): | crt.o
```

To see which `crt.o` a program got:

- `riscv32-unknown-elf-objdump -d timer | sed -n '/<_start>:/,/^$/p'` shows
  `csrw mtvec` for tp5's own.
- Linking with `-Wl,-t` lists every input file with its path.

**Replay.** `tp5 Makefile: build crt.o`, `tp5/Makefile`, `./cep.sh check tp5 build`.

**Takeaway.** "Works after I built something else first" means a missing
dependency.

---

## 9. 32 KB of RAM for a 512 KB program

**Symptom.** `comparer_nains` (tp4) printed nothing and stopped with
`Store access fault: badaddr=00015dd8`.

**Root cause.** QEMU's CEP board has its RAM at `0x1000` and, unless told
otherwise, only 32 KB of it. In the monitor, `info mtree -f` shows:

```
0000000000001000-0000000000008fff (prio 0, ram): riscv.cep.ram
```

`common/cep.ld` assumes 512 KB: `ram (wxa!ri): ORIGIN = 0x1000, LENGTH = 512K`.
`comparer_nains` has a 40,000-byte array, `int32_t tab[10000]`, at `0xbd98`.
The stack, `stacks`, comes after it and ends at `0x15de0`. `_start` points `sp`
there, so the program's first store, its first push on the stack, falls
outside the RAM.

**Rule.** The linker script describes the memory the program assumes, and the
emulator has to provide it. `-m 512K` gives `0x1000`-`0x80fff`, exactly the
region in `cep.ld`.

**Why the tests missed it.** The graded programs fit in 32 KB, and
`verif_etud.sh` runs QEMU without `-m`.

**Fix.** `./cep.sh run` passes `-m 512K`. The checks pass `-m 1M` where a
program needs it:

- `perf`;
- `reveil`, whose fake timer sits above 512 KB (at `0x84000`-`0x8bfff`).

**Replay.** `./cep.sh shell tp4`, then
`make comparer_nains && qemu-system-riscv32 -machine cep -nographic -bios none -kernel comparer_nains`
(without `-m`).

**Takeaway.** Suppose an access fault hits an address the linker gave to your
program (`riscv32-unknown-elf-nm -n` lists them). Then the emulator's memory map
and the linker script disagree.

---

## 10. Signed instructions on unsigned data

**Symptom.** `val_binaire(0x80, 1, 0, 1, …, 0, 1)` returned `a0 = 0x00405555`;
the C gives `0x00005555`. The edge check found 237 of its 264 inputs wrong.

**Root cause.** Two mistakes.

First, the parameters are `uint8_t`, but the eight read from the stack (`b7` to
`b0`) were loaded with `lb`, which sign-extends:

```asm
    lb t0, 0(sp)         # line 78: b7 = 0x80 becomes 0xffffff80
    slli t0, t0, 7       # 0xffffc000: bits 14 to 31 set, not just bit 14
    or a0, a0, t0
```

So a stack byte of `0x80` or more set every bit above its own, and even the low
16 bits could come out wrong.

Second, the result is a `uint16_t`, which the psABI says comes back in `a0`
zero-extended to 32 bits. Nothing cut it to 16 bits. In the example above,
`b15 << 15` left bit 22 set.

**Rule.** Use the instruction that matches the C type:

| C | load | compare | result in a register |
|---|------|---------|---------------------|
| `int8_t` / `uint8_t` | `lb` / `lbu` | `blt bge` / `bltu bgeu` | sign / zero extended to 32 bits |
| `int16_t` / `uint16_t` | `lh` / `lhu` | `blt bge` / `bltu bgeu` | sign / zero extended to 32 bits |
| `int32_t` / `uint32_t` | `lw` | `blt bge` / `bltu bgeu` | as is |

`bgt`, `ble`, `bgtz` and the like are signed:

- the unsigned forms of `bgt` and `ble` are `bgtu` and `bleu`;
- `> 0` on an unsigned value is `!= 0` (`bnez`).

**Why the tests missed it.** `val_binaire.c` passes only 0s and 1s. For those,
`lb` and `lbu` agree, and the result fits in 16 bits.

The edge check passes bytes from `0x80` to `0xff`, and reads all of `a0` by
declaring the function as returning `uint32_t`.

**Fix.** `lbu` for the eight stack loads, then:

```asm
    slli a0, a0, 16
    srli a0, a0, 16      # (uint16_t)
```

The same sweep made the branches on unsigned C variables unsigned:

- `somme`, `sommeMem`, `somme8` (counter `i`): `bgt` → `bgtu`;
- `fact`, `fact_papl` (`n <= 1`): `ble` → `bleu`;
- `fact_papl`, `(tmp >> 32) > 0`: `bgtz` → `bnez`.

No input those programs get tells the two apart. Their bounds are constants (10
and 30), and `n` is 9 and 14. With `n >= 2^31`, though, the signed `ble` took
`n` for a negative number and returned 1, where the C recurses.

**Replay.** `tp2 val_binaire: lbu for the uint8_t`, `tp2/fct_val_binaire.s`,
`./cep.sh check tp2 edge`.

**Takeaway.** The C type decides the instruction. Carry each variable's type
into the context block, and check every load and branch against it.

---

## 11. C's `%` on negative numbers

**Symptom.** The edge check said:

```
FAIL decoupe_liste on -3 -2 -1 0 1 2 3
    got l1: -3 -1 1 3
    got l2: -2 0 2
    the C gives l1: 1 3, l2: -3 -2 -1 0 2
```

97 of its 104 lists came out wrong.

**Root cause.** The C tests `l->val % 2 == 1`. C's `%` truncates toward zero,
so `-3 % 2` is `-1`, and the test is false for every negative value. The
assembly tested the low bit only:

```asm
    lw t0, 0(a0)
    andi t1, t0, 1
    # (val % 2 == 1)
    beqz t1, even
```

**Rule.** In C, `/` truncates toward zero and `%` takes the sign of the
dividend:

- `x % 2 == 1` means "odd and positive";
- `x & 1` means "odd".

When translating C, keep what the C does. If that is not what was meant, change
the C (`x % 2 != 0`), then translate that.

**Why the tests missed it.** `decoupe_liste.c` fills its lists with
`random() % 10`, which is never negative. Its `-1` only marks the end of the
list.

**Fix.**

```asm
    beqz t1, even
    bltz t0, even        # un impair négatif va dans l2, comme en C
```

**Replay.** `tp3 decoupe_liste: put negative odd values`,
`tp3/fct_decoupe_liste.s`,
`./cep.sh check tp3 edge`.

**Takeaway.** Negative numbers are where C's arithmetic and the obvious bit
trick part ways: `%`, `/`, and `>>` on signed values.

---

## 12. A check that never ran the code it checked

**Symptom.** None, and that was the problem. The ISR check of entry 4 passed on
a handler that loses `t3`, as long as the write came after the handler's first
branch:

```
PASS isr it_incr_decr: every register comes back after mret
```

**Root cause.** The check entered the handler once, with no button pressed.
`REG_PINS` read 0, so the handler left by its first branch:

```asm
    andi t2, t2, 0x3
    beqz t2, fin_traitant       /* ni BTN0 ni BTN1 */
    andi t3, t2, 0x1            # a planted bug: t3 is not saved
    bnez t3, incrementer
```

Nothing after the `beqz` ever ran. The check had caught bug 4 only because the
old handler wrote `t3` before any branch. The fix for bug 5 then added the
`beqz`, and hid from the check the very lines it was written for.

**Rule.** A check speaks only for the paths it runs. Once it passes, break the
code on purpose in each branch, and see the check fail.

**Why the tests missed it.** Nothing tests the checks. This one had failed on
the old code and passed on the new, but the paths had changed in between.

**Fix.** The check assembles the handler with `REG_PINS_ADDR` moved to a RAM
word, and enters it once for each button combination. The planted bug now gives:

```
ISR changed x28 (t3): a500001c -> 00000001 (pins 00010000)
ISR changed x28 (t3): a500001c -> 00000000 (pins 00020000)
ISR changed x28 (t3): a500001c -> 00000001 (pins 00030000)
```

**Replay.** Plant the bug, then run the old check and the new one on it:

```bash
git status --short checks tp5/fct_it_incr_decr.s                       # nothing: no local changes
perl -pi -e 's/andi t2, t2, 0x1$/andi t3, t2, 0x1/; s/bnez t2,/bnez t3,/' tp5/fct_it_incr_decr.s
c=$(git log -1 --format=%h --grep='^checks: run the isr probe once')
git restore --source="${c:?no commit matches}^" -- checks
./cep.sh check tp5 isr                                                 # the old check passes
git restore -- checks
./cep.sh check tp5 isr                                                 # the new one fails
git restore -- tp5/fct_it_incr_decr.s
```

**Takeaway.** A green check means "no failure on the paths taken". Plant a bug
to find out which paths those are.

---

## 13. A stack pointer that is not a multiple of 16

**Symptom.** None in the labs. But if the C handler called from
`gestion_interruptions` passes a 64-bit variadic argument, the function that
receives it reads the wrong value: `11111111_22222222` arrives as
`22222222_00002488`.

**Root cause.** In `fct_timer.s`, the frame is 4 bytes, just enough for `ra`:

```asm
gestion_interruptions:
    addi sp, sp, -4 # Juste ra à sauver
    sw   ra, 0(sp)
    ...
    jal  mon_vecteur_horloge
```

`sp` is a multiple of 16 on entry (`cep_excp.s` takes 64 bytes), so every C
function called from here starts with `sp` 4 bytes below a multiple of 16.

gcc relies on the alignment. It passes a 64-bit variadic argument in an
even-numbered register and the next one, here `a2` and `a3`. The function that
receives it saves `a1` to `a7` side by side on its stack. It then looks for the
value at the first multiple of 8, starting from the place of `a1`:

```asm
    sw   a1, 52(sp)
    sw   a2, 56(sp)
    sw   a3, 60(sp)
    ...
    addi a5, a5, 7       # a5 was sp+52
    andi a5, a5, -8
```

- With `sp` a multiple of 16, this gives `sp+56`: `a2` and `a3`.
- With `sp` 4 bytes off, `sp+52` is already a multiple of 8: `a1` and `a2`. The
  high half read is the value's low half, and the low half is whatever `a1`
  held.

**Rule.** The psABI wants `sp` to be a multiple of 16 at every call. A function
that calls another takes 16, 32, 48... bytes, even if it only saves `ra`.

The course sizes a frame as `(np+nv+nr)*4` bytes and does not round it up. So
six other functions that make calls have the same fault: `hello` (4 bytes),
`fact` (8), `fibo`, `affichage`, `abr_est_present` and `abr_vers_tab` (12).

**Why the tests missed it.** The labs only pass 32-bit values to `printf`, and
those are found at any multiple of 4. The ABI check compares `sp` before and
after each call, but does not look at its alignment.

**Fix.** Not applied: the 4-byte frame and the formula are the course's, and
nothing in the labs goes wrong. The fix is `addi sp, sp, -16` and
`addi sp, sp, 16`, as in `timer_raz`, `timer_raz_btn0` and `timer_papl`.

**Replay.** Pass a 64-bit argument from the C handler, then correct the frame:

```bash
git status --short tp5/timer.c tp5/fct_timer.s     # nothing: no local changes
git apply <<'EOF'
--- a/tp5/timer.c
+++ b/tp5/timer.c
@@ -63,3 +63,14 @@
+#include <stdarg.h>
+static void show(int n, ...)
+{
+   va_list ap;
+   va_start(ap, n);
+   uint64_t v = va_arg(ap, uint64_t);
+   va_end(ap);
+   printf("%08x_%08x\n", (unsigned)(v >> 32), (unsigned)v);
+}
+
 void mon_vecteur_horloge(void)
 {
+   show(1, 0x1111111122222222ull);
    printf("Traitant d'interruption\ttimer : Appel n° %" PRIu32 "\n", param->tics);
EOF
./cep.sh run tp5 timer                             # 22222222_... at each tick; Ctrl-A then X quits
perl -pi -e 's/sp, sp, -4 /sp, sp, -16 /; s/sp, sp, 4$/sp, sp, 16/' tp5/fct_timer.s
./cep.sh run tp5 timer                             # 11111111_22222222
git restore -- tp5/timer.c tp5/fct_timer.s
```

**Takeaway.** In a function that calls another, round the frame up to a multiple
of 16.

---

## 14. An unsigned length minus one

**Symptom.** For the empty string, `palin` answers "palindrome". The C it
translates answers "not a palindrome".

**Root cause.** Two mistakes that cancel out.

First, in the C, `sup` is unsigned. For `""`, `strlen(ch) - 1` is not -1 but
`0xffffffff`:

```c
    uint32_t inf, sup;
    inf = 0;
    sup = strlen(ch) - 1;
    while (inf < sup && ch[inf] == ch[sup]) {
```

`0 < 0xffffffff` is true, so the C compares `ch[0]` with the byte just *before*
the string. Unless that byte is 0 too, the loop stops there, and
`inf >= sup` is false.

Second, the assembly compares `inf` and `sup` with a signed branch:

```asm
    bge t0, t1, end_true        # line 48: sup is read as -1
```

`0 >= -1` is true, so it leaves at once with the right answer. Correcting only
this branch (`bgeu`) would make the translation exact and the answer wrong.

**Rule.** `n - 1` on an unsigned `n` is 2^32 - 1 when `n` is 0. Deal with 0
first, or use a signed type. `taille - 1` in `tri_min` and `tri_nain` is the
same trap: with 0 elements, their C runs off the end of the array.

**Why the tests missed it.** None of `palin.c`'s six words is empty, and in this
much RAM `""` is the only string for which `bge` and `bgeu` differ. The sweep of
entry 10 missed this branch as well.

**Fix.** Not applied: the C is the course's. With `int32_t inf, sup;` in the C,
both answer "palindrome", and `bge` becomes the exact translation.

**Replay.** Run the C next to the assembly, on an empty string that has an `x`
just before it:

```bash
git status --short tp3/palin.c                     # nothing: no local changes
git apply <<'EOF'
--- a/tp3/palin.c
+++ b/tp3/palin.c
@@ -16,3 +16,13 @@
+#include <string.h>
+static bool palin_c(const char *ch)
+{
+   uint32_t inf = 0, sup = strlen(ch) - 1;
+   while (inf < sup && ch[inf] == ch[sup]) { inf++; sup--; }
+   return inf >= sup;
+}
+
 int main()
 {
+   const char *vide = &"x"[1];
+   printf("C: %d, assembly: %d\n", palin_c(vide), palin(vide));
    const char *mots[6] = { "level", "essayasse", "coloc", "barbe", "plumeau",
EOF
./cep.sh run tp3 palin                             # first line: C: 0, assembly: 1
git restore -- tp3/palin.c
```

**Takeaway.** When the translation and the C disagree, either one can be wrong.
Try the empty input on both.

---

## 15. An assignment where a comparison was meant

**Symptom.** None on the labs' functions. But `common/ordre_etiquettes.awk`, the
script that checks a function's labels, accepts a function with two `ret`. Its
own message asks for *une unique instruction ret*.

**Root cause.** `=` instead of `==`:

```awk
  if ($0 ~ debut_re){
    if (debut=-1) debut=NR; else feuille = -2;      # line 13
  }
```

`debut=-1` is an assignment, and its value, -1, counts as true. So the `else`
never runs, and the last matching line wins. The tests on the prologue, the
epilogue and `ret` have the same `=`.

A branch that never runs also hides its own mistakes: this `else` sets
`feuille`, which nothing reads, instead of `debut`.

**Rule.** In awk as in C, `=` inside a condition assigns. Tools can see it:

- `gcc -Wall`: `suggest parentheses around assignment used as truth value`;
- `gawk --lint`: `assignment used in conditional context`.

**Why the tests missed it.** This script is the test, and nothing tests it. It
does no harm in the labs, because the same mistakes are caught elsewhere:

- `rules.mk` cuts each function at its first `ret`. After an early `ret`, the
  epilogue's label is missing, and the script does report that.
- The assembler refuses a label defined at two different addresses.

**Fix.** Not applied: the file is the course's, and correcting it alone would
reject tp5's `timer`. `rules.mk` extracts a function from the first line that
matches `timer:`, and `relire_timer:` matches too. So `timer.fun` starts in the
middle of `reveil`, and holds two `ret`.

**Replay.** Nothing in the repo changes:

```bash
printf 'f:\nf_fin_prologue:\nret\nf_debut_epilogue:\nret\n' > /tmp/two_ret
awk -f common/ordre_etiquettes.awk -v fonction=f /tmp/two_ret; echo "exit $?"    # exit 0: accepted
sed 's/=-1)/==-1)/' common/ordre_etiquettes.awk > /tmp/fixed.awk
awk -f /tmp/fixed.awk -v fonction=f /tmp/two_ret; echo "exit $?"                 # a message, exit 1
```

**Takeaway.** Before trusting what a checker accepts, give it something it must
refuse.

---

## Smaller things found on the way

- **Context blocks that did not match the code.**
  - `tri_nain_opt` placed `i`, `addr`, `val_i` and `val_i_plus_1` at
    `*(sp+0)` to `*(sp+12)`. But the function has no frame, so that is the
    caller's memory.
  - `fact_papl`'s 64-bit `tmp` took one word (`pile *(sp+4)`). The grammar
    has two-word locations for that: `registres t2 / t3` and
    `pile *(sp+4) / *(sp+8)` (low / high).
  - In `tri_nain_superopt`, every line of the context block began with `#`, so
    the block was empty.
- **No final newline** in 12 source files, which made the assembler print
  `Warning: end of file not at end of a line; newline inserted` on every build.
- **`exam/gdb-script.sh`.** Inside double quotes, the shell replaced gdb's own
  `$cdir` and `$cwd` with nothing. So gdb got
  `set directories /matieres/3MMCEP/.kernel::`. Single quotes fix it.
- **`cep.sh setup`.**
  - It could not run on a fresh clone. The "toolchain missing" check came
    before the command was even read.
  - One download, with `curl --retry`, stopped at 294 of 681 MB and printed
    curl error 56, yet curl still exited 0. `setup` now checks the archive's
    SHA-256 before unpacking it.
- **Build outputs in git**: the context parser's binary, its bison/flex
  outputs, and `tp1/invaders`.
- **ISA.** The toolchain defaults to `rv32gc`, which allows compressed and
  floating-point instructions. The course's libraries are built for
  `rv32i`/`rv32im`. `common/rules.mk` now sets `-march=rv32im_zicsr` (Zicsr for
  tp5's `csrw`).
- **Emulation.** On Apple Silicon without Rosetta, Docker runs the x86-64
  toolchain under QEMU user emulation. There, a tool now and then crashes for no
  reason, and a rerun passes. This is why `checks/run.sh` retries, and why the
  README recommends Rosetta. A crash can also leave a 1.8 MB `core` file in the
  lab's directory. Git does not ignore it: delete it before `git add`.
- **A redirect empties its file first.** The first version of the replay recipe
  above used `git show "$c^:$f" > "$f"`. The shell empties `$f` before git even
  starts. With a typo in the pattern, `$c` was empty, git printed nothing and
  exited 0, and the check then failed on an empty file: a replay of nothing.
  `git restore --source` writes the file only once it has found the old one.

## Debugging toolkit

What found the bugs above, roughly in order of use.

**Binaries** (`riscv32-unknown-elf-` prefix):

- `objdump -d prog | sed -n '/<fn>:/,/^$/p'` shows one function as assembled.
  The C caller's code shows which registers it expects to survive (entry 2).
- `nm -n prog` lists the symbols in address order (entry 9).
- `readelf -A file.o` shows the ISA an object was built for.
- `-Wl,-t` lists every file the linker used, with its path (entry 8).
- `-Wl,-Map=prog.map` shows where every section went.

**QEMU** (`qemu-system-riscv32 -machine cep -nographic -bios none ...`):

- `-m 512K` gives the RAM that `cep.ld` assumes.
- `-s -S` waits for gdb on port 1234. `exam/gdb-script.sh` connects to it.
- `-monitor tcp:127.0.0.1:4444,server,nowait` gives a monitor you can script:
  - `info mtree -f` prints the memory map;
  - `sendkey right 100` presses BTN0 for 100 ms (`left`, `up`, `down`: BTN1,
    BTN2, BTN3).
- `-trace riscv_trap` logs every trap with its cause and `epc`. An interrupt
  storm shows at once.
- `-trace 'memory_region_ops_*'` logs every device access with its address and
  value: LED writes, PLIC claims and completes.
- `-icount shift=0` makes virtual time advance one nanosecond per
  instruction, so timings repeat from run to run, to within a timer tick. The
  CEP timer runs at 10 MHz, so one tick is 100 instructions.

**gdb**:

- `rwatch` / `watch` on an address, with `commands ... continue ... end`, can
  act on every access. The reveil check fakes a timer this way.
- `info registers`, `x/10i $pc`, `p/x $mcause`, `p/x $mepc`.

**Link-time wrapping.** `ld --wrap=fn` sends every call to `fn` from another
object to `__wrap_fn`, which can call the real function as `__real_fn`. The ABI
check wraps every function the assembly defines or calls.

**The `mret` harness** tests a handler without hardware:

1. put known values in every register except `zero` and `sp`;
2. set `mepc` to a return label and `MPP` to machine mode;
3. jump to the handler;
4. when its `mret` comes back, compare the registers (`checks/isr_probe.s`).

## Pre-submit checklist

- [ ] Every register the function writes is in the context block, and no
      register holds two live values at once.
- [ ] Each s-register written is saved in the prologue and restored in the
      epilogue, and `sp` comes back to its value at entry.
- [ ] In a function that calls another, the frame is a multiple of 16 bytes
      (unless the exercise imposes it).
- [ ] After each `jal`/`call`, no t- or a-register is assumed to have survived.
- [ ] Interrupt handler:
  - [ ] it saves every register it writes, t- and a-registers included;
  - [ ] it acknowledges the device, and claims then completes at the PLIC;
  - [ ] it ends with `mret`.
- [ ] Loads, branches and returned values follow the C types (`lbu`/`lhu`,
      `bltu`/`bgeu`, zero extension of unsigned results).
- [ ] The translation keeps C's meaning on negative values (`%`, `/`, `>>`).
- [ ] The empty case was tried: 0 elements, an empty string, a NULL list.
- [ ] 64-bit counters are read high, low, high again.
- [ ] `make clean && make <target>` works.
- [ ] The program runs with `-m 512K`.
- [ ] `./cep.sh test tpN` and `./cep.sh check tpN` pass.
- [ ] Each new check was seen to fail on a bug planted in each branch.
