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

12 月 27 日，独立测试程序通过 Mesa PowerVR 驱动枚举到 Apple A9，创建逻辑设备，向 GPU 队列提交 64 KiB 缓冲区复制任务，等待完成后逐字节核对。以下为真机串口输出节选。

```text
vk_probe: device=PowerVR Apple A9 api=1.2.366 driver=0x6863063 vendor=0x1010
vk_probe: vkQueueSubmit(copy 64KiB) -> 0
vk_probe: vkWaitForFences -> 0
vk_probe: copy verify: PASS bad=0 first=0
vk_probe: DONE OK
Snowcastle vk probe: exit status=0x0
```

这次验证覆盖了 Vulkan 设备创建、队列提交和数据回读。驱动仍处于测试阶段。**桌面当前使用软件渲染**，系统合成、应用渲染和长期稳定性需要分别验证。Android 上的 GPU 启用脚本仅适用于 Android。
