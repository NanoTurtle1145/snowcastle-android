#ifndef SNOWCASTLE_GUEST_H
#define SNOWCASTLE_GUEST_H
#include <stddef.h>
#include <stdint.h>

enum { GUEST_X=1, GUEST_W=2, GUEST_R=4 };
enum { GUEST_PAGE=16384, GUEST_MAX_REGIONS=32 };
#define GUEST_STACK_TOP UINT64_C(0x00007fffff000000)
#define GUEST_STACK_SIZE (1024u*1024u)
#define GUEST_MAX_MEMORY (64u*1024u*1024u)

struct region {
    uint64_t base, size;
    unsigned perms;
    unsigned char *data;
};
struct guest {
    struct region regions[GUEST_MAX_REGIONS];
    size_t nr, allocated;
    uint64_t x[31], sp, pc;
    unsigned nzcv, stdio_open;
    int exited, status;
    char error[256];
};

void guest_destroy(struct guest *g);
int guest_fail(struct guest *g, const char *fmt, ...);
void *guest_ptr(struct guest *g, uint64_t addr, uint64_t size, unsigned perms);
int guest_map(struct guest *g, uint64_t addr, uint64_t size, unsigned perms);
int guest_load(struct guest *g, const char *path, int argc, char **argv);
int guest_run(struct guest *g, uint64_t limit);
void guest_syscall(struct guest *g);
#endif
