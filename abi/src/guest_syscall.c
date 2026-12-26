#include "guest.h"
#include "linux_abi.h"
#include <stdint.h>
/* Only inherited stdin/stdout/stderr are visible. Guest close never closes host fds. */
void guest_syscall(struct guest *g) {
    uint64_t nr=g->x[8], a[6];
    for (unsigned i=0;i<6;i++) a[i]=g->x[i];
    int64_t ret=-38;
    switch (nr) {
    case 93: case 94: /* exit, exit_group */
        g->exited=1; g->status=(int)(a[0]&255); return;
    case 57:
    case 63:
    case 64: {
        unsigned fd=(unsigned)(uint32_t)a[0];
        if (fd>2 || !(g->stdio_open&(1u<<fd))) { ret=-9; break; }
        if (nr==57) { g->stdio_open&=~(1u<<fd); ret=0; break; }
        unsigned char dummy=0;
        void *ptr=a[2] ? guest_ptr(g,a[1],a[2],nr==63?GUEST_W:GUEST_R) : &dummy;
        if (!ptr) { ret=-14; break; }
        a[0]=fd; a[1]=(uintptr_t)ptr;
        ret=linux_abi_call(nr,a); break;
    }
    case 172: case 173:
        ret=linux_abi_call(nr,a); break;
    default: break;
    }
    g->x[0]=(uint64_t)ret;
}
