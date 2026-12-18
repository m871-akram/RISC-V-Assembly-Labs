#!/bin/sh
# gdb attached to QEMU started with -s -S (target remote :1234).
# $cdir and $cwd are gdb's own names (compilation and current directories):
# the single quotes keep the shell from replacing them with nothing.
riscv32-unknown-elf-gdb -ex 'set directories /matieres/3MMCEP/.kernel:$cdir:$cwd' -ex 'target remote :1234' -ex 'set prompt \001\033[1;36m\002(gdb-CEP) \001\033[0m\002' "$@"
