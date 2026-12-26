/* Compiled freestanding C, using real Linux AArch64 syscall ABI. */
static long call(long nr, long a, long b, long c) {
    register long x8 __asm__("x8") = nr;
    register long x0 __asm__("x0") = a;
    register long x1 __asm__("x1") = b;
    register long x2 __asm__("x2") = c;
    __asm__ volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2) : "memory", "cc");
    return x0;
}
static volatile long values[4];
__attribute__((noreturn)) void _start(void) {
    for (long i=0;i<4;i++) values[i]=i+3;
    long sum=values[0]+values[1]+values[2]+values[3];
    static const char msg[]="freestanding C OK\n";
    long r=call(64,1,(long)msg,sizeof(msg)-1);
    call(93, (sum==18 && r==sizeof(msg)-1)?0:1,0,0);
    __builtin_unreachable();
}
