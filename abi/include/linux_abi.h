#ifndef SNOWCASTLE_LINUX_ABI_H
#define SNOWCASTLE_LINUX_ABI_H
#include <stdint.h>
/* Linux AArch64 syscall number and six raw argument registers.
 * Returns a Linux-style result (negative errno on failure).
 * Pointers must refer to valid memory in the calling process.
 */
int64_t linux_abi_call(uint64_t nr, const uint64_t args[6]);
#endif
