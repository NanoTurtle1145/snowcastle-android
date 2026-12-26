#include "guest.h"
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* Decode ELF wire format explicitly so Darwin does not need elf.h. */
static uint64_t getle(const unsigned char *p, unsigned n) {
    uint64_t result=0;
    for (unsigned i=0;i<n;i++) result |= (uint64_t)p[i] << (i*8);
    return result;
}
static void put64(unsigned char *p, uint64_t v) {
    for (unsigned i=0;i<8;i++) p[i]=(unsigned char)(v>>(8*i));
}
int guest_fail(struct guest *g, const char *fmt, ...) {
    va_list ap;
    va_start(ap,fmt);
    vsnprintf(g->error,sizeof g->error,fmt,ap);
    va_end(ap);
    return -1;
}
void guest_destroy(struct guest *g) {
    for (size_t i=0;i<g->nr;i++) free(g->regions[i].data);
    memset(g,0,sizeof *g);
}
void *guest_ptr(struct guest *g, uint64_t addr, uint64_t size, unsigned perms) {
    for (size_t i=0;i<g->nr;i++) {
        struct region *r=&g->regions[i];
        if (addr>=r->base && addr-r->base<=r->size &&
            size<=r->size-(addr-r->base) && (r->perms&perms)==perms)
            return r->data+(size_t)(addr-r->base);
    }
    return NULL;
}
int guest_map(struct guest *g, uint64_t addr,uint64_t size,unsigned perms) {
    if (!size || addr>UINT64_MAX-size || size>GUEST_MAX_MEMORY-g->allocated ||
        g->nr==GUEST_MAX_REGIONS)
        return guest_fail(g,"invalid mapping or memory limit exceeded");
    for (size_t i=0;i<g->nr;i++) {
        struct region *r=&g->regions[i];
        if (addr<r->base+r->size && r->base<addr+size)
            return guest_fail(g,"overlapping guest ranges");
    }
    unsigned char *p=calloc(1,(size_t)size);
    if (!p) return guest_fail(g,"allocation failed");
    g->regions[g->nr++]=(struct region){addr,size,perms,p};
    g->allocated+=(size_t)size;
    return 0;
}
static int push(struct guest *g,uint64_t value) {
    if (g->sp<8) return guest_fail(g,"stack overflow");
    unsigned char *p=guest_ptr(g,g->sp-8,8,GUEST_W);
    if (!p) return guest_fail(g,"stack overflow");
    g->sp-=8; put64(p,value); return 0;
}
static int init_stack(struct guest *g,int argc,char **argv,
                      uint64_t phdr,uint64_t phnum,uint64_t entry) {
    if (argc<1 || argc>1024) return guest_fail(g,"invalid argc");
    if (guest_map(g,GUEST_STACK_TOP-GUEST_STACK_SIZE,GUEST_STACK_SIZE,GUEST_R|GUEST_W)) return -1;
    uint64_t addresses[1024];
    g->sp=GUEST_STACK_TOP;
    for (int i=argc-1;i>=0;i--) {
        size_t n=strlen(argv[i])+1;
        if (n>g->sp-(GUEST_STACK_TOP-GUEST_STACK_SIZE))
            return guest_fail(g,"argument strings too large");
        g->sp-=n;
        void *p=guest_ptr(g,g->sp,n,GUEST_W);
        if (!p) return guest_fail(g,"argument strings too large");
        memcpy(p,argv[i],n); addresses[i]=g->sp;
    }
    /* Linux initial stack: argc, argv, NULL, empty envp, auxiliary vector. */
    uint64_t aux[][2]={{3,phdr},{4,56},{5,phnum},{6,GUEST_PAGE},{9,entry},{0,0}};
    size_t words=1+(size_t)argc+1+1+2*(sizeof aux/sizeof aux[0]);
    g->sp &= ~UINT64_C(15);
    if (words%2 && push(g,0)) return -1;
    for (size_t i=sizeof aux/sizeof aux[0]; i>0; i--)
        if (push(g,aux[i-1][1]) || push(g,aux[i-1][0])) return -1;
    if (push(g,0)||push(g,0)) return -1;
    for (int i=argc-1;i>=0;i--) if (push(g,addresses[i])) return -1;
    return push(g,(uint64_t)argc);
}
int guest_load(struct guest *g,const char *path,int argc,char **argv) {
    FILE *f=fopen(path,"rb");
    if (!f) return guest_fail(g,"cannot open ELF: %s",path);
    int rc=-1;
    unsigned char *b=NULL;
    if (fseek(f,0,SEEK_END)) { guest_fail(g,"cannot seek ELF"); goto out; }
    long length=ftell(f);
    if (length<64 || length>GUEST_MAX_MEMORY || fseek(f,0,SEEK_SET)) {
        guest_fail(g,"invalid ELF file size"); goto out;
    }
    size_t size=(size_t)length;
    b=malloc(size);
    if (!b || fread(b,1,size,f)!=size) { guest_fail(g,"ELF read failed"); goto out; }
    if (memcmp(b,"\177ELF",4)||b[4]!=2||b[5]!=1||b[6]!=1||
        getle(b+16,2)!=2||getle(b+18,2)!=183||getle(b+20,4)!=1||
        getle(b+52,2)!=64||getle(b+54,2)!=56) {
        guest_fail(g,"expected little-endian AArch64 ELF64 ET_EXEC"); goto out;
    }
    uint64_t entry=getle(b+24,8),off=getle(b+32,8),num=getle(b+56,2),phsize=num*56;
    if (!num||num>128||off>size||phsize>size-off) {
        guest_fail(g,"invalid program header table"); goto out;
    }
    uint64_t phdr=0;
    for (uint64_t i=0;i<num;i++) {
        const unsigned char *p=b+off+i*56;
        unsigned type=(unsigned)getle(p,4), flags=(unsigned)getle(p+4,4);
        if (type==2 || type==3) {
            guest_fail(g,"dynamic ELF and PT_INTERP are unsupported"); goto out;
        }
        if (type!=1) continue;
        uint64_t fo=getle(p+8,8),va=getle(p+16,8),fs=getle(p+32,8),ms=getle(p+40,8),align=getle(p+48,8);
        if (fs>ms || fo>size || fs>size-fo ||
            (align>1 && ((align&(align-1)) || ((va^fo)&(align-1)))) ||
            va>=GUEST_STACK_TOP-GUEST_STACK_SIZE ||
            ms>GUEST_STACK_TOP-GUEST_STACK_SIZE-va) {
            guest_fail(g,"invalid PT_LOAD"); goto out;
        }
        if (!ms) continue;
        if ((flags&(GUEST_W|GUEST_X))==(GUEST_W|GUEST_X)) {
            guest_fail(g,"writable executable segment unsupported"); goto out;
        }
        if (guest_map(g,va,ms,flags&7)) goto out;
        memcpy(guest_ptr(g,va,ms,0),b+fo,(size_t)fs);
        if (fo<=off && off-fo<=fs && phsize<=fs-(off-fo)) phdr=va+(off-fo);
    }
    if ((entry&3)||!guest_ptr(g,entry,4,GUEST_X)) {
        guest_fail(g,"entry not executable"); goto out;
    }
    if (!phdr) { guest_fail(g,"program headers not mapped"); goto out; }
    if (init_stack(g,argc,argv,phdr,num,entry)) goto out;
    g->pc=entry; g->stdio_open=7;
    rc=0;
out:
    free(b); fclose(f); return rc;
}
