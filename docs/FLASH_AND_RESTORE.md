# 刷入与恢复 / Flash and restore

设备：Lenovo Xiaoxin Pad Pro 13 (TB376FC / malbec)
当前测试镜像：`artifacts/skyward-malbec-0.5.1-r1.img`
镜像大小：104857600 bytes
镜像 SHA256：`7d9402cff48f652d7b64f57f67682b4363ee345d138cd0bdc62504ed47490d9d`

> 刷入只写 `recovery_a`，不会改 boot / super / userdata。系统仍可正常启动。
> 不要锁 bootloader，不要刷 vbmeta，不要清 data。

## 0. 确认镜像

`@powershell
cd "D:\刷机\小新pro13\HyperOS3_TB376FC_OS3.0.309.0_v2.1_Release"
Get-FileHash ".\Skyward For malbec\artifacts\skyward-malbec-0.5.1-r1.img" -Algorithm SHA256
`@

应等于上面的 SHA256。

## 1. 确认设备与槽位

设备关机后按住 **音量减 + 电源** 进入 Bootloader，或从系统：

`@powershell
.\tools\adb.exe reboot bootloader
`@

然后：

`@powershell
.\tools\fastboot.exe devices
.\tools\fastboot.exe getvar product        # 应为 malbec
.\tools\fastboot.exe getvar current-slot   # 本机为 a
.\tools\fastboot.exe getvar unlocked       # 应为 yes
`@

## 2. 进入 fastbootd（用户态）

原厂 recovery 提供的 fastbootd 用于避开 bootloader 下 fastboot 的兼容性问题：

`@powershell
.\tools\fastboot.exe reboot fastboot
`@

等待 10–20 秒，确认：

`@powershell
.\tools\fastboot.exe devices
.\tools\fastboot.exe getvar is-userspace   # 应为 yes
`@

## 3. 刷入

当前槽位是 `a`，所以写 `recovery_a`。如果第 1 步显示 `b`，把下面命令里的 `recovery_a` 换成 `recovery_b`。

`@powershell
.\tools\fastboot.exe flash recovery_a ".\Skyward For malbec\artifacts\skyward-malbec-0.5.1-r1.img"
.\tools\fastboot.exe reboot recovery
`@

等待 10–30 秒，观察：

- 屏幕是否出现 Skyward 界面；
- 触摸是否可用；
- 连接 USB 后 `adb devices` 是否出现设备。

## 4. 启动后诊断

`@powershell
.\tools\adb.exe devices
.\tools\adb.exe shell getprop ro.product.device
.\tools\adb.exe shell getprop ro.product.model
.\tools\adb.exe shell ls -l /skyward
.\tools\adb.exe shell cat /proc/version
.\tools\adb.exe shell ls /dev/block/by-name
.\tools\adb.exe shell dmesg | Select-Object -Last 40
`@

把输出发回即可；如果屏幕正常但 adb 不出现，也请说明屏幕/触摸现象。

## 4.5 stock 诊断

`artifacts/skyward-malbec-stock-diag.img` 把原厂 recovery 二进制放回去，
只保留同样的未签名 AVB footer，用来区分：

- 它能进原厂 recovery/fastbootd：打包器和 AVB 没问题，问题在 Skyward
  二进制/配置；
- 它也进不去：未签名 AVB footer 被 bootloader 拒绝。

SHA256：`390a91ee4b8717d00a88cb3c0a61c5db0d6cd3b6d4495a851053fade6c36a248`

`@powershell
.\tools\fastboot.exe flash recovery_a ".\Skyward For malbec\artifacts\skyward-malbec-stock-diag.img"
.\tools\fastboot.exe reboot recovery
`@

## 5. 恢复原厂 recovery（失败时）

如果黑屏、卡启动、或 bootloader 拒绝未签名 AVB：

`@powershell
.\tools\fastboot.exe flash recovery_a ".\images\recovery.img"
.\tools\fastboot.exe reboot
`@

`images/recovery.img` 是移植包里的原厂 malbec recovery（SHA256
`8f62b2fe78b5187fa42fa14ed750beab26f9fb7da7aa0fc3df31c2ee6049d152`）。

如果当前不在 fastbootd：先在 bootloader 下直接执行上面的 flash；若报
fastboot 兼容性错误，执行：

`@powershell
.\tools\fastboot.exe reboot fastboot
`@

再重试。若 recovery 完全不可用，系统分区未动，正常重启仍可进入系统；
从系统里 `adb reboot bootloader` 后再恢复。

## 6. 注意

- 这一版 recovery 的 AVB footer 是 **unsigned**；移植包 `vbmeta.img` 的
  flags=0（未关闭校验），能否启动取决于解锁 bootloader 是否跳过校验。
  若 bootloader 直接拒绝，恢复原厂 recovery 即可，系统不受影响。
- 首次启动显示/触摸参数是按 3504x2190、Novatek、swap_xy/flip_y 估配的；
  若触摸方向不对，记录实际方向，下一版只改 `devices/malbec.toml` 的
  `[touch]` 即可。
