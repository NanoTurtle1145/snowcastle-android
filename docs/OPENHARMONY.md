# OpenHarmony 7.0 在 iPhone 6s 系列上的移植

[返回项目首页](../README.md) · [在 Pages 查看双机实拍](https://snowcastle.nanoturtle.cn/#openharmony) · [OpenHarmony 社区](https://www.openharmony.cn/)

2026 年 12 月 26 日，iPhone 6s（N71）和 iPhone 6s Plus（N66m）都已进入桌面并打开系统设置。两台设备的「关于本机」均显示 **OpenHarmony 7.0.0.39 (26)**。页面下方的「型号名称」仍显示默认值 `OpenHarmony 3.2`，软件版本以顶部版本号为准。

<p align="center">
  <a href="img/ohos-pair.jpg"><img width="50%" src="img/ohos-pair.jpg" alt="左侧 iPhone 6s 和右侧 iPhone 6s Plus 的关于本机页面"></a>
  <a href="img/ohos-about.jpg"><img width="37.5%" src="img/ohos-about.jpg" alt="从 iPhone 6s Plus 显示缓冲区采集的 1080 × 1920 原始画面"></a>
</p>

> [!NOTE]
> 这里记录实验构建的真机结果。仓库尚未发布 OpenHarmony 安装包。Android 的分区指南、引导文件和镜像不适用于本实验。

## 从 16 KiB 内存页到系统桌面

两款手机都搭载 Apple A9 和 2 GB 内存。实测方案使用 OrchardLinux 7.3 的 16 KiB 页内核。先在 ARM64 QEMU 上分别用 4 GiB 和 2 GiB 内存验证桌面，再把系统镜像放到真机上测试。

| 环节 | 遇到的问题 | 实测处理方式 |
| --- | --- | --- |
| 用户态加载 | 部分 ELF 文件按 4 KiB 布局，16 KiB 页下加载失败 | 对需要调整的只读段补齐文件偏移，保留原虚拟地址布局，配合启动入口和 musl 兼容修改 |
| 本地存储 | 系统需要从 iPhone 内置存储读取多份镜像 | 通过 NVMe 访问存储，只读挂载 APFS，再用 loop 设备挂载系统镜像。早期验证也用过 USB NBD |
| 显示 | 实际显示控制器和框架预期的 DRM 编号不一致 | 按驱动识别 ADBE 显示节点，单独保留 PowerVR 渲染节点 |
| 系统应用安装 | 桌面所需的应用包未能全部安装 | 在首次成功的 N66m 测试中，为 RAM 中的 1 GiB ext4 数据卷配置 131072 个 inode，最终安装 42 个包 |

## 一次完整的 N66m 启动

以下时间取自 12 月 26 日首次进入桌面的串口记录，按内核启动后的秒数排列。它们是单次观测值，不能代表另一款机型的启动速度。

| 时间 | 日志事件 | 含义 |
| ---: | --- | --- |
| 15.83 s | `composer_host.ready` | 显示合成服务就绪 |
| 17.41 s | `renderservice.ready` | 渲染服务就绪 |
| 18.93 s | `appfwk.ready` | 应用框架就绪 |
| 29.74 s | `appspawn.started` | 应用孵化服务启动 |
| 33.78 s | `bms.main.bundles.ready` | 核心应用包就绪 |
| 36.44 s | `launcher.ready` | 桌面报告就绪 |
| 41.33 s | `init.sceneboard.finish` | SceneBoard 完成初始化 |

## PowerVR 与 Vulkan

**iPhone 6s Plus（N66m）已启用实验性桌面硬件加速。** 目前只在这台设备上核实了渲染路径。iPhone 6s（N71）已进入桌面，GPU 状态待单独验证。

### 从 Vulkan 到系统渲染服务

12 月 27 日，独立测试程序通过 Mesa PowerVR 驱动枚举到 Apple A9，创建逻辑设备，向 GPU 队列提交 64 KiB 缓冲区复制任务，等待完成后逐字节核对。以下为真机串口输出节选。

```text
vk_probe: device=PowerVR Apple A9 api=1.2.366 driver=0x6863063 vendor=0x1010
vk_probe: vkQueueSubmit(copy 64KiB) -> 0
vk_probe: vkWaitForFences -> 0
vk_probe: copy verify: PASS bad=0 first=0
vk_probe: DONE OK
Snowcastle vk probe: exit status=0x0
```

接入系统 EGL 和 GLES 库后，Mesa Zink 将 OpenGL ES 调用转换为 Vulkan 命令，交给 PowerVR 驱动执行。在 6s Plus 上，我们确认了两件事。

- 系统渲染进程 `render_service` 加载了 `libvulkan_powervr_mesa.so`，打开了 `/dev/dri/pvr-renderD128`。复核时，进程的文件描述符信息显示 `drm-driver: powervr`。
- 使用系统 EGL 的测试程序识别到 PowerVR Apple A9，64 × 64 的离屏绘制通过。对共享显示缓冲区的像素回读仍有问题。

```text
egl_zink_probe: GL_RENDERER=zink Vulkan 1.2(PowerVR Apple A9 (IMAGINATION_OPEN_SOURCE_MESA))
egl_zink_probe: GL_VERSION=OpenGL ES 3.1 Mesa 27.0.0-devel (git-2a51d26784)
egl_zink_probe: pbuffer_draw PASS (64x64 expect=64,128,191,255)
egl_zink_probe: dmabuf_adbe_glReadPixels FAIL bad=4096/4096 first=(0,0) got=(0,0,0,0) expect=(32,191,96,255)
egl_zink_probe: dmabuf_adbe PASS
egl_zink_probe: DONE FAIL
```

DMA-BUF 测试中，`glReadPixels` 读出的 4096 个像素均不符合预期，整项测试仍判为失败。尚未测量桌面帧率增益、功耗或长期稳定性。Android 的 GPU 启用脚本不适用于这套 OpenHarmony 构建。

## 应用实测

12 月 27 日，我们通过 HDC 在 6s Plus 上安装并启动了两个 HAP。

| 应用 | 真机结果 |
| --- | --- |
| 2048 1.0.0 | 已进入游戏，手指滑动可合并数字方块 |
| Snowcastle Store 0.1.0 | 已进入前台并显示离线目录，收录 7 款应用。在线安装和自动更新尚未接入 |

这两项记录验证了安装、启动和界面交互，未逐个检测应用内部的渲染后端。

[移植手记 · 他看着我们长大，我陪他点亮了一台旧手机](https://snowcastle.nanoturtle.cn/field-notes.html)
