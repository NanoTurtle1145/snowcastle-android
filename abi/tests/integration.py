"""Exercise the actual ELF loader, CPU and syscall boundary together."""
from pathlib import Path
import os
import struct
import subprocess
import tempfile

build = Path(__file__).resolve().parents[1] / "build"
runner = Path(os.environ.get("SNOWABI_RUNNER", str(build / "snowabi"))).resolve()
hello = build / "hello.elf"

def run(path, *args, data=b"", status=0, output=None, error=None):
    result = subprocess.run([str(runner), str(path), *args], input=data,
                            capture_output=True, timeout=5)
    assert result.returncode == status, (str(path), result.returncode, result.stderr)
    if output is not None:
        assert result.stdout == output, result.stdout
    if error is not None:
        assert error.encode() in result.stderr, result.stderr

run(hello, "X", data=b"A", status=7, output=b"hello from AArch64 Linux\n")
run(hello, "Y", status=99, output=b"")
run(hello, "X", data=b"B", status=99, output=b"")
run(build / "cprog.elf", output=b"freestanding C OK\n")
run(build / "semantics.elf", output=b"")

original = hello.read_bytes()
entry, phoff = struct.unpack_from("<QQ", original, 24)
phnum = struct.unpack_from("<H", original, 56)[0]
loads = [phoff + 56 * i for i in range(phnum)
         if struct.unpack_from("<I", original, phoff + 56 * i)[0] == 1]
executable = next(p for p in loads if struct.unpack_from("<I", original, p + 4)[0] & 1)
fileoff, vaddr = struct.unpack_from("<QQ", original, executable + 8)
insn = fileoff + entry - vaddr
with tempfile.TemporaryDirectory() as tmp:
    path = Path(tmp) / "mutated.elf"

    def malformed(offset, fmt, val, error):
        b = bytearray(original)
        struct.pack_into(fmt, b, offset, val)
        path.write_bytes(b)
        run(path, status=125, error=error)

    path.write_bytes(b"not an ELF")
    run(path, status=125, error="invalid ELF file size")
    malformed(18, "<H", 62, "expected little-endian AArch64")
    malformed(16, "<H", 3, "ET_EXEC")
    malformed(32, "<Q", (1 << 64) - 1, "invalid program header")
    malformed(executable, "<I", 3, "PT_INTERP")
    malformed(executable + 32, "<Q", (1 << 64) - 1, "invalid PT_LOAD")
    malformed(executable + 4, "<I", 7, "writable executable")
    malformed(24, "<Q", 0x1234, "entry not executable")
    malformed(insn, "<I", 0, "unsupported instruction")
    malformed(insn, "<I", 0xd61f03e0, "instruction fetch fault")  # br xzr
    malformed(insn, "<I", 0x14000000, "instruction limit exceeded")  # b .
print("15 integration checks passed")
