# 内核构建（OrchardLinux + 原包 config）

原包内核 `Image.73gpu` 由 **OrchardLinux** 源码树（HoolockLinux 的衍生分支）以 7.3.0-rc1 为基线构建。这里保存了复现所需的全部输入：

| 文件 | 说明 |
|---|---|
| `orchard-orig.config` | 从原包内核 IKCONFIG 提取的完整 config（5,833 个符号） |
| `ramdisk-gpu.cpio` | 内建 initramfs（5,495,296 B，sha256 `cdba7d00…`，与运行中原包内核内嵌的那份逐字节一致） |
| `fs-apfs.tar.gz` | `fs/apfs`（linux-apfs-rw），Orchard 树不带 APFS 源码 |
| `orchard-m1n1.bin` | OrchardLinux/m1n1（1,327,104 B，commit 1d34b93，注入 `apple,ecid`/`apple,aop-target`/触摸校准） |
| `bootargs.bin` | 原包 bootargs（759 B，sha256 `d00b45fb…`） |
| `build-orchard.sh` | 下载 Orchard 源码 → 加 APFS → 改 3 项 config → 编 Image + dtbs |
| `pack-blob.sh` | m1n1 + bootargs + dtb + Image → `m1n1-boot-n66m-orchard.bin` |

## 步骤

```bash
# 1. 编译（工具链用 LineageOS 的 clang-r547379，LLVM=1）
./build-orchard.sh

# 2. 打包 blob（默认用新编的 s8003-n66m.dtb）
./pack-blob.sh

# 3. 刷入：DFU → palera1n → pongoterm
#    /send m1n1-boot-n66m-orchard.bin ; bootm
```

## 和原包 config 的差异（仅 7 个工具链特性符号）

- `CONFIG_AS_VERSION`、`CONFIG_CLANG_VERSION`、`CONFIG_CC_VERSION_TEXT`、`CONFIG_LLD_VERSION`、`CONFIG_PAHOLE_VERSION`、`CONFIG_RUSTC_*`（clang 版本不同，olddefconfig 自动更新）
- 主动修改 3 项：`INITRAMFS_SOURCE`、`LOCALVERSION="+"`、`APFS_FS=y`（Orchard 树无 APFS 源码，已补入）
- `ARM64_LSUI`/`CC_HAS_*`/`LD_CAN_USE_KEEP_IN_OVERLAY` 等新工具链特性在 clang 20 中不存在

## 关键点

- **dtb 必须用 Orchard 树自己编的**：新版 h9p 驱动按 `apple,s8003-pcie` + `phy-ip` reg 解析（原包 9 月旧 dtb 是 `apple,s8000-pcie` 且无 `phy-ip` → NVMe I/O error）
- 新 dtb 自带相机节点：`isp@205b00000`（status okay、cam-avdd/cam-avdd2/cam0 供电、rear/front shutdown GPIO、strobe、pinctrl、firmware-name、platform-id=0x82）、`dart_isp`
- 构建后 `uname -r` = `7.3.0-rc1+`，与 v1.1.0 的 `vendor/mods` 模块 vermagic 一致
- Image 大小：24,160,768 B（原包 24,093,184 B）
