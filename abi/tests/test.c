#include "linux_abi.h"
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
int main(void) {
    uint64_t a[6] = {0};
    assert(linux_abi_call(172, a) == getpid());
    assert(linux_abi_call(173, a) == getppid());
    assert(linux_abi_call(999999, a) == -38);
    a[0] = (uint64_t)-1;
    assert(linux_abi_call(57, a) == -9);
    int p[2];
    assert(pipe(p) == 0);
    char msg[] = "snowcastle", buf[sizeof msg] = {0};
    a[0] = p[1]; a[1] = (uintptr_t)msg; a[2] = sizeof msg;
    assert(linux_abi_call(64, a) == sizeof msg);
    a[0] = p[0]; a[1] = (uintptr_t)buf;
    assert(linux_abi_call(63, a) == sizeof msg);
    assert(memcmp(msg, buf, sizeof msg) == 0);
    assert(linux_abi_call(57, a) == 0);
    a[0] = p[1];
    assert(linux_abi_call(57, a) == 0);
    puts("ABI dispatch tests passed");
    return 0;
}
