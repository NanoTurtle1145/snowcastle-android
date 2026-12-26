#include "guest.h"
#include <stdio.h>
#include <inttypes.h>
#include <signal.h>
int main(int argc,char **argv) {
    if (argc<2) { fprintf(stderr,"usage: %s STATIC-AARCH64-ELF [args...]\n",argv[0]); return 125; }
    struct guest g={0};
    /* Make a broken stdout pipe return EPIPE rather than killing the runner. */
    signal(SIGPIPE,SIG_IGN);
    if (guest_load(&g,argv[1],argc-1,argv+1)||guest_run(&g,10000000)) {
        fprintf(stderr,"snowabi: %s (PC=%#" PRIx64 ")\n",g.error,g.pc);
        guest_destroy(&g); return 125;
    }
    int status=g.status; guest_destroy(&g); return status;
}
