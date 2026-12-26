# Snowcastle Linux ABI 实验

目标是研究在现有 XNU/Darwin 宿主上运行 AArch64 Linux/Android 用户空间的可行性。
本目录与原来的 PongoOS/m1n1/OrchardLinux 启动流程独立，不修改 iOS 系统卷，
也不依赖 FakeFS。

## 当前状态

已完成 ELF 到系统调用的端到端实验。snowabi 目前是用 C11 编写的
单进程指令解释器，宿主可以是 x86_64 或 ARM64。它使用独立的 guest 地址
空间，所有访存先检查区域边界及 R/W/X 权限，再映射到宿主分配的普通数据内存。
解释器处理 guest 的 SVC #0，将 Linux AArch64 x8/x0–x5 接口转成宿主 POSIX 调用。
未执行宿主上的 guest 机器码，没有 JIT，也没有把 Linux SVC 直接交给 XNU。

### 组件

| 文件 | 职责 |
|---|---|
| src/elf.c | ELF64 LE AArch64 ET_EXEC 加载、PT_LOAD、BSS 清零、初始栈、有限 auxv |
| src/cpu.c | 部分 ARMv8.0 AArch64 整数指令、标志位、访存、控制流和 SVC 解释 |
| src/guest_syscall.c | guest 指针验证、虚拟标准文件描述符状态、系统调用分发 |
| src/linux_abi.c | 宿主 POSIX 操作及 Linux errno 映射 |
| src/main.c | CLI、错误报告、退出状态和执行步数上限 |

初始栈包含 argc、argv、空 envp 和 AT_PHDR、AT_PHENT、AT_PHNUM、
AT_PAGESZ（16384）、AT_ENTRY、AT_NULL。栈按 16 字节对齐。模拟内存默认最多
64 MiB，栈为 1 MiB，指令执行上限 1000 万步（阻塞的宿主 read 不受该上限约束）。
不接受动态 ELF、ET_DYN、重叠的 PT_LOAD 或 W+X 段。仅实现单区域连续访存。
指令解码只支持显式实现的编码。BTI 与 PACIASP/AUTIASP 按 ARMv8.0 HINT 处理，
没有模拟指针认证或 BTI 保护。未实现 SIMD/NEON、异常、线程及动态链接器。
这是实验运行器，并非完整 CPU 模拟器或安全沙箱，只建议运行自建的测试 ELF。

系统调用（Linux AArch64 编号）：read(63)、write(64)、close(57)、
getpid(172)、getppid(173)、exit(93)、exit_group(94)。
未知系统调用返回 -ENOSYS。guest 只能使用继承的 0/1/2 文件描述符，
close 只修改 guest 的文件描述符状态，getpid/getppid 返回宿主进程信息。
目前 errno 映射不完整，未映射错误返回 -EIO。

## 构建与运行

在本目录运行（需要 C 编译器、Clang、LLD 和 Python 3）：

```sh
make test
printf A | ./build/snowabi ./build/hello.elf X
./build/snowabi ./build/cprog.elf
./build/snowabi ./build/semantics.elf
```

预期第一份 ELF 输出 `hello from AArch64 Linux`，退出码 7（测试值）。
第二份输出 `freestanding C OK`，退出码 0。第三份验证栈、auxv、整数运算、
访存权限及虚拟 fd，正常时无输出，退出码 0。

已有 Android NDK 时可验证实际 NDK 产物：

```sh
make ndk-test NDK_CC=/path/to/ndk/toolchains/llvm/prebuilt/linux-x86_64/bin/aarch64-linux-android35-clang
make bionic-probe NDK_CC=/path/to/ndk/toolchains/llvm/prebuilt/linux-x86_64/bin/aarch64-linux-android35-clang
```

ndk-test 为无 libc 的 Android NDK freestanding ELF，现已通过。
bionic-probe 连接完整静态 Bionic，是用于定位缺失功能的实验，预期当前失败，
不是 test 的一部分。

## 验证记录（Linux x86_64）

- cc 和 Clang 分别编译运行器，均通过集成测试。
- 原始 syscall 分发单元测试与 15 项 ELF 集成测试均通过。
- ARM64 Linux 汇编、freestanding C 和 Android NDK r29/API 35 freestanding C 均通过。
- AddressSanitizer / UndefinedBehaviorSanitizer 集成测试通过。当前执行环境不支持
  LeakSanitizer 的线程检查，运行 ASan 时禁用了泄漏检测。
- NDK r29/API 35 静态 Bionic ELF 已成功加载并执行到 __libc_init，
  在 0x21b144 的 MOVI v0.2d, #0（编码 6f00e400）处停止。
  这只是第一个尚未实现的指令，不意味着补齐 NEON 后 Bionic 就一定能初始化。
- 本地 LineageOS snowcastle 产物的 system/bin/toybox 使用
  /system/bin/linker64 作为 PT_INTERP，依赖动态 ELF 加载。

## iOS 设备验证

已在 Linux 工作站找到 ios_nougat_port 中的 iPhoneOS 15.6 SDK，并通过
Clang / LLD 交叉编译了 iOS 15.0+ 的 ARM64 Mach-O。二进制带有 ad-hoc
签名（LC_CODE_SIGNATURE），仍需手机已有的执行授权；不能据此假定普通 iOS
或任意越狱环境都允许直接运行。构建命令：

```sh
make ios IOS_SDK="$HOME/项目/ios_nougat_port/theos/sdks/iPhoneOS15.6.sdk"
```

自动化工作环境无法访问 USB；以下真机验证由用户在可访问 USB 的 Linux
本机终端、通过设备已有 SSH 服务完成：

```sh
./tests/iphone6s-smoke.sh
```

默认使用 mobile 用户及设备 SSH 端口 22，并自动选择本地空闲端口。可通过
IOS_SSH_USER、IOS_SSH_DEVICE_PORT、IOS_SSH_LOCAL_PORT 配置。脚本仅在远端确认
机型为 iPhone8,1（优先使用 `sysctl -n hw.machine`，不可用时使用 `uname -m`）后，
将四个测试产物传到 SSH 用户家目录下唯一的临时目录（默认），
先无参数启动 Mach-O（预期打印 usage 并返回 125），再运行三项 guest 测试并清理。
不会修改系统卷。可通过 `IOS_SSH_TEST_LOCATION=tmp` 显式选择 /tmp 进行对比。

### 真机通过记录（2026-12-26）

- iPhone 6s（iPhone8,1，A9/S8000），Darwin 21.6.0、XNU 8020.241.44~1。
- 越狱环境：Dopamine rootless；SSH 用户：mobile。
- 家目录暂存位置：`/var/jb/var/mobile/.snowabi.XXXXXX`。
- 原生 Mach-O 无参数探针：打印 usage，退出 125，符合预期。
- `hello.elf`：输出 `hello from AArch64 Linux`，退出 7，符合预期。
- `cprog.elf`：输出 `freestanding C OK`，通过。
- `semantics.elf`：退出 0，通过。
- USB SSH、传输、宿主启动、静态 ELF 加载、已实现的指令及 syscall 测试均通过。

排错记录：`/tmp` 下的原生启动曾返回 137（SIGKILL）；真机 syslog 确认 Sandbox
拒绝 zsh 对 `/private/var/tmp/snowabi.*/snowabi-ios` 的 `process-exec*`。
本机 Mach-O 的 ad-hoc CodeDirectory SHA-256 页哈希 13/13 匹配。
将暂存位置改为 SSH 用户家目录后，同一二进制通过全部测试，未修改签名或系统安全策略。
此结果仅覆盖上述设备与已有越狱环境，并不证明其他 iOS 环境均可执行。

在本机另一终端捕获日志，再复现：

```sh
idevicesyslog --no-colors | grep --line-buffered -Ei 'snowabi|amfi|amfid|codesign|dyld|jetsam'
```

也可只复制运行器相关的崩溃报告（`-k` 保留设备原件）：

```sh
mkdir -p /tmp/snowabi-crashes
idevicecrashreport -k -f snowabi-ios /tmp/snowabi-crashes
```

## 后续顺序

1. [已完成] 在 iPhone 6s 上验证 iOS 命令行运行器与三项 freestanding ELF 测试。
2. 在完善内存抽象的基础上增加 SIMD、TLS、mmap/munmap/mprotect/brk、
   getrandom、时间、信号及 auxv；逐步推进静态 Bionic 启动。
3. 研究动态 ELF、PIE、重定位及 Android linker64 启动，尝试 Toybox。
4. 评估原生执行或动态二进制翻译后端。保留当前解释器作为参考实现与测试。
5. 研究多线程、futex、Binder 和 Android 系统服务等。图形及硬件服务另行适配。
