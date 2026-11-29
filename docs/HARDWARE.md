# 硬件与分区

## 机型

| 项目 | 值 |
| --- | --- |
| 名称 | Lenovo Xiaoxin Pad Pro 13 |
| 型号 | TB376FC |
| 代号 | malbec |
| SoC | Qualcomm Snapdragon 8s Gen 4（SM8735P，平台 sun） |
| 屏幕 | 13" LCD，3504 x 2190，144 Hz，360 dpi |
| 电池 | 10200 mAh，45 W |
| 尺寸/重量 | 296 x 191 x 6.2 mm，581 g |
| 触摸 | Novatek SPI（nvt_touch），指/笔输入设备 NVTCapacitiveTouchScreen / NVTCapacitivePen |
| 系统 | 原厂 ZUXOS 2.0.10.485（Android 15），目标移植 HyperOS 3 |

## boot / recovery

| 镜像 | header | kernel | ramdisk（压缩） | 说明 |
| --- | --- | --- | --- | --- |
| 源 Skyward（yupei） | v4 | 0 | 51,483,227 | 源 rec |
| 原厂 recovery（malbec） | v4 | 0 | 16,766,070 | 构建底座 |
| 输出 Skyward（malbec） | v4 | 0 | 45,567,024 | 本仓库产物（0.5.1-r1） |

内核来自 `boot_a`；三个镜像都不带 kernel。

## 分区（来自移植包一键刷入脚本）

- A/B：`boot_a/b`、`init_boot_a/b`、`vendor_boot_a/b`、
  `recovery_a/b`、`dtbo_a/b`、`vbmeta_a/b`、`vbmeta_system_a/b`。
- 动态分区：`super`（约 12.2 GB sparse，实际 23.6 GB）。
- 其它：`metadata`、`userdata`、`misc`、`modem_a/b`、`persist`、
  `lenovocust`、`dataext`、`dsp`、`vm-bootsys`、`vm-persist`。
- 刷写脚本只激活 slot A；`recovery_a` 是独立 recovery 分区。

## 关键模块

- `nvt_touch.ko`：Novatek SPI 触摸，固件
  `csot_novatek_ts_fw.bin / boe_novatek_ts_fw.bin / auo_novatek_ts_fw.bin`，
  详见下面「触摸」一节。
- `msm_drm.ko / msm_ext_display.ko`：显示。
- vendor_boot `modules.load.recovery` 已包含触摸/显示/UFS/USB 等 recovery 模块。
- 原厂 recovery ramdisk 的 6 个 DSP 模块：`adsp_loader_dlkm / gpr_dlkm /
  q6_notifier_dlkm / q6_pdr_dlkm / snd_event_dlkm / spf_core_dlkm`，
  vermagic `6.6.127`。

## 触摸（Novatek NT36536，SPI）

| 项目 | 值 |
| --- | --- |
| 输入设备 | `NVTCapacitiveTouchScreen`（event3）、`NVTCapacitivePen`（event4） |
| 总线 | SPI `spi4.0`，驱动名 `NVT-ts`，中断挂在 msmgpio 176 |
| 上报范围 | ABS_MT_POSITION_X 0..21900、Y 0..35040（驱动内部是 10 倍逻辑坐标） |
| 固件 | `boe_novatek_ts_fw.bin` / `boe_novatek_ts_mp.bin` / `csot_novatek_ts_fw.bin` / `csot_novatek_ts_mp.bin`，各 253,952 字节（BOE 与 CSOT 两种面板批次各一套） |
| 固件在移植包里的位置 | vendor 分区的 `/firmware/`（挂载后即 `/vendor/firmware/`），四份都在 |

`nvt_touch.ko` 是 host-download 型驱动（符号里有 `Boot_Update_Firmware`、
`nvt_download_firmware`、`firmware load failed, ret=%d`）：probe 时用
`request_firmware()` 取固件再下发给 IC。取不到固件时 IC 停在 boot ROM，
`/proc/nvt_selftest` 报 `Selftest FAIL! FW Version: 0, NVT PID: 0x0000`，
输入设备虽然会注册、但一个触摸事件都不会产生。

> TB376FC 同型号有 **BOE 和 CSOT 两种面板**，驱动按批次请求
> `boe_novatek_ts_fw.bin` 或 `csot_novatek_ts_fw.bin`。实机验证过：只带 CSOT
> 那份时，BOE 批次的机器 probe 阶段报
> `Direct firmware load for boe_novatek_ts_fw.bin failed with error -2`、
> `firmware load failed, ret=-2`，触摸完全无事件。所以 ramdisk 里四份都放了。

### 移植时踩到的坑

源 recovery（yupei）的 `init.recovery.qcom.rc` 里有：

`@text
mount none /vendor/firmware_mnt/image /vendor/firmware bind rec
`@

它把 modem 分区挂到 `/vendor/firmware`，而 malbec 的触摸固件正好在 vendor
分区的同一个目录里，于是被整个遮住——`/vendor/firmware/csot_novatek_ts_fw.bin`
变成 `No such file or directory`，驱动只能加载失败。

### 修法

1. 把四份固件都放进 ramdisk 的 `system/etc/firmware/`。
   原厂 recovery 的 `system/etc/ueventd.rc` 声明了
   `firmware_directories /vendor/firmware_mnt/image/ /etc/firmware/ /odm/firmware/ /vendor/firmware/ /firmware/image/`，
   而 `/etc -> /system/etc`，所以 ramdisk 里的这份一定在搜索范围内。
2. 在 `init.recovery.qcom.rc` 的 `on fs` 里显式设搜索路径：

`@text
write /sys/module/firmware_class/parameters/path /system/etc/firmware:/vendor/firmware:/odm/firmware:/firmware/image:/vendor/firmware_mnt/image
`@

这样即使 modem 的 bind mount 顺序变化，固件也总能找到。

### 不要热重载触摸驱动

实测在 recovery 里 `rmmod nvt_touch` 会 EBUSY；向
`/sys/bus/spi/drivers/NVT-ts/unbind` 写 `spi4.0` 能让 unbind 成功，但随即
内核崩溃、设备重启进系统。要换驱动参数请重新打包镜像。

