# artifacts

`skyward-malbec.img` 由 `scripts/build.ps1` 或 `scripts/build.sh`
生成，**不提交到 git**：

- 大小 100 MiB（104,857,600 字节），超过 GitHub 单文件 100 MB 限制；
- 请作为 GitHub Release 资产上传，或本地保留；
- 当前是 **0.5.1-r1**（上游 Skyward 0.5.1 + 移植修订 r1），镜像名
  `skyward-malbec-0.5.1-r1.img`，SHA256 见 `SHA256SUMS.txt`
  （`3f01d100b658aef03b2bc7d29a14987287a10d3457ac8663c21accbac3e87261`）。

刷入/恢复命令见 `docs/FLASH_AND_RESTORE.md`。

另外 `skyward-malbec-stock-diag.img`（原厂 recovery 二进制 + 未签名 footer）
用于诊断 AVB/打包器；SHA256 `390a91ee4b8717d00a88cb3c0a61c5db0d6cd3b6d4495a851053fade6c36a248`。

## 内含的厂商二进制

`overlay/system/etc/firmware/csot_novatek_ts_fw.bin`（253,952 字节）是从
移植包 vendor 分区提取的 Novatek 触摸固件，为了让 recovery 能独立初始化触摸
IC 而随 ramdisk 分发。它不是本仓库的版权作品，只用于在自有设备上恢复硬件
功能；如需保持仓库干净，可改为构建时从本机镜像提取（见
`docs/HARDWARE.md`）。
