# Prints a variable of a lab's Makefile for checks/run.sh, e.g.
#   make -s -f Makefile -f ../checks/vars.mk print-CFLAGS
print-%:
	@echo '$($*)'
