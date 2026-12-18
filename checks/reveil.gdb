# Fake timer for reveil_test.c (see the comment at its top): mtime lives at
# 0x8bff8 and mtimecmp at 0x84000, in plain RAM.
set confirm off
set pagination off
target remote :1234
set var gdb_attached = 1

# Each read of mtime (either half) moves it on by one tick.
rwatch *(unsigned long long *)0x8bff8
commands
silent
set var timer_reads = timer_reads + 1
set var *(unsigned long long *)0x8bff8 = *(unsigned long long *)0x8bff8 + 1
continue
end

# A store that leaves mtimecmp <= mtime would fire the interrupt at once.
watch *(unsigned long long *)0x84000
commands
silent
if *(unsigned long long *)0x84000 <= *(unsigned long long *)0x8bff8
set var early_stores = early_stores + 1
end
continue
end

continue
