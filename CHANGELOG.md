# 更新日志

## 版本号规则

- **主版本跟随上游 [Skyward](https://github.com/kirklin/skyward)**：本项目基于
  Skyward **0.5.1**（commit `43ec6da`），所以版本号就是 `0.5.1`；
- **本移植自己的迭代用修订号 `rN`**，跟在主版本后面：`0.5.1-r1`、
  `0.5.1-r2`……git 标签同形（`v0.5.1-r1`）；
- 上游发新版本时，主版本跟着变成 `0.6.0` 之类，`rN` 从 `r1` 重新计；
- 镜像产物**不入库**（100 MiB 超过 GitHub 单文件上限），作为 Release 资产
  单独发布，SHA256 见 `artifacts/SHA256SUMS.txt`。

## 0.5.2-r1 — 2026-11-30 · 开机提速与 WLAN 回归修复

镜像 `skyward-malbec-0.5.2-r1.img`，104,857,600 字节，
SHA256 `c9c321f49ba33e676b6c59c35b3b1d5e355051b4e2a9c7c1e52b1509678402c9`。
发布包 `skyward-v0.5.2-r1-malbec-recovery.zip`，
SHA256 `ba46f504d99ad0ed4e2d67a3db39c0d0168fbfbd304f6c2aac9dc565968a9a91`。

- **开机 21.6 秒 → 9.1 秒**（实测 `touch input ready`）：原来 `wlan-up.sh` 是
  oneshot 服务，Skyward 串行执行，放固件、加载驱动、等网卡、固定 MAC 一共约 12.5 秒，
  期间界面起不来。现在整段并入常驻服务 `wlan-ps.sh`，跑在独立线程里；
- 修复由此引入的「正在开启WLAN」卡死：时间戳显示 Skyward 在 19.72 秒已启动
  wpa_supplicant，而脚本在 20.18 秒为改 MAC 把网卡 down 掉，supplicant 就此失效。
  现在只有网卡尚未被拉起时才改 MAC，且改完不再擅自把接口 up；
- 等网卡的轮询从 1 秒改为 0.1 秒，尽量赶在 Skyward 之前拿到接口；
- 版本号进入 `0.5.2-r1`。

## 0.5.1（开机提速）— 2026-11-30

镜像 `skyward-malbec-0.5.1.img`，104,857,600 字节，
SHA256 `3f0d644f86a928164a1630f8f1203257341fbed011d5d840cea91b9c7e58fdb0`。

- 开机慢的根因：`wlan-up.sh` 是 oneshot 服务，Skyward 串行执行它，而它要放固件、
  按序加载 WCN7750 驱动、等网卡出现、固定 MAC，整套约 11 秒，期间界面起不来
  （日志里 8.49s 到 19.93s 的空档就是它）；
- 把这段逻辑并进 `wlan-ps.sh`：它本来就是常驻服务，跑在独立线程里，
  不阻塞启动；芯片在界面出来后于后台就绪；
- `wlan-up.sh` 删除，`device.toml` 里 WLAN 只保留这一个服务；
- WLAN 与自动旋转功能不变。

## 0.5.1 — 2026-11-30 · 首个正式版

镜像 `skyward-malbec-0.5.1.img`，104,857,600 字节，
SHA256 `dcd4c71baa111937aed077d0d902a90d4b2d496b754b2df5fdf7409572433a29`。
发布包 `skyward-v0.5.1-malbec-recovery.zip`，
SHA256 `ba0d199bbd83951c18b77e427408c959f5faf3f41ee632b66118829925bd8620`。

- 版本号去掉 `rN`，与上游 0.5.1 对齐：本机版本与 release 的 tag 同名，
  装好之后更新页会正确显示「已是最新」；
- 产物名改为跟随 `VERSION` 自动生成（`skyward-malbec-<版本>.img`），
  避免镜像内容和文件名对不上；
- 内容与 0.5.1-r1 一致：WLAN 入口、WCN7750 驱动链、自动旋转、关闭 STA 省电、
  自更新指向本仓库。

## 0.5.1-r1（热点获取 IP）— 2026-11-30

镜像 `skyward-malbec-0.5.1-r1.img`，104,857,600 字节，
SHA256 `80c5ab49fe8ba195b2721ab35aad5004a22e15f40ecae3dc7d07c882251328d4`。

- 现象：连手机热点时经常拿不到 IP，界面判定失败，过一会儿又自己恢复；
- 日志给关键信息：`the DHCP server at 10.213.115.139 did not give the address`，
  即已经收到 OFFER、发出 REQUEST 后收不到 ACK —— 热点本身是醒着的，丢的是 ACK；
- 实测 `iw dev wlan0 get power_save` 为 `on`：STA 在省电模式下，热点缓冲的
  单播帧要等下一个 DTIM 才送达，DHCP 的 ACK 就丢在这一步；
- wlan-up.sh 在网卡出现后执行 `iw dev wlan0 set power_save off`（recovery 一直插电，
  没有省电的必要）。驱动每次开机都会把 power_save 重置成 on，所以必须写在开机脚本里；
- 已在运行中的系统上验证：关掉省电后连接正常，重启后复现，与判断一致。

## 0.5.1-r1（自动旋转）— 2026-11-30

镜像 `skyward-malbec-0.5.1-r1.img`，104,857,600 字节，
SHA256 `dd0a863a2abd6ea4cecf774042b91e93f50c9972e14704e70d08a2ede664cf1d`。

- 自动旋转失效的原因是**传感器服务栈没起来**：recovery 里没人加载
  `frpc-adsprpc`，也没人启动 `pd-mapper` 与 `sscrpcd`，
  Skyward 的 `orientation.rs` 因此拿不到 SSC 数据（日志里一条方向记录都没有）；
- device.toml 增加 `[modules] load = ["frpc-adsprpc"]`、
  `[[service]]` pd-mapper 与 sscrpcd，参数照抄系统原生的
  `vendor.sensors` 定义：system 用户、system+wakelock 组、BLOCK_SUSPEND；
- `/dev/fastrpc-adsp-secure` 在 recovery 里是 root:root 0600，新增 oneshot 脚本
  `sensor-up.sh` 在服务启动前放开节点权限；
- 没有用 `[owners]`：打包器用宿主机的规则判断绝对路径，Windows 上
  `/dev/...` 不算绝对路径，会被拒绝。

## 0.5.1-r1（更新源）— 2026-11-30

镜像 `skyward-malbec-0.5.1-r1.img`，104,857,600 字节，
SHA256 `64b0e7c6bb90bd22da0be75219678ad9c2ece715a6bdf11d86a4c73dfe20d598`。

- Skyward 的自更新原来写死查 `kirklin/skyward`，现在构建时改指向
  `youyucloud/Skyward-For-malbec` 的 releases，并把自己的版本写成
  `VERSION` 文件里的值（当前 `0.5.1-r1`）；
- 这两项都是二进制里的常量，`device.toml` 没有字段可配，所以由
  `scripts/patch-skyward.py` 在打包前修改：新字符串放进
  `.rela.plt` 与 `.rodata` 之间 384 字节的对齐空隙（本来就在
  映射范围内，不用动程序头），再改掉所有引用点；补丁先校验上游原始字节，对不上直接报错；
- 机制细节与发版步骤见 `docs/UPDATES.md`。

## 0.5.1-r1（WLAN 修复）— 2026-11-30

镜像 `skyward-malbec-0.5.1-r1.img`，104,857,600 字节，
SHA256 `3928b6258e5960279f9b0d7d722c995b138f617bd73714c715c5d6ef804d6496`。

- 主页恢复 **WLAN** 入口。此前 `device.toml` 整段缺少 `[wlan]`，而
  Skyward 的 `Screen::Wlan => self.wlan.is_some()`，没有配置就不显示入口；
- 补齐 WCN7750 的启动链（实机核对：平台设备 `17110040.qcom,wcn7750`，
  驱动在 `vendor_dlkm`）：`wlan-up.sh` 开机时把
  `WCNSS_qcom_cfg.ini` 放到 `/etc/firmware/wlan/qca_cld/wcn7750/`，
  按符号依赖顺序加载
  `rfkill → cfg80211 → cnss_* → wlan_firmware_service → icnss2 →
  qca_cld3_wcn7750`，再写 `/sys/kernel/icnss/wpss_boot` 启动芯片；
- 没有直接用 `[wlan] modules`：Skyward 只在「找到驱动的那一个目录」内解析
  `modules.dep`，而移植系统的依赖表把 `rfkill.ko` 指向 `system_dlkm`，
  跨目录会以 `rfkill.ko is listed in ... but missing` 中断。

## 0.5.1-r1 — 2026-11-29 · 首个移植版

镜像 `skyward-malbec-0.5.1-r1.img`，104,857,600 字节，
SHA256 `3f01d100b658aef03b2bc7d29a14987287a10d3457ac8663c21accbac3e87261`。

首个移植版：**启动、分区挂载、界面刷写与文件操作、触屏输入全部实机通过。**

### 功能

- 以 TB376FC 原厂 recovery 为底，保留 malbec 的 init、fstab、内核模块，
  只把 recovery 服务替换成 Skyward，并加入 malbec 的 `device.toml`；
- SELinux permissive 生效（换用源 recovery 的 `system/bin/init` +
  `linker64`），`adb shell` 直接是 root；
- 触屏可用：点按、滑动、坐标方向均正常；
- super 逻辑分区 `system`(erofs)、`system_ext`、`product`、`mi_ext`、
  `odm`、`vendor`、`system_dlkm`、`vendor_dlkm`(ext4) 与 `persist`
  全部识别并挂载；
- 界面刷写分区正常，data 解密正常；
- 构建可复现：`scripts/build.ps1` 从给定源镜像 + 原厂 recovery 重打出
  相同的 SHA256。

### 触摸固件

`nvt_touch.ko` 是 host-download 型驱动（`Boot_Update_Firmware`），probe 时按
**面板批次**决定固件名（TB376FC 有 BOE 和 CSOT 两种面板，会请求
`boe_novatek_ts_fw.bin` 或 `csot_novatek_ts_fw.bin`），再用 `request_firmware()`
取来下发给 IC。源 recovery 的
`init.recovery.qcom.rc` 里有
`mount none /vendor/firmware_mnt/image /vendor/firmware bind rec`，把 modem
分区挂到 `/vendor/firmware`，而 malbec 的触摸固件正好在 vendor 分区的同一
目录里，于是被遮住；驱动拿不到固件，IC 停在 boot ROM
（`Selftest FAIL! FW Version: 0, NVT PID: 0x0000`），输入设备注册了但不会
产生任何事件。

TB376FC 同型号存在 **BOE 和 CSOT 两种面板**，原厂 vendor 的 `/firmware` 里
两种面板各有一份 `*_fw.bin` 和一份产测用的 `*_mp.bin`，共四个文件、每个
253,952 字节。实测：只带 CSOT 那份时，BOE 批次的机器会在 probe 阶段报
`Direct firmware load for boe_novatek_ts_fw.bin failed with error -2`，随后
`firmware load failed, ret=-2`，触摸完全无事件。

本移植把**四份全部**放进 ramdisk 的 `system/etc/firmware/`（原厂
`ueventd.rc` 的 `firmware_directories` 含 `/etc/firmware/`，而
`/etc -> /system/etc`），并在 `on fs` 里显式写
`/sys/module/firmware_class/parameters/path`，不再依赖 vendor 的挂载顺序。

### 说明

- 完整刷机包（zip 安装包）未测试，不在验收范围；
- 备份/恢复、MTP、WLAN 未逐项验证；
- **不要在 recovery 里 `rmmod nvt_touch` 或向
  `/sys/bus/spi/drivers/NVT-ts/unbind` 写 `spi4.0` 热重载触摸驱动**：
  实测该 remove 路径会让内核崩溃、设备直接重启。
