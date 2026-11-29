# tools

杩欓噷 vendored 鐨勬槸涓婃父 [kirklin/skyward](https://github.com/kirklin/skyward)
0.5.1锛坈ommit `43ec6da`锛夌殑瑁佸壀鐗堟墦鍖呭櫒锛屽彧淇濈暀 Recovery 璺緞銆?
## 涓庝笂娓哥殑宸紓

- 鍘绘帀 `stock` / `described` 瀛愬懡浠ゅ拰瀵瑰簲 C 渚濊禆
  锛坺std銆乴z4-sys銆乺ing锛夛紝鍙繚鐣?`skyward-bootimg` /
  `skyward-config` / `avb`銆?- `skyward-bootimg` 鐨?Unix 钀界洏鍑芥暟锛坄unpack`/`set_time`锛夌敤
  `cfg(unix)` 闅旂锛沇indows 涓嶇紪璇戝畠浠€?- `Ramdisk::encode` 鏀逛负绾?Rust `lz4_legacy`锛屼笉鍐嶈皟鐢ㄥ閮?`lz4`銆?- 鏂板 `extract` / `list` 瀛愬懡浠わ紝渚?`scripts/build.*` 浣跨敤銆?- 鍘绘帀涓婃父 `skyward-config` / `skyward-bootimg` 鐨勬祴璇曟ā鍧楋紝
  `skyward-bootimg` 鐨?`[lints]` 缁ф壙涔熷幓鎺夛紙Windows 涓?libc
  鍙湪 Unix 浠ｇ爜閲屼娇鐢紝浼氳Е鍙?unused dependency锛夈€?
`skyward-bootimg` 鐨?`Cargo.toml` 浠嶄繚鐣?`libc` 渚濊禆锛屼互渚?Linux
鏋勫缓鏃剁紪璇?Unix 钀界洏鍑芥暟锛堝伐鍏锋湰韬笉璋冪敤锛夈€?
## 鏋勫缓

`@bash
cd tools
cargo build --release
`@

Windows 棰勭紪璇戠増锛歚bin/skyward-pack-mini.exe`锛?SHA256 `59a53f897e7243ea9ea2a4d6a2bb0365fe6da61a4b720a5c9e57041a4ff29359`銆?
## 鐢ㄦ硶

`@text
skyward-pack-mini recovery --stock <stock recovery> --binary <recovery> \
  --system-init <system-init> --config <malbec.toml> \
  --font <MiSansVF.ttf> --mono <KirkMono-Regular.ttf> \
  --mono-license <KirkMono-OFL.txt> --out <out.img>

skyward-pack-mini extract --image <img> --path system/bin/recovery --out <file>
skyward-pack-mini list --image <img>
`@

## 璁稿彲

GPL-3.0-or-later锛岃浠撳簱鏍圭洰褰?`LICENSE`銆?