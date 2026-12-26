#include "linux_abi.h"
#include <errno.h>
#include <stdint.h>
#include <unistd.h>

/* Linux errno numbers differ from Darwin. Unknown errors use EIO. */
static int linux_errno(int e) {
    if (e == EPERM) return 1;
    if (e == ENOENT) return 2;
    if (e == ESRCH) return 3;
    if (e == EINTR) return 4;
    if (e == EIO) return 5;
    if (e == EBADF) return 9;
    if (e == EAGAIN) return 11;
    if (e == ENOMEM) return 12;
    if (e == EACCES) return 13;
    if (e == EFAULT) return 14;
    if (e == EINVAL) return 22;
    if (e == ENFILE) return 23;
    if (e == EMFILE) return 24;
    if (e == ENOSPC) return 28;
    if (e == EPIPE) return 32;
    if (e == ENOSYS) return 38;
    return 5;
}

int64_t linux_abi_call(uint64_t nr, const uint64_t args[6]) {
    ssize_t result;
    switch (nr) {
    case 63: /* read */
        result = read((int)args[0], (void *)(uintptr_t)args[1], (size_t)args[2]);
        break;
    case 64: /* write */
        result = write((int)args[0], (const void *)(uintptr_t)args[1], (size_t)args[2]);
        break;
    case 57: /* close */
        result = close((int)args[0]);
        break;
    case 172: /* getpid */
        return (int64_t)getpid();
    case 173: /* getppid */
        return (int64_t)getppid();
    default:
        return -38; /* ENOSYS */
    }
    return result < 0 ? -(int64_t)linux_errno(errno) : (int64_t)result;
}
