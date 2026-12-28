# MacMonitor

macOS 双行菜单栏监控工具。使用 Swift、AppKit 和小型原生硬件读取模块。无需安装 Stats 或 macmon，也不需要管理员权限。数据留在本机。

![深色菜单栏实测](Design/Dark.png)

![浅色菜单栏实测](Design/Light.png)

两个截图使用同一轮真实采样。完整布局宽 360 pt，高 22 pt。启动后每秒更新一次，折线保存最近 35 个读数，首次差分采样前显示短横线。

| 分组 | 上排 | 下排 |
| --- | --- | --- |
| CPU | 最高温度、CPU 功耗 | 使用率曲线、百分比 |
| GPU | 最高温度、GPU 功耗 | 使用率曲线、百分比 |
| 系统 | 内存压力圆点，绿、橙、红 | 整机功耗 |
| 磁盘 | R 读取 | W 写入 |
| 网络 | ↑ 上传 | ↓ 下载 |

温度文字按整机热状态使用默认文字色、黄、橙、红。它表示系统热压力，不能用于推算降频比例。磁盘及网络速率使用十进制单位。

## 本地构建

需要 macOS 14 及以上和 Swift 6 工具链。硬件采集主要在 M5 MacBook Air、macOS 27.3.1 上验证。

```sh
swift test
./build-app.sh
open .build/MacMonitor.app
```

构建脚本生成本地临时签名的应用，未做 Apple 公证。可将应用复制到 ~/Applications。应用不显示 Dock 图标，不自动配置开机启动。

## 操作

- 点击菜单栏读数查看本轮详情，勾选需要的分组，至少保留一组。分组选择会保存在本机。
- 完整布局在刘海任一侧都可以展示。系统分配的位置越界或横跨刘海时会显示波形图标并打开实时预览。可关闭预览，通过菜单的“预览完整布局”或再次打开应用来恢复。
- 腾出空间后选择“重新尝试展开”。退出 Stats 时会自动尝试展开。应用不会更改其他工具的配置。
- 点击菜单中的“退出 MacMonitor”结束采集。

## 命令行

```sh
swift run mac-monitor             # 约一秒后输出一条 JSON
swift run mac-monitor --stream    # 连续输出，每秒一条
swift run mac-monitor --watch     # 仅在首次启动和整机热状态变化时输出
```

JSON 中的速率为字节每秒，温度为摄氏度，功耗为瓦，使用率范围 0–100。暂不可用的可选字段省略。cpuPowerSource 与 gpuPowerSource 标明实际使用的数据源。

## 采集方式及限制

- CPU 取 Mach HOST_CPU_LOAD_INFO 的非空闲时间占比，包括 nice。GPU 从 IOAccelerator 的 PerformanceStatistics 获取设备使用率。
- macOS 27 的 AppleT8142CLPC 驱动优先读取 CLPC 的 CPU/GPU 能量差，按实际经过时间换算功率。其他驱动或读数缺失时尝试 Energy Model，对部分系统可能出现零值或尖峰。
- SMC PSTR 直接读取整机功耗。温度取 M5 对应的 CPU、GPU 有效测点在本轮的最大值。其他型号未启用温度映射。IOReport、SMC 和驱动字段依赖系统实现，系统升级后可能失效。
- 热状态使用 ProcessInfo.thermalState，内存压力使用 kern.memorystatus_vm_pressure_level，配合系统通知。
- 磁盘按 IOBlockStorageDriver 聚合，包含外接盘，排除识别到的磁盘映像。网络取主 en 接口，VPN 场景尝试回退到一个物理服务。多网卡场景不会合计所有流量。
- 唤醒后重建基线。网络切换、磁盘重新连接时不沿用原设备的累计值。

## 参考

CLPC 通道定义和 SMC 读取参考 [macmon 0.12.3](https://github.com/vladkens/macmon/tree/v0.12.3)，温度测点及其他采集方式参考 [Stats 3.1.5](https://github.com/exelban/stats/tree/v3.1.5)。对应许可见 [ThirdParty](ThirdParty)。原始布局草图见 [MenuLayouts.png](MenuLayouts.png)，实际实现采用 A 版。
