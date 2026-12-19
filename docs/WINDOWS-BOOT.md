# Windows 原生启动 Android（Palera1nWin，不依赖 WSL）

> 目标：Windows 11 主机上**完全不用 WSL / Ubuntu / usbipd**，用 Windows 原生程序走完 DFU → PongoOS → m1n1/Android。
> 适用：iPhone 6s / 6s Plus（A9，checkm8）。
>
> **已经装了 WSL 的用户**：直接用 `boot-kit-linux.zip`（v1.2.0 release / S3 里的 `boot-kit-linux.zip`）走 WSL 方案更省事：`usbipd attach` → `sudo ./palera1n -l -p -k Pongo.bin` → `sudo ./pongoterm`；步骤和依赖见包内 `README.txt` 与 `FOR-TESTER-WINDOWS.md` 的「方案 A」。推镜像用 `push-images-wsl.sh`。WSL 里若没有 `iproxy`：`sudo apt install -y libusbmuxd-tools usbmuxd`（`iproxy` 在 `libusbmuxd-tools` 里）。本文的 no-WSL 方案适合不想装 WSL 或 WSL 不可用时。

## 原理

- **进 PongoOS**：Palera1nWin 自带的 `openra1n.exe` 是 **Windows 原生** 程序（MinGW + libusb），负责 checkm8 + 上传 PongoOS（`05AC:4141`）。它不依赖 WSL。
- **连 PongoOS**：`pongoterm` 只有 Linux 版；Windows 上用本仓库的 **`scripts/pongo_term_windows.py`**（纯 Python + ctypes + `libusb-1.0.dll`，消息协议与 pongoterm 相同：`/send <file>`、`bootm`）替代。
- Palera1nWin 的 GUI "Start Jailbreak" 会走 WSL 发越狱 payload，**我们不用它**；只借它的 `openra1n.exe` / `libusb-1.0.dll` / `zadig.exe`。

## 准备（一次性）

1. 下载 **Palera1nWin**（github: `pwnapplehat/Palera1nWin`，release `Palera1nWin-win-x64.zip`）解压，例如 `D:\Palera1nWin\`。
   - 需要：`toolchain\dist\openra1n-win\openra1n.exe`、`libusb-1.0.dll`；以及 `toolchain\` 里的 `zadig.exe`（装驱动）。
   - 不需要安装/配置 WSL、Ubuntu、usbipd；Setup 页提示 WSL 未安装可直接忽略。
2. 安装 **Python 3**（python.org，安装时勾选 Add to PATH）：只用到标准库 + ctypes。
3. 下载 `pongo_term_windows.py`（release 附件，或仓库 `scripts/` 里），放到任意目录。
4. 将 m1n1 boot blob（如 `m1n1-boot-n66m-orchard.bin` / `m1n1-boot-n71-6s.bin`）也放到本机。

## 步骤

### 1. 进入 DFU
1. 按住 **电源键 + Home 键** 约 10 秒（屏幕变黑）→ 松开电源键，**继续按住 Home 键** 约 10 秒 → 松开，屏幕全黑。
2. 设备管理器（或 UsbTreeView）应看到 `Apple Mobile Device (DFU Mode)`，USB ID **05AC:1227**。

### 2. 给 DFU 设备装 libusbK 驱动（第一次 / 驱动被改后）
用管理员权限运行 Palera1nWin 的 `zadig.exe`：
- Options → List All Devices
- 选 `Apple Mobile Device (DFU Mode)`（05AC:1227）
- 目标驱动选 **libusbK** → Replace Driver

（Palera1nWin 的 GUI 里的 DFU helper / `wdi-simple.exe` 做的也是这一步；装过一次通常不用重复。）
错误示例：`Wrong host driver before start — DFU was on VBoxUSB/usbipd stub instead of libusbK` → 说明没装好 libusbK。

### 3. openra1n.exe 进入 PongoOS（原生 Windows）
管理员 CMD / PowerShell：
```powershell
cd D:\Palera1nWin\toolchain\dist\openra1n-win
.\openra1n.exe
```
会依次输出 `Waiting for DFU mode device`、checkm8、`Booting pongoOS`、`pongoOS sent, should be booting`，然后退出。
设备重新枚举为 **PongoOS：05AC:4141**（USB 设备列表可见）。

### 4. 连接 PongoOS（pongo_term_windows.py，替代 pongoterm）
**PongoOS 出现后尽快**：
```powershell
python pongo_term_windows.py
```
- 脚本自动找 `libusb-1.0.dll`；找不到就设置：
  ```powershell
  set PONGO_LIBUSB_DLL=D:\Palera1nWin\toolchain\dist\openra1n-win\libusb-1.0.dll
  ```
- 如果报 `PongoOS 05ac:4141 not found`：用 `zadig.exe` 给 **05AC:4141** 设备装 **libusbK**（或 WinUSB），再运行脚本。
- 进入 `pongoOS> ` 后：
  ```
  /send D:\path\m1n1-boot-n66m-orchard.bin
  bootm
  ```
  `/send` 上传 blob，`bootm` 启动 m1n1；随后设备断开（USB 重新枚举为 m1n1/Android），脚本报错退出属正常。
- 也可以一次性发送（等价于 `pongo_send_windows.py`）：
  ```powershell
  python pongo_term_windows.py --boot D:\path\m1n1-boot-n66m-orchard.bin bootm
  ```

### 5. 等待 Android
等 40~90 秒，`adb devices` 出现设备即启动成功。
- 如果 Windows 不识别 Android 的 adb 接口：安装 Apple Mobile Device 驱动 / Google USB Driver；Palera1nWin GUI → Device 标签 → **Fix Windows Drivers** 可恢复默认 Apple 驱动（它也会移除 libusbK/WinUSB）。

## 常见问题

| 现象 | 处理 |
|---|---|
| `openra1n` 找不到设备 / ACCESS_VIOLATION | 重进 DFU；确认 05AC:1227 在 **libusbK** 上（zadig 重装）；直接插主板 USB 口、别用 hub |
| 找不到 `05AC:4141` | PongoOS 没起来（重进 DFU 再来）或 4141 不在 libusb 驱动上（zadig 装 libusbK/WinUSB） |
| `control upload-size failed` / `command failed: -4` | PongoOS 尚未就绪或已损坏：重进 DFU，`openra1n` 与 `pongo_term_windows.py` 分两步执行（不要脚本里连续做） |
| 找不到 `libusb-1.0.dll` | 设置 `PONGO_LIBUSB_DLL` 或复制到脚本同目录 |
| 想回 iOS | 长按电源+Home 强制重启；再按正常开机 |

## 注意

- 此流程只用到 `openra1n.exe` 一个原生工具 + Python 脚本；**不启动/不配置 WSL**。
- `pongo_term_windows.py` 需要管理员权限（USB 设备访问）；`openra1n.exe` 同。
- 该流程在 6s Plus (n66m) 上验证过（Linux pongoterm 同协议）；Windows 原生路径的 `pongo_term_windows.py` 与 `pongo_send_windows.py` 协议一致。
