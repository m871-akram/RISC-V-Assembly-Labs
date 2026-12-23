# RISC-V Assembly Learning Project (CEP Platform)

Progressive assembly language labs for RISC-V (RV32IM) targeting embedded CEP platform. Covers algorithms, data structures, recursion, optimization techniques, and interrupt handling. This project pairs C implementations with hand-written RISC-V assembly, targeting the platform of ENSIMAG's CEP course (*Conception et exploitation des processeurs*).



##  Project Structure

The project is organized into 5 progressive labs , each building on fundamental assembly concepts:

### tp1: Basic Arithmetic & Algorithms
- GCD (PGCD) using Euclid's algorithm
- Sums of the first integers: result in a register (`somme`) or in memory (`sommeMem`), and on 8 bits (`somme8`)
- Multiplication algorithms (simple, Egyptian, native)
- `invaders.c`: a demo that draws on the HDMI frame buffer

### tp2: Control Flow & Recursion
- Conditional statements and branching
- Recursive functions (factorial, Fibonacci)
- Calls to C functions, and arguments passed on the stack (`val_binaire` takes 16)

### tp3: Data Structures
- String operations (length, reversal)
- Linked list manipulation
- Array sorting algorithms
- Structure handling in assembly

### tp4: Optimization Techniques
- Binary search trees (BST)
- Tail-call optimization
- Performance comparison: naive → optimized → super-optimized
- Register and memory-access optimization (one load per step, pointer loops, no stack)

### tp5: Interrupts & Hardware
- Timer-based interrupts (CLINT)
- External interrupts (PLIC): claim, acknowledge the device, complete
- LED and push-button I/O
- A ticking timer driven by the push buttons: reset on any button (`timer_raz`) or on BTN0 only (`timer_raz_btn0`); reset, count up, count down or stop (`timer_papl`)

## Local Development (macOS / any machine)

The CEP toolchain and QEMU are Linux x86-64 binaries not available via standard package managers. This repo includes a `Dockerfile` and `cep.sh` helper to run the full environment locally via Docker. On Apple Silicon, Docker runs these x86-64 binaries through Rosetta 2 when Colima is started with `--vz-rosetta`; without Rosetta it falls back to QEMU emulation, which is much slower and makes the tools crash now and then (a rerun usually passes).

### One-time setup

**1. Install Docker + Colima (macOS):**
```bash
brew install docker colima
softwareupdate --install-rosetta --agree-to-license   # Apple Silicon, once
colima start --vm-type=vz --vz-rosetta
```
An existing Colima VM keeps its settings. If `~/.colima/default/colima.yaml` has `vmType: vz`, set `rosetta: true` there, then run `colima stop && colima start`.

Keep the project under your home directory: by default Colima shares only `$HOME` with its VM. Anywhere else (in `/tmp`, say), the container sees an empty folder and `./cep.sh` fails with `exec: "../common/verif_etud.sh": stat ../common/verif_etud.sh: no such file or directory`.

**2. Download the CEP toolchain** (681 MB, 1.5 GB unpacked, hosted on [GitHub Releases](https://github.com/m871-akram/RISC-V-Assembly-Labs/releases/tag/v1.0-toolchain), excluded from git). `setup` checks the archive's SHA-256 before unpacking it:
```bash
./cep.sh setup
```
Or copy manually from the ENSIMAG server:
```bash
scp -r <login>@ensipcetu.ensimag.fr:/matieres/3MMCEP/riscv32/ riscv32-cep/
```

**3. Build the Docker image** (once):
```bash
./cep.sh build
```

### Workflow

```bash
# Build a specific exercise
./cep.sh make tp1 pgcd

# Build and run in QEMU
./cep.sh run tp1 pgcd

# Run all tests for a lab
./cep.sh test tp1

# Run the regression checks for a lab (see "Regression checks" below)
./cep.sh check tp1

# Open an interactive shell in a lab
./cep.sh shell tp1
```

Inside a shell, the standard commands still work:
```bash
make pgcd
qemu-system-riscv32 -machine cep -nographic -bios none -m 512K -kernel pgcd
# Exit QEMU: Ctrl+A then X
../common/verif_etud.sh
```

> The toolchain path defaults to `riscv32-cep/` in the project directory. Override with:
> `CEP_TOOLCHAIN=/other/path ./cep.sh run tp1 pgcd`

> QEMU gives the CEP board 32 KB of RAM (from `0x1000`) unless told otherwise, while
> `common/cep.ld` lays programs out over 512 KB. `-m 512K` makes the two agree;
> `./cep.sh run` passes it. Without it, `comparer_nains` (tp4) stops with
> `Store access fault`.


### Prerequisites

- **RISC-V Toolchain**: `riscv32-unknown-elf-gcc` (GCC cross-compiler)
- **QEMU**: `qemu-system-riscv32` (for emulation, with `-machine cep` support)
- **Build Tools**: `make`

Set the toolchain path (if not in default location):
```bash
export RVDIR=/path/to/riscv
```

### Build and Run

#### 1. **Navigate to a Lab Directory**

```bash
cd tp1  # Start with tp1, or choose tp2-tp5
```

#### 2. **Build All Exercises in the Lab**

```bash
make
```

This will:
- Compile each exercise's `.c` file to a `.o` object file
- Assemble its `fct_*.s` file to a `.o` object file
- Link C and assembly objects into executable binaries

It does not validate the assembly's structure (label ordering, context blocks): `verif_etud.sh` does, in step 5.

**Expected output**: Binary files (`pgcd`, `somme`, `mult_egypt`, etc.) appear in the directory.

#### 3. **Build a Specific Exercise**

```bash
make pgcd
```

This builds only the `pgcd` binary from `pgcd.c` + `fct_pgcd.s`.

#### 4. **Run the Binary in QEMU**

```bash
qemu-system-riscv32 -machine cep -nographic -bios none -m 512K -kernel pgcd
```

**Expected output**:
```
PGCD calculé
	en C : 5
	en assembleur: 5
```

Press `Ctrl+A` then `X` to exit QEMU.

#### 5. **Run All Automated Tests**

```bash
../common/verif_etud.sh
```

For each exercise that has a `test/<name>.sortie`, this script:
- Validates the assembly's structure (label ordering, context block), through `.ctxt`, `.fun` and `.stxetd` files
- Builds the binary and runs it in QEMU
- Compares the output with `test/<name>.sortie`
- Reports pass/fail status with colored output

**Expected output** (for each exercise, then a summary):
```
=====  Analyse de pgcd  =====
Vérification de la syntaxe du contexte : OK
Vérification des étiquettes : OK
La génération du binaire a bien réussi.
Exécution de pgcd sans erreur.
La sortie de pgcd est bien identique à test/pgcd.sortie.
...
C'est tout bon vous pouvez ajouter vos fichiers test/EXO.sortie et fct_EXO.s avec les EXO(s) :  pgcd somme ...
```

#### 6. **Debug with GDB**

Run QEMU and GDB in the same shell: each `./cep.sh shell` is its own container, and GDB cannot reach a QEMU started in another one.

Start QEMU in debug mode, in the background:
```bash
qemu-system-riscv32 -machine cep -nographic -bios none -m 512K -s -S -kernel pgcd < /dev/null &
```
(waits for debugger connection on port 1234)

Connect GDB:
```bash
riscv32-unknown-elf-gdb -ex "target remote :1234" pgcd

# Inside GDB:
(gdb) break pgcd          # Set breakpoint at function
(gdb) continue            # Start execution
(gdb) info registers      # View register contents
(gdb) stepi               # Step one assembly instruction
(gdb) x/10i $pc           # Examine next 10 instructions
```

Or use the provided script:
```bash
cd ../exam
./gdb-script.sh ../tp1/pgcd
```

#### 7. **Clean Build Artifacts**

```bash
make clean
```

Removes: `.o` files, binaries, `.ctxt`, `.fun`, `.stxetd`, and `.sortie` files.

### Common Build Errors & Solutions

| Error | Cause | Solution |
|-------|-------|----------|
| `Étiquette de la fonction X manquante` | Missing function label | Add `function_name:` label |
| `Attention à l'étiquette X_fin_prologue` | Missing prologue label | Add `function_name_fin_prologue:` label |
| `Les étiquettes dans votre fonction doivent être, dans l'ordre` | Wrong label order | Order: `function:` → `_fin_prologue:` → `_debut_epilogue:` → `ret` |
| `access fault` (runtime) | Invalid memory access, or the program needs more than QEMU's default 32 KB of RAM | Check alignment and addresses; run QEMU with `-m 512K` |
| `Illegal instruction` (runtime) | Invalid opcode or unimplemented instruction | Verify RISC-V syntax, check ISA extension requirements |



### File Organization Pattern

Each exercise follows this structure:

```
<name>.c           # C driver with main() and test harness
fct_<name>.s       # RISC-V assembly implementation
<name>             # Compiled binary (created by make)
test/<name>.sortie # Expected output for validation
```

**Example**: `pgcd.c` + `fct_pgcd.s` → `pgcd` binary

### Assembly Function Template

Every assembly function must follow this structure:

```asm
/* DEBUT DU CONTEXTE
Fonction :
    function_name : feuille        # or non-feuille
Contexte :
    param1 : registre a0
    temp1  : registre t0
    local1 : pile *(sp+0)
FIN DU CONTEXTE */

function_name:
function_name_fin_prologue:
    # Function body here
function_name_debut_epilogue:
    ret
```

**Important**: The label order is strictly enforced by build scripts.

##  Technical Details

### RISC-V Calling Convention

| Register | Usage | Preserved? |
|----------|-------|-----------|
| `a0-a7`  | Arguments & return values | No |
| `t0-t6`  | Temporary registers | No |
| `s0-s11` | Saved registers | Yes (by callee) |
| `sp`     | Stack pointer | Yes |
| `ra`     | Return address | No (each `call` overwrites it: save it first) |

### Compilation Flags

- **ABI**: `-mabi=ilp32` (32-bit integers, longs, pointers)
- **ISA**: `-march=rv32im_zicsr` (`ARCH` in `common/rules.mk`: M for multiply/divide, Zicsr for tp5's `csr*` instructions; the toolchain's own default, rv32gc, would add compressed and floating-point instructions)
- **Standard**: `-std=c99` with `-Wall -Wextra`
- **Linking**: `-nostartfiles -nostdlib -static -T cep.ld`

### CEP Platform Peripherals

Memory-mapped I/O devices:

| Device | Base Address | Description |
|--------|--------------|-------------|
| LEDs | `0x30000000` | Output display |
| Pins (switches, push buttons) | `0x30000008` | Switches on bits 0-3, push buttons BTN0-BTN3 on bits 16-19; polling or interrupts (PLIC source 2) |
| PLIC | `0x0c000000` | External interrupt controller |
| CLINT | `0x02000000` | Timer and software interrupts |
| Frame Buffer | `0x70000000` (control), `0x80000000` (VRAM) | HDMI video output (720p/1080p) |



##  Validation & Testing

The `verif_etud.sh` script automates testing:

1. Compiles each exercise
2. Runs binary in QEMU emulator
3. Compares output with `test/<name>.sortie`
4. Reports errors: "access fault", "Illegal instruction"

### Regression checks

`verif_etud.sh` runs each exercise once, on one input, and compares what it
prints. `checks/run.sh` looks for what that cannot see. Run it from a lab directory
in the container, or with `./cep.sh check <tp> [group...]`:

| Group | Labs | What it checks |
|-------|------|----------------|
| `abi` | tp1-tp4 | Every call between C and assembly goes through a wrapper (`ld --wrap`) that checks `s0`-`s11` and `sp` come back unchanged and scrambles `t0`-`t6`/`a2`-`a7` on return; the output must not change |
| `sort` | tp3, tp4 | The sorts against `qsort`, on edge cases and 300 random arrays |
| `edge` | tp2, tp3 | `val_binaire` with bytes >= 0x80, `decoupe_liste` with negative values, against their C versions |
| `perf` | tp4 | `comparer_nains` under `-icount`, where time follows the instruction count: the super-optimised sort must beat the optimised one |
| `isr` | tp5 | Each button handler, entered as a trap enters it once for each button combination, must give back every register |
| `btn` | tp5 | Button presses through the QEMU monitor: LED values, ticks, and one PLIC claim/complete per press, from QEMU's device trace |
| `reveil` | tp5 | `reveil()` against a gdb-driven fake timer whose low word wraps between two reads |
| `build` | tp5 | `make timer` on a clean tree gives a timer that ticks |

[bugbuster.md](bugbuster.md) tells the story of each bug found in these labs, most
of them by these checks: what went wrong, why the graded tests missed it, and the
rule behind the fix.

### Test Status Badges

> Verified locally via Docker + QEMU (`./cep.sh test tpX`). The original CI was hosted on ENSIMAG's internal GitLab infrastructure.

## tp1

Niveau 1 :
[![pgcd](https://img.shields.io/badge/pgcd-passing-brightgreen)](tp1/fct_pgcd.s)
[![somme](https://img.shields.io/badge/somme-passing-brightgreen)](tp1/fct_somme.s)
[![sommeMem](https://img.shields.io/badge/sommeMem-passing-brightgreen)](tp1/fct_sommeMem.s)
[![mult_simple](https://img.shields.io/badge/mult__simple-passing-brightgreen)](tp1/fct_mult_simple.s)

Niveau 2 :
[![mult_egypt](https://img.shields.io/badge/mult__egypt-passing-brightgreen)](tp1/fct_mult_egypt.s)
[![somme8](https://img.shields.io/badge/somme8-passing-brightgreen)](tp1/fct_somme8.s)

Niveau 3 :
[![mult_native](https://img.shields.io/badge/mult__native-passing-brightgreen)](tp1/fct_mult_native.s)

## tp2

Niveau 1 :
[![age](https://img.shields.io/badge/age-passing-brightgreen)](tp2/fct_age.s)
[![hello](https://img.shields.io/badge/hello-passing-brightgreen)](tp2/fct_hello.s)
[![affine](https://img.shields.io/badge/affine-passing-brightgreen)](tp2/fct_affine.s)
[![fact](https://img.shields.io/badge/fact-passing-brightgreen)](tp2/fct_fact.s)

Niveau 2 :
[![val_binaire](https://img.shields.io/badge/val__binaire-passing-brightgreen)](tp2/fct_val_binaire.s)

Niveau 3 :
[![fact_papl](https://img.shields.io/badge/fact__papl-passing-brightgreen)](tp2/fct_fact_papl.s)

## tp3

Niveau 1 :
[![taille_chaine](https://img.shields.io/badge/taille__chaine-passing-brightgreen)](tp3/fct_taille_chaine.s)
[![inverse_chaine](https://img.shields.io/badge/inverse__chaine-passing-brightgreen)](tp3/fct_inverse_chaine.s)
[![tri_min](https://img.shields.io/badge/tri__min-passing-brightgreen)](tp3/fct_tri_min.s)

Niveau 2 :
[![inverse_liste](https://img.shields.io/badge/inverse__liste-passing-brightgreen)](tp3/fct_inverse_liste.s)
[![decoupe_liste](https://img.shields.io/badge/decoupe__liste-passing-brightgreen)](tp3/fct_decoupe_liste.s)

Niveau 3 :
[![palin](https://img.shields.io/badge/palin-passing-brightgreen)](tp3/fct_palin.s)

## tp4

Niveau 1 :
[![abr_est_present](https://img.shields.io/badge/abr__est__present-passing-brightgreen)](tp4/fct_abr_est_present.s)

Niveau 2 :
[![abr_vers_tab](https://img.shields.io/badge/abr__vers__tab-passing-brightgreen)](tp4/fct_abr_vers_tab.s)

Niveau 3 :
[![abr_est_present_tail_call](https://img.shields.io/badge/abr__est__present__tail__call-passing-brightgreen)](tp4/fct_abr_est_present_tail_call.s)
[![tri_nain](https://img.shields.io/badge/tri__nain-passing-brightgreen)](tp4/fct_tri_nain.s)
[![tri_nain_opt](https://img.shields.io/badge/tri__nain__opt-passing-brightgreen)](tp4/fct_tri_nain_opt.s)
[![tri_nain_superopt](https://img.shields.io/badge/tri__nain__superopt-passing-brightgreen)](tp4/fct_tri_nain_superopt.s)

## tp5

> tp5 has no graded test (`test/*.sortie`): these badges stand for `./cep.sh check tp5`, the isr, btn, reveil and build checks.

Niveau 1 :
[![it](https://img.shields.io/badge/it-checks%20passing-brightgreen)](tp5/fct_it.s)

Niveau 2 :
[![timer](https://img.shields.io/badge/timer-checks%20passing-brightgreen)](tp5/fct_timer.s)

