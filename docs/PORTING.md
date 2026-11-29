# 移植分析：yupei Skyward 到 malbec

## 1. 输入

| 输入 | 说明 |
| --- | --- |
| `Skyward_yupei For TB376/skyward-v0.5.1-yupei.r1-yupei-OS4.0.12.0.XPZCNXM.img` | 源 recovery，Xiaomi Pad 8（yupei），Skyward 0.5.1 r1 |
| `images/recovery.img` | 目标机原厂 recovery，Lenovo TB376FC（malbec），ZUXOS 2.0.10.485 |

两个输入都不入库；构建脚本按 SHA256 校验。

## 2. 源镜像结构

- Android boot header **v4**，`kernel_size=0`，`ramdisk_size=51,483,227`，
  `header_size=1584`，page size 4096，cmdline 为空。
- ramdisk 压缩：**LZ4 legacy**（magic `0x184C2102`），解压后
  `82,819,800` 字节，cpio 1062 个条目。
- 内容：Skyward 0.5.1 r1（Rust），`system/bin/recovery` 10,624,760 字节，
  `skyward/system-init` 1,037,272 字节，`skyward/device.toml`（yupei），
  两套字体；`system/bin/skyward -> recovery`。
- `prop.default`：yupei / OS4.0.12.0.XPZCNXM，Android 15，SDK 35。
- 源 ramdisk 的 `vendor/lib/modules` 只有 6 个 DSP 模块，vermagic
  `6.6.57-android15-8-4k`。

## 3. 目标原厂 recovery

- 100 MiB boot v4，`kernel_size=0`，ramdisk 16,766,070 压缩 /
  36,780,032 解压，502 个条目，LZ4 legacy。
- `prop.default`：Lenovo TB376FC / ZUXOS 2.0.10.485，Android 15。
- `system/etc/recovery.fstab`：malbec 的 `modem_a` -> `/vendor/firmware_mnt`、
  `sdi/sdi1` -> `/udisk`、userdata/metadata 等。
- `init.recovery.qcom.rc`：6 个 DSP 模块、`charger_fw_fstab.qti`、
  `/sys/class/remoteproc/remoteproc1/state`、`/sys/kernel/boot_adsp/boot`、
  `panel0-backlight`。
- 这 6 个模块是 **6.6.127-android15-8-maybe-dirty-4k**，与 TB376FC
  `boot.img` 内核版本一致。
- 移植包 `vendor_boot.img` 是 malbec 原厂 vendor_boot 的改造版：
  328 个模块，`modules.load.recovery` 包含 `nvt_touch.ko`、`msm_drm.ko`、
  `msm_ext_display.ko` 等；first-stage `fstab.qcom` 被改成了
  Xiaomi erofs 上层 + Lenovo base 的组合。

## 4. 移植决策

### 4.1 以原厂 recovery 为底

上游 `skyward-pack recovery` 的路径就是：读原厂 boot v4、解 ramdisk、
替换 `system/bin/recovery`、加入 Skyward 文件。这样：

- malbec 的 `init.rc`、`init.recovery.qcom.rc`、`recovery.fstab`、
  `prop.default` 和 6.6.127 模块全部保留；
- 只改 recovery 服务，不动 boot / vendor_boot / super；
- 比“把 yupei ramdisk 整体搬过来”少了大量设备适配。

### 4.2 device.toml

`devices/malbec.toml` 的关键值：

| 字段 | 值 | 依据 |
| --- | --- | --- |
| `codename` | `malbec` | `fastboot getvar product` |
| `display` | 3504x2190, 360 dpi, 13.0" | 机型规格 + `ro.sf.lcd_density=360` |
| `battery_capacity_mah` | 10200 | 机型规格 |
| `soc` | Snapdragon 8s Gen 4 | `ro.soc.model=SM8735P` / 平台 sun |
| `touch` | Novatek, swap_xy + flip_y, 忽略 NVTCapacitivePen | `nvt_touch.ko` 字符串 + yupei 经验，待实机校准 |
| `orientation` | SSC / adsps.jsn / persist/sensors | Qualcomm 传感器栈，待实机校准 |
| `firmware` | modem, adsp | malbec fstab 的 `modem_a` + ADSP remoteproc |
| `partitions` | persist | WiFi 平板，保留传感器校准 |
| `modules.load` | 空 | vendor_boot 的 recovery 清单已含 nvt_touch/msm_drm |

### 4.3 模块版本

不复制源镜像的 6.6.57 模块。TB376FC 的 boot 内核是 6.6.127，源模块
无法加载；保留原厂 recovery 的 6.6.127 六个 DSP 模块，其余由 vendor_boot
的 `modules.load.recovery` 提供。

### 4.4 其他改动

- 增加 `system/bin/skyward -> recovery`（源镜像有，上游 packer 的
  COMMANDS 列表没有）。
- `skyward-mtp.rc`、`task_profiles.json` 由 packer 加入。
- `prop.default` 去掉 `ro.build.version.release` /
  `ro.build.version.security_patch` / `ro.vendor.build.security_patch`，
  追加 `ro.secure=0`、`ro.adb.secure=0`、`ro.debuggable=1`、
  `ro.ota.allow_downgrade=true`。
- 上游 0.5.1 的 `skyward-config` 在 Windows 上把 `/data/...` 判成
  非绝对路径，因此首版删掉了 `[wipe]` 段；不影响启动/刷机。

## 5. 打包器

`tools/crates/skyward-pack-mini` 是上游 `skyward-pack` 0.5.1 的
Recovery 子命令裁剪版：

- 保留 `skyward-bootimg`、`skyward-config`、`avb.rs`；
- 去掉 stock 下载与 described 提取（避免 zstd / lz4-sys / ring 的 C 依赖）；
- Windows 补丁：`skyward-bootimg` 的 Unix 落盘函数 `cfg(unix)` 隔离；
  `Ramdisk::encode` 改用纯 Rust `lz4_legacy`（不再调用外部 lz4）；
- 增加 `extract` / `list` 两个构建辅助子命令。

## 6. AVB

- 输出镜像 100 MiB，结尾是 **unsigned AVB footer**（avbtool
  `add_hash_footer --algorithm NONE` 的布局）。
- 移植包 `vbmeta.img` 的 flags=0（未关闭 verity/verification）。
- 解锁 bootloader 通常会跳过校验；但 Lenovo 的 bootloader 行为需要实测。
  若直接拒绝，先恢复原厂 recovery；必要时再评估 patched vbmeta（flags=3）。

## 7. 分区与刷写

- A/B，2 个 slot；当前测试机 `current-slot=a`。
- `recovery_a` 是独立分区；`fastboot flash recovery_a`。
- 移植包一键刷入脚本用 **fastbootd**（避开 bootloader 下 fastboot 37.0.3
  的兼容性问题）：`fastboot reboot fastboot` -> `flash recovery_a`。
- 只写 recovery，不动 boot / super / userdata。

## 8. 启动环境修复

最早的实机启动失败后，对照源 yupei init 与 malbec 原厂 init，发现 malbec 缺少：

- `mkdir /config`、`/vendor`、`/system_root`、`/factoryreset_tmp` 等目录；
- `setprop sys.usb.config_disable 0`、`restorecon_recursive /system/bin/`；
- `skyward-firmware` 服务与 `/vendor/firmware` bind；
- 源镜像的 `on init` SELinux/gatekeeper 设置。

用 `overlay/` 覆盖 malbec 的 `init.rc` / `init.recovery.qcom.rc`，
并在 `on boot` 主动 `setprop sys.usb.config adb`，即使 Skyward UI 失败也能
通过 adb 抓 `/skyward/run/recovery.log` 和 dmesg。

另做 `artifacts/skyward-malbec-stock-diag.img`（原厂 recovery 二进制 +
同样的未签名 footer）用于区分 AVB/打包器问题与 Skyward 二进制/配置问题。

## 9. 未决

- 实机启动/显示/触摸；
- WLAN、传感器、手写笔、MTP；
- 触摸坐标/笔的忽略列表；
- `[wipe]` 额外日志路径；
- TB376FC 的 Lenovo OTA 包地址（`[stock]` 段）。
