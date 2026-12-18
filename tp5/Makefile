BADGES_TARGET = niv1__it niv2__timer
BINS = it_incr_decr timer_raz timer_raz_btn0 timer_papl
TMPOBJS = crt.o cep_excp.o


COMMON := ../common
include $(COMMON)/rules.mk
ASFLAGS += -x assembler-with-cpp

# crt.o (celui du TP, qui met mon_vecteur dans mtvec) n'est dans aucune liste
# d'objets : c'est cep.ld qui le charge (INPUT(crt.o setup.o)), en le cherchant
# d'abord dans le répertoire courant, puis dans les répertoires -L. S'il n'est
# pas encore construit, l'éditeur de liens prend sans rien dire celui de la
# bibliothèque, qui n'installe pas de traitant : la première interruption saute
# alors en 0. On le construit donc avant chaque binaire ; la dépendance est
# « order-only » (après |) pour qu'il ne soit pas lié une deuxième fois.
$(BINS): | crt.o

crt.o : crt.s cep_platform.h

fct_it.o : cep_platform.h
it: it.o fct_it.o

fct_it_incr_decr.o : cep_platform.h
it_incr_decr: it_incr_decr.o fct_it_incr_decr.o

fct_timer.o : cep_platform.h
timer: timer.o fct_timer.o cep_excp.o

fct_timer_raz.o : cep_platform.h
timer_raz: timer_raz.o fct_timer_raz.o cep_excp.o

fct_timer_raz_btn0.o : cep_platform.h
timer_raz_btn0: timer_raz_btn0.o fct_timer_raz_btn0.o cep_excp.o

fct_timer_papl.o : cep_platform.h
timer_papl: timer_papl.o fct_timer_papl.o cep_excp.o
