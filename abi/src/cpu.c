#include "guest.h"
#include <inttypes.h>

static uint64_t lowmask(unsigned n) { return n==64?UINT64_MAX:(UINT64_C(1)<<n)-1; }
static uint64_t sext(uint64_t n,unsigned bits) {
    uint64_t sign=UINT64_C(1)<<(bits-1);
    return (n^sign)-sign;
}
static uint64_t reg(struct guest *g,unsigned n,int sp) {
    return n==31?(sp?g->sp:0):g->x[n];
}
static void setreg(struct guest *g,unsigned n,uint64_t v,int sp,unsigned bits) {
    v &= lowmask(bits);
    if (n!=31) g->x[n]=v;
    else if (sp) g->sp=v;
}
static uint64_t loadle(const unsigned char *p,unsigned n) {
    uint64_t v=0; for (unsigned i=0;i<n;i++) v|=(uint64_t)p[i]<<(8*i); return v;
}
static void storele(unsigned char *p,unsigned n,uint64_t v) {
    for (unsigned i=0;i<n;i++) p[i]=(unsigned char)(v>>(8*i));
}
static int mem(struct guest *g,uint64_t addr,unsigned bytes,unsigned rt,int load) {
    unsigned char *p=guest_ptr(g,addr,bytes,load?GUEST_R:GUEST_W);
    if (!p) return guest_fail(g,"guest %s fault at %#" PRIx64,load?"read":"write",addr);
    if (load) setreg(g,rt,loadle(p,bytes),0,bytes==8?64:32);
    else storele(p,bytes,reg(g,rt,0));
    return 0;
}
static void flags(struct guest *g,uint64_t a,uint64_t b,uint64_t r,unsigned bits,int sub) {
    uint64_t mask=lowmask(bits),sign=UINT64_C(1)<<(bits-1);
    a&=mask; b&=mask; r&=mask;
    unsigned c=sub?a>=b:r<a;
    unsigned v=(((sub?(a^b):~(a^b))&(a^r))&sign)!=0;
    g->nzcv=((r&sign)?8:0)|(r?0:4)|(c?2:0)|v;
}
static int cond(struct guest *g,unsigned c) {
    unsigned f=g->nzcv; int n=!!(f&8),z=!!(f&4),carry=!!(f&2),v=!!(f&1),ok;
    switch(c>>1) {
    case 0: ok=z; break; case 1: ok=carry; break; case 2: ok=n; break;
    case 3: ok=v; break; case 4: ok=carry&&!z; break;
    case 5: ok=n==v; break; case 6: ok=!z&&n==v; break; default: return 1;
    }
    return (c&1)?!ok:ok;
}
static uint64_t shifted(uint64_t v,unsigned type,unsigned s,unsigned bits) {
    uint64_t mask=lowmask(bits); v&=mask;
    if (!s) return v;
    if (type==0) return (v<<s)&mask;
    if (type==1) return v>>s;
    if (type==2) return (v>>s)|((v>>(bits-1))?(mask^(mask>>s)):0);
    return ((v>>s)|(v<<(bits-s)))&mask;
}
static int step(struct guest *g) {
    uint64_t pc=g->pc,next=pc+4;
    const unsigned char *p=guest_ptr(g,pc,4,GUEST_X);
    if ((pc&3)||!p) return guest_fail(g,"instruction fetch fault");
    uint32_t w=(uint32_t)loadle(p,4);
    unsigned rd=w&31,rn=(w>>5)&31,rm=(w>>16)&31,bits=(w>>31)?64:32;
    if (w==0xd4000001) { /* svc #0, Linux syscall */
        guest_syscall(g);
    } else if (w==0xd503201f || w==0xd503241f || w==0xd503245f ||
               w==0xd503249f || w==0xd50324df || w==0xd503233f ||
               w==0xd50323bf) { /* NOP, BTI and PACIASP/AUTIASP hints on ARMv8.0 */
    } else if ((w&0x1f000000)==0x10000000) { /* ADR/ADRP */
        uint64_t imm=sext((((uint64_t)w>>5)&0x7ffff)*4+((w>>29)&3),21);
        setreg(g,rd,(w>>31)?((pc&~UINT64_C(4095))+(imm<<12)):(pc+imm),0,64);
    } else if ((w&0x1f800000)==0x12800000) { /* MOVN/MOVZ/MOVK */
        unsigned opc=(w>>29)&3,shift=((w>>21)&3)*16;
        uint64_t imm=((uint64_t)(w>>5)&65535)<<shift;
        if (opc==1||shift>=bits) goto unsupported;
        uint64_t v=opc==0?~imm:opc==2?imm:(reg(g,rd,0)&~(UINT64_C(65535)<<shift))|imm;
        setreg(g,rd,v,0,bits);
    } else if ((w&0x1f800000)==0x13000000) { /* SBFM/UBFM, common shift/extend aliases */
        unsigned op=(w>>29)&3,r=(w>>16)&63,s=(w>>10)&63;
        if (((w>>22)&1)!=(bits==64) || r>=bits || s>=bits || (op!=0&&op!=2))
            goto unsupported;
        uint64_t src=reg(g,rn,0)&lowmask(bits),v;
        unsigned width,top;
        if (s>=r) {
            width=s-r+1; top=width;
            v=(src>>r)&lowmask(width);
        } else {
            width=s+1; top=bits-r+width;
            v=(src&lowmask(width))<<(bits-r);
        }
        if (op==0 && ((src>>s)&1)) v|=~lowmask(top);
        setreg(g,rd,v,0,bits);
    } else if ((w&0x1f800000)==0x11000000) { /* ADD/SUB immediate, CMP alias */
        int sub=!!(w&(1u<<30)),s=!!(w&(1u<<29));
        uint64_t a=reg(g,rn,1),b=(w>>10)&4095;
        if (w&(1u<<22)) b<<=12;
        uint64_t r=sub?a-b:a+b;
        if (s) flags(g,a,b,r,bits,sub);
        setreg(g,rd,r,!s,bits);
    } else if ((w&0x1f200000)==0x0b000000) { /* ADD/SUB shifted register */
        int sub=!!(w&(1u<<30)),s=!!(w&(1u<<29));
        unsigned type=(w>>22)&3,amount=(w>>10)&63;
        if (type==3||amount>=bits) goto unsupported;
        uint64_t a=reg(g,rn,0),b=shifted(reg(g,rm,0),type,amount,bits),r=sub?a-b:a+b;
        if (s) flags(g,a,b,r,bits,sub);
        setreg(g,rd,r,0,bits);
    } else if ((w&0x1f000000)==0x0a000000) { /* logical shifted register, MOV alias */
        unsigned op=(w>>29)&3,amount=(w>>10)&63;
        if (amount>=bits) goto unsupported;
        uint64_t a=reg(g,rn,0),b=shifted(reg(g,rm,0),(w>>22)&3,amount,bits);
        if (w&(1u<<21)) b=~b;
        uint64_t r=(op==0||op==3)?a&b:op==1?a|b:a^b;
        r&=lowmask(bits);
        if (op==3) g->nzcv=((r>>(bits-1))?8:0)|(r?0:4);
        setreg(g,rd,r,0,bits);
    } else if ((w&0x3fe00c10)==0x3a400800 ||
               (w&0x3fe00c10)==0x3a400000) { /* CCMP/CCMN immediate or register */
        int sub=!!(w&(1u<<30));
        if (cond(g,(w>>12)&15)) {
            uint64_t a=reg(g,rn,0),b=(w&(1u<<11))?rm:reg(g,rm,0);
            flags(g,a,b,sub?a-b:a+b,bits,sub);
        } else g->nzcv=w&15;
    } else if ((w&0x3fe00800)==0x1a800000) { /* CSEL/CSINC/CSINV/CSNEG */
        uint64_t v;
        if (cond(g,(w>>12)&15)) v=reg(g,rn,0);
        else {
            v=reg(g,rm,0);
            if (w&(1u<<30)) v=~v;
            if (w&(1u<<10)) v++;
        }
        setreg(g,rd,v,0,bits);
    } else if ((w&0x7c000000)==0x14000000) { /* B/BL */
        if (w>>31) g->x[30]=next;
        next=pc+(sext(w&0x03ffffff,26)<<2);
    } else if ((w&0xff000010)==0x54000000) { /* B.cond */
        if (cond(g,w&15)) next=pc+(sext((w>>5)&0x7ffff,19)<<2);
    } else if ((w&0x7e000000)==0x34000000) { /* CBZ/CBNZ */
        if (!!(reg(g,rd,0)&lowmask(bits))==!!(w&(1u<<24)))
            next=pc+(sext((w>>5)&0x7ffff,19)<<2);
    } else if ((w&0x7e000000)==0x36000000) { /* TBZ/TBNZ */
        unsigned bit=((w>>31)<<5)|((w>>19)&31);
        if (((reg(g,rd,0)>>bit)&1)==((w>>24)&1))
            next=pc+(sext((w>>5)&0x3fff,14)<<2);
    } else if ((w&0xfffffc1f)==0xd61f0000 || (w&0xfffffc1f)==0xd65f0000 ||
               (w&0xfffffc1f)==0xd63f0000) { /* BR/RET/BLR */
        uint64_t target=reg(g,rn,0);
        if ((w&0xfffffc1f)==0xd63f0000) g->x[30]=next;
        next=target;
    } else if ((w&0x3f000000)==0x39000000) { /* LDR/STR unsigned immediate, integer */
        unsigned op=(w>>22)&3,n=1u<<(w>>30);
        if (op>1) goto unsupported;
        if (mem(g,reg(g,rn,1)+(uint64_t)((w>>10)&4095)*n,n,rd,op)) return -1;
    } else if ((w&0x3f200000)==0x38000000) { /* LDUR/STUR, pre/post-index */
        unsigned op=(w>>22)&3,mode=(w>>10)&3,n=1u<<(w>>30);
        uint64_t base=reg(g,rn,1),offset=sext((w>>12)&511,9);
        if (op>1||mode==2||(mode&&rn!=31&&rn==rd)) goto unsupported;
        if (mem(g,base+(mode==1?0:offset),n,rd,op)) return -1;
        if (mode) setreg(g,rn,base+offset,1,64);
    } else if ((w&0x3e000000)==0x28000000) { /* LDP/STP integer */
        unsigned op=w>>30,mode=(w>>23)&3,load=(w>>22)&1,rt2=(w>>10)&31;
        if ((op!=0&&op!=2)||!mode||(mode!=2&&rn!=31&&(rn==rd||rn==rt2))||
            (load&&rd==rt2)) goto unsupported;
        unsigned n=op==2?8:4;
        uint64_t base=reg(g,rn,1),off=sext((w>>15)&127,7)*n,addr=base+(mode==1?0:off);
        unsigned char *q=guest_ptr(g,addr,n*2,load?GUEST_R:GUEST_W);
        if (!q) return guest_fail(g,"guest pair access fault at %#" PRIx64,addr);
        if (load) { setreg(g,rd,loadle(q,n),0,n*8); setreg(g,rt2,loadle(q+n,n),0,n*8); }
        else { storele(q,n,reg(g,rd,0)); storele(q+n,n,reg(g,rt2,0)); }
        if (mode!=2) setreg(g,rn,base+off,1,64);
    } else if ((w&0x3f000000)==0x18000000) { /* LDR literal */
        unsigned op=w>>30;
        if (op>1) goto unsupported;
        if (mem(g,pc+(sext((w>>5)&0x7ffff,19)<<2),op?8:4,rd,1)) return -1;
    } else goto unsupported;
    g->pc=next; return 0;
unsupported:
    return guest_fail(g,"unsupported instruction %08" PRIx32,w);
}
int guest_run(struct guest *g,uint64_t limit) {
    for (uint64_t i=0;i<limit;i++) {
        if (g->exited) return 0;
        if (step(g)) return -1;
    }
    if (g->exited) return 0;
    return guest_fail(g,"instruction limit exceeded");
}
