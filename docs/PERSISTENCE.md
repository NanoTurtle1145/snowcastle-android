# 16 GiB 持久化 `/data`：分区方案与操作记录（v1.2.1）

> 2026-12-20 实机操作记录 · iPhone 6s Plus（N66m / 64 GB NAND）· iOS 15.8.4 + Dopamine（越狱 SSH）
> **这是高风险操作**：会修改主盘 GPT 并缩小 APFS 容器。请先读完、先备份；操作前保证电量充足、不要拔线。
> 方案来源与工具：[HoolockLinux docs — gdisk tutorial](https://github.com/hoolocklinux/docs/blob/master/tutorials/gdisk.md)、[support tools](https://github.com/hoolocklinux/docs/blob/master/tools/README.md)。

## 1. 为什么需要它

v1.2.0 的 `/data` 是 **tmpfs**（`androidboot.mount_userdata=tmpfs`），重启后 GPU 覆盖层、相机/Wi-Fi 模块、安装的 App 和设置全部丢失，每次开机都要重跑脚本。

v1.2.1 改用 **原生分区**：

- 在 iPhone 内部 NAND 上划出 64 MiB `metadata` + 15.9 GiB `userdata` 两个分区（GPT 类型 `8300`，名字即 `PARTNAME`）
- 启动参数改为 `androidboot.mount_userdata=std_parts`（`generic_init` 按 `PARTNAME` 匹配 `/metadata`、`/data`）
- `system`/`vendor`/`vendor_dlkm` 仍然从 `/private/preboot/android/*.img` 以文件方式挂载（`androidboot.mount_system=imgs`）
- iOS 的 APFS 容器（`nvme0n1p1`）每次启动都以 **只读（ro）** 方式挂载，Android 不会写它

结果：`/data` 与 `/metadata` 变成 ext4 分区，重启后 App、照片、设置、`/data/local/tmp` 全部保留。iOS 卷缩小到 43.6 GiB 后仍可正常启动、越狱；本机实测 iOS 侧仍剩约 22 GiB 可用。

## 2. 分区布局（修改前 → 修改后）

iPhone 6s Plus 64 GB（此机）：`/dev/disk0` = **15,625,000 扇区 × 4096 B = 59.6 GiB**，GPT 可用扇区 6..15,624,994。

| 分区 | 起始扇区 | 结束扇区 | 大小 | 类型 | 名称 | 用途 |
|---|---|---|---|---|---|---|
| **改前** p1 | 6 | 15624994 | 59.6 GiB | AF0A Apple APFS | Apple APFS | iOS 容器（唯一分区） |
| **改后** p1 | 6 | 11430690 | 43.6 GiB (46,820,085,760 B) | AF0A Apple APFS | `Container` | iOS 容器（UID 保持 `0BC4D521-D0ED-47A2-B66C-CC9160464A44`） |
| **改后** p2 | 11430691 | 11447074 | 64 MiB (67,108,864 B) | 8300 Linux filesystem | `metadata` | Android `/metadata`（ext4） |
| **改后** p3 | 11447075 | 15624994 | 15.9 GiB (17,112,760,320 B) | 8300 Linux filesystem | `userdata` | Android `/data`（ext4） |

- Android 合计 4,194,304 扇区 = **16.0 GiB**（p2 + p3）。
- 关键约束：p1 必须从扇区 6 开始、p2/p3 连续排到 15,624,994；p1 的 **唯一 GUID 必须保留**（iOS 靠它识别 APFS 容器）。
- 公式（同一块盘）：`p1_end = 15624994 - 16 GiB/4096`；`p2 = [p1_end+1, p1_end+16384]`；`p3 = [p2_end+1, 15624994]`；`resize_apfs` 目标字节 = `(p1_end - 6 + 1) × 4096`。

## 3. 准备

1. **iOS 已越狱**（Dopamine/palera1n rootless 均可），能 SSH：`iproxy 2222 22` + `ssh -p 2222 mobile@127.0.0.1`（`sudo` 需要时交互输入密码；默认 `alpine`）。
2. **工具**（iOS arm64 可执行）：`gdisk`、`resize_apfs`。来源：[hoolock-support-iphoneos.zip](https://nightly.link/hoolocklinux/docs/workflows/build/master/hoolock-support-iphoneos.zip)；本机备份在 `~/项目/backups/iphone-partition/`（`tools/gdisk`、`tools/resize_apfs`、`hoolock-support-iphoneos.zip`、两份 GPT 备份）。
   ```bash
   scp -P 2222 tools/gdisk tools/resize_apfs mobile@127.0.0.1:/tmp/
   ssh -p 2222 mobile@127.0.0.1 'chmod +x /tmp/gdisk /tmp/resize_apfs'
   ```
3. **备份**（强烈建议，两份都留到电脑上）：
   - GPT 主表原始字节：`sudo dd if=/dev/rdisk0 bs=4096 count=34 of=/tmp/gpt-primary-backup.bin`（34 扇区 = 139,264 B），再 `scp` 回主机。
   - gdisk 自带备份：`gdisk` 里 `b` → 输入备份文件名 → 备份文件，拷回主机。
   - iOS 数据：本方案只动 GPT/容器大小，**不格式化 APFS**；但任何分区操作都有风险，重要数据（照片、聊天记录）先自行备份。
   - 本机留档：`~/项目/backups/iphone-partition/gpt-primary-backup.bin`（`559888ee…`）、`gpt-gdisk-backup.bin`（`863d6cbe…`）。
4. **确认现状**（只读）：
   ```bash
   # iOS 上
   df -h / /private/var /private/preboot
   sudo /tmp/gdisk -l /dev/disk0      # 期望：15625000 sectors, 59.6 GiB, p1 6..15624994
   sudo /tmp/gdisk /dev/disk0         # 进交互后：p（打印）, i 1（详情）, q（退出，不写）
   ```
   期望看到：`Disk /dev/disk0: 15625000 sectors, 59.6 GiB`、`Sector size (logical): 4096 bytes`、`First usable sector is 6, last usable sector is 15624994`、`1  6  15624994  59.6 GiB  AF0A`。

## 4. 操作步骤（逐条执行，勿跳）

### 4.1 缩小 APFS 容器

```bash
# iOS 上执行；11,430,685 扇区 × 4096 = 46,820,085,760 字节
sudo /tmp/resize_apfs disk0s1 46820085760
```

- 大小必须 **4096 字节对齐**（`46820085760 % 4096 == 0`）。
- 运行期间文件系统会冻结、iOS 界面无响应，属正常；本机耗时约 **5–6 分钟**，等它退出（`resize_apfs` 返回）。
- 验证：`df -h /` 应显示约 **44 GiB** 容器（改前 60 GiB）；`/private/var` 仍可用。
- 失败/中断：不要继续改 GPT。重跑同一命令是幂等的（目标大小相同）；如果容器状态不明，从 4.3 的 gdisk 备份/原始 GPT 处理前先停下来评估。

### 4.2 用 gdisk 写入新 GPT（先 dry-run，再写）

在 iOS 上创建命令文件 `/tmp/gdisk_dry.cmd`（**逐行**，一行一个输入）：

```text
d
n
1
6
11430690
AF0A
n
2
11430691
11447074
8300
n
3
11447075
15624994
8300
c
1
Container
c
2
metadata
c
3
userdata
x
c
1
0BC4D521-D0ED-47A2-B66C-CC9160464A44
m
1
v
p
i
1
q
```

说明：
- `d` 删除原 p1（gdisk 不能原地改大小，只能删了重建）。
- `n 1`：起始 `6`、结束 `11430690`、类型 `AF0A`（Apple APFS）；`n 2`：`11430691..11447074`、`8300`（Linux filesystem）；`n 3`：`11447075..15624994`、`8300`。
- `c 1|2|3` 依次设置分区名 `Container` / `metadata` / `userdata`（`PARTNAME` 即来自这里，Android 靠它识别）。
- `x` 进专家菜单：`c 1 <GUID>` 恢复 p1 唯一 GUID；`m` → `1` 把**扇区对齐设为 1**（默认 2 扇区对齐会把 p2/p3 起始各后移 1 个扇区到 `11430692`/`11447076`；两种表都能用，但本文/实测用的是 `11430691`/`11447075`，请保持一致以便核对）。
- `v` 校验、`p` 打印、`i 1` 查看 p1 详情、`q` 退出（**不写盘**）。

执行 dry-run 并**人工核对**：

```bash
sudo /tmp/gdisk /dev/disk0 < /tmp/gdisk_dry.cmd
```

必须看到：

```text
Number  Start (sector)    End (sector)  Size       Code  Name
   1               6        11430690   43.6 GiB    AF0A  Container
   2        11430691        11447074   64.0 MiB    8300  metadata
   3        11447075        15624994   15.9 GiB    8300  userdata
```

以及 `Partition unique GUID: 0BC4D521-D0ED-47A2-B66C-CC9160464A44`、`Partition name: 'Container'`。
**若数字不对（例如 p2 起始 11430692），不要继续写**——检查命令文件（特别是 `m` 后面的对齐值）或对照 §5 接受默认对齐表。

确认无误后写入（把结尾的 `q` 换成 `w` + `Y`）：

```bash
sed '$ s/^q$/w\nY/' /tmp/gdisk_dry.cmd > /tmp/gdisk_write.cmd
sudo /tmp/gdisk /dev/disk0 < /tmp/gdisk_write.cmd
```

另开一个终端（或写完后再）复核：

```bash
sudo /tmp/gdisk -l /dev/disk0
sudo /tmp/gdisk /dev/disk0       # p、i 1；q 退出
ls -la /dev/disk0*               # 应出现 disk0s1s* 与 disk0s2? / 新分区节点
```

写入成功后 gdisk 会提示 `The operation has completed successfully.`。

### 4.3 重启 iOS 验证

```bash
sudo reboot   # 或长按电源+Home 重启
```

- 正常应重新进入 iOS（可能首次稍慢），iOS 仍可正常使用；`df -h /` 显示 44 GiB 容器。
- **务必确认 iOS 能正常启动/越狱后再进行下一步**；若 iOS 起不来，回滚 GPT（§5）并检查。
- 重启后 iOS 侧可能出现 `/dev/disk0s2`、`/dev/disk0s3` 之类的节点（或无节点，正常；Android 下会显示为 `nvme0n1p2`/`nvme0n1p3`）。
- 装回越狱 SSH（Dopamine 等）。

### 4.4 启动 Android，格式化两个新分区

用 **持久化 blob** 启动（不是 v1.2.0 的旧 blob）：

```bash
# 终端 1（DFU 后）
cd ~/项目/Work/hoolock-iphone5s/bin
sudo ./palera1n -l -p -k Pongo.bin
# 等 PongoOS 05ac:4141 出现后，终端 2：
sudo ./pongoterm
pongoOS> /send /home/nt/项目/android/v121-persist-log4-blob.bin
pongoOS> bootm
# 或使用 release 资产 m1n1-boot-n66m-orchard-persist.bin（字节相同）
```

> `v121-persist-log4-blob.bin`：bootargs `mount_userdata=tmpfs` → `std_parts`，加 `fbcon=nodefer`、`nbd.nbds_max=0`、`loglevel=4`；sha256 `e65c4d69b09a1867b89743c49ee3c628dfad294ac168fd9b816772d146ae7f4e`，25,529,545 B。

Android 起来后（`adb` 为 root）：

```bash
adb shell '
# 1) 确认内核看到的两个新分区与 PARTNAME
sgdisk -p /dev/block/nvme0n1
for p in nvme0n1p1 nvme0n1p2 nvme0n1p3; do
  echo "--- $p ---"; cat /sys/block/nvme0n1/$p/start /sys/block/nvme0n1/$p/size | tr "\n" " "; echo
  grep -E "^(DEVNAME|PARTNAME|PARTUUID)=" /sys/block/nvme0n1/$p/uevent
done
'
```

期望：`nvme0n1p2` → `PARTNAME=metadata`、`size=131072`（64 MiB）；`nvme0n1p3` → `PARTNAME=userdata`、`size=33423360`（15.9 GiB）。（`nvme0n1p1` 是 APFS，Android 以 `ro` 读，不需要格式化。）

```bash
# 2) 首次格式化（只做一次；已有数据后不要重复执行！）
adb shell '
mkfs.ext4 -F -b 4096 -L metadata /dev/block/nvme0n1p2
mkfs.ext4 -F -b 4096 -L userdata /dev/block/nvme0n1p3
# 3) 挂载读写自测（16K 页内核）
mkdir -p /data/local/tmp/t_meta /data/local/tmp/t_data
mount -t ext4 /dev/block/nvme0n1p2 /data/local/tmp/t_meta
mount -t ext4 /dev/block/nvme0n1p3 /data/local/tmp/t_data
echo persist-ok > /data/local/tmp/t_meta/.probe
echo persist-ok > /data/local/tmp/t_data/.probe
sync; cat /data/local/tmp/t_meta/.probe /data/local/tmp/t_data/.probe
e2fsck -fn /dev/block/nvme0n1p3 || true
rm -f /data/local/tmp/t_meta/.probe /data/local/tmp/t_data/.probe
umount /data/local/tmp/t_meta /data/local/tmp/t_data && rmdir /data/local/tmp/t_meta /data/local/tmp/t_data
'
```

> 若首次启动时 `generic_init` 已自动挂载 `/data`（它通常挂为 `rw`，`check,formattable`），上面的 `mkfs` 仍可在未挂载时执行；**已格式化/已有数据后绝不要再 `mkfs`**。

### 4.5 重启验收持久化

```bash
adb reboot    # 或回到 DFU 重新发 blob
# 等起来后
adb shell 'df -h /data; cat /proc/sys/kernel/random/boot_id; ls /data/local/tmp/'
```

- 重启前后 `boot_id` 应不同；先前写入的文件（或安装的 App、设置）应仍在；`df -h /data` 应显示约 15.9 GiB 的 ext4 分区。
- 若 `mount | grep ' /data '` 显示 `tmpfs` → 说明用的还是旧 blob（`mount_userdata=tmpfs`）或 vendor 不对。

## 5. 回滚 / 维护

- **保留**：`~/项目/backups/iphone-partition/gpt-primary-backup.bin`（原始 GPT 扇区 0..33 的 136 KiB）、`gpt-gdisk-backup.bin`（gdisk 完整备份）。重新刷 GPT 前先把它们存好。
- **回滚 Android 分区**（恢复单 APFS 分区）需要：删掉 p2/p3、把 p1 扩回 15,624,994、再 `resize_apfs disk0s1` 扩回原大小，并验证 APFS —— **风险高，Hoolock 工具对扩大容器的说明有限，不建议没有备份时尝试**；更稳妥的"回到原状"是从 iOS 备份/DFU 恢复。
- **iOS 升级/恢复会重写 GPT**：升级系统或刷 IPSW 后自定义分区通常消失，Android 数据也会丢；升级前备份 `/private/preboot/android` 与要保留的数据。
- **每次 Android 启动注意事项**：见 `KNOWN_ISSUES.md` 的「postboot.done」条目——当前版本 postboot 只跑一次；再次启动 Android 前先 `rm -f /data/postboot.done`（否则音频/Wi-Fi/相机模块不会自动加载；可作为一次性修复办法 `adb shell 'rm -f /data/postboot.done; setprop ctl.start vendor.snowcastle_postboot'`，但需注意别重复 insmod）。
- **iOS 与 Android 共存**：iOS 的 APFS 容器只读挂载（`ro,relatime,vol=5`），Android 不会修改 iOS 数据；但请勿在 Android 里对 `nvme0n1p1` 执行任何写操作。

## 6. 验证记录（2026-12-20，实机）

- 改前：`Disk /dev/disk0: 15625000 sectors, 59.6 GiB`，`p1 6..15624994`；`df` 60 GiB 容器。
- `resize_apfs disk0s1 46820085760`：约 5–6 分钟后完成；`/` 显示 44 GiB；`/private/preboot` 4% 已用。
- gdisk dry-run 与写入：`p` 输出与 §2 表一致；`i 1` 显示唯一 GUID `0BC4D521-D0ED-47A2-B66C-CC9160464A44`、名称 `Container`；写入后 `gdisk -l` 复核通过；重启 iOS 正常（44 GiB）。
- Android（16K 页）：`nvme0n1p2` `PARTNAME=metadata`（`size=131072`）、`nvme0n1p3` `PARTNAME=userdata`（`size=33423360`）；两者 `mkfs.ext4 -b 4096` 成功、挂载读写 `persist-ok`、`e2fsck -fn` 干净。
- `v121-persist-log4-blob.bin` 冷启动：`/data` 挂到 `nvme0n1p3`（ext4），`/metadata` 挂到 `nvme0n1p2`；重启后 App/设置/文件保留（见 `docs/FILMING.md` 的验收流程）。
- 失败的中间态（供排错）：只改 bootargs 为 `std_parts` 但未划分区时，`generic_init` 报 `CanQuitUeventd: Missing block device for android dir`（其实是启动日志被 `nbd0..nbd15` 刷屏顶掉，加 `nbd.nbds_max=0` 后可看清）；若划了分区但未格式化，`/data` 挂载失败、系统仍能起（会回退/报错）。
