# 测试清单

## 当前版本

**0.5.1-r1**（2026-11-29，首个移植版；主版本跟随上游 Skyward 0.5.1）。

- 镜像 `skyward-malbec-0.5.1-r1.img`，104,857,600 字节，
  SHA256 `3f01d100b658aef03b2bc7d29a14987287a10d3457ac8663c21accbac3e87261`；
- 实机结论：启动、分区挂载、界面刷写与文件操作、触屏输入全部通过。

## 静态检查（构建产物）

- 大小 104,857,600 字节，boot header v4，`kernel_size=0`；
- ramdisk（LZ4 legacy）45,998,037 字节，cpio 524 条目；
- AVB footer 结束于 `AVBf`（`--algorithm NONE`，未签名）；
- 关键条目齐全：`system/bin/recovery`、`system/bin/skyward`、
  `skyward/system-init`、`skyward/device.toml`、
  `system/etc/init/skyward-mtp.rc`，以及 `system/etc/firmware/` 下四份触摸固件
  （`boe_novatek_ts_fw.bin`、`boe_novatek_ts_mp.bin`、`csot_novatek_ts_fw.bin`、
  `csot_novatek_ts_mp.bin`，各 253,952 字节）；
- 四份固件在镜像内与 `super_unpacked/vendor_a.img` 的 `/firmware` 原件 SHA256
  逐一一致（`d295ab63…` / `6cfa438e…` / `6516bc98…` / `23792eb6…`）；
- `artifacts/SHA256SUMS.txt` 记录的哈希与实际产物一致（可复现构建）。

## 触屏：现象 → 根因 → 修复

现象：

- `/proc/bus/input/devices` 里 `NVTCapacitiveTouchScreen`（event3）正常注册，
  轴范围 X 0..21900 / Y 0..35040；
- `/proc/interrupts` 里 NVT-ts 中断在涨；
- 但 `getevent` 在点按/滑动时 **零事件**；
- `/proc/nvt_selftest` 报 `Selftest FAIL! FW Version: 0, NVT PID: 0x0000`。

根因：

- `nvt_touch.ko` 是 host-download 型驱动，probe 时要
  `request_firmware("<面板批次>_novatek_ts_fw.bin")`；
- 源 recovery 的 `init.recovery.qcom.rc` 把 modem 分区 bind mount 到
  `/vendor/firmware`，遮住了 vendor 分区里的同名目录，
  固件文件因此不可见 → 下发给 IC 的固件为空 → IC 停在 boot ROM。

修复：固件进 ramdisk 的 `/system/etc/firmware/`，并显式写
`/sys/module/firmware_class/parameters/path`。细节见
[HARDWARE.md](HARDWARE.md#触摸novatek-nt36536spi)。

复盘提示：**不要**在 recovery 里 `rmmod nvt_touch` 或 unbind `spi4.0`，
该 remove 路径会 panic（实测设备直接重启进系统）。

## 实机步骤

见 [FLASH_AND_RESTORE.md](FLASH_AND_RESTORE.md)。当前设备：

`@text
product: malbec
current-slot: a
unlocked: yes
slot-count: 2
is-userspace: no（bootloader fastboot）
`@

## 启动后诊断

`@powershell
adb devices -l
adb shell getprop ro.product.device
adb shell ls -l /skyward
adb shell cat /proc/version
adb shell cat /proc/cmdline
adb shell ls /dev/input
adb shell mount
adb shell cat /sys/fs/selinux/enforce
adb shell id
`@

触摸：

`@powershell
adb shell getevent -l /dev/input/event3
adb shell cat /sys/module/firmware_class/parameters/path
adb shell dmesg | Select-String -Pattern 'nvt'
`@

固件加载成功的标志是 `dmesg` 里出现 `Update firmware success!`；若方向不对，
调整 `devices/malbec.toml` 的 `[touch] swap_xy/flip_y`。

## 验收 / 失败矩阵

| 现象 | 判断 | 处理 |
| --- | --- | --- |
| Skyward 界面出现、触摸可用、adb 在线 | 启动/显示/触摸通过 | 继续测挂载/super/刷机 |
| bootloader 直接拒绝镜像（黑屏/回 bootloader） | 可能是 AVB | 刷回 `images/recovery.img`；再评估 patched vbmeta |
| 黑屏但 adb 在线 | 显示/亮度/UI | 记录 dmesg、backlight 节点；调 device.toml |
| 触摸能点但位置偏移/轴错 | 触摸映射 | 改 `swap_xy/flip_y` |
| 触摸完全无事件 | 固件/IC 未初始化 | 看 `/proc/nvt_selftest`、`dmesg` 里的 firmware 行 |
| `adb shell` 报 SELinux context | init/policy | 用源 `init`+`linker64`，确认 `/sys/fs/selinux/enforce` |
| 无 adb | USB/adbd | 看 init/dmesg；确认 `sys.usb.config` |
| kernel panic/重启循环 | 模块/fstab/内核 | 恢复原厂 recovery；保留日志 |

## 验收标准

**A1：recovery 能启动、识别并挂载移植系统分区、完成常规刷机与文件操作**

- 启动：✔ 实机进入 recovery 并显示 UI；
- 挂载：✔ `recovery.log` 记录 `system_a`(erofs)、`system_ext_a`、
  `product_a`、`mi_ext_a`、`odm_a`、`vendor_a`、`system_dlkm_a`、
  `vendor_dlkm_a`(ext4)、`persist` 全部挂载；
- 刷写分区：✔ 实机在 Skyward 界面刷写分区成功；
- data 解密：✔ 正常；
- 完整刷机包（zip 一类的安装包）：未测试，按需求无需测试。

**A3：触屏可点按和滑动、坐标方向正确**

- ✔ 实机确认（用户实测点按与滑动均正常）。
