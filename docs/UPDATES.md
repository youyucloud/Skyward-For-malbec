# 自更新 / Skyward updates itself

recovery 里的 Skyward 能自己检查新版本、下载并刷入新的 recovery 镜像。这一页说明
它原来是**怎么判断**的，以及本移植把它指到了哪里。

## 上游的判断流程

1. 向 https://api.github.com/repos/{owner}/{repo}/releases/latest 发 GET，
   请求带 Accept: application/vnd.github+json、X-GitHub-Api-Version: 2022-11-28、
   User-Agent: Skyward/<本地版本>。
2. 取 tag_name，去掉开头的 v，按 **semver** 解析；与二进制里编译期固定的版本比较，
   只有「远端更新」才认为有新版本。
3. 在同一个 release 的 assets 里找名字以 skyward-<tag>-<codename>- 开头、以 .zip
   结尾的那个。本机 codename 是 malbec，所以资源名必须是：

       skyward-v0.5.1-r2-malbec-<原厂版本号>.zip

   匹配只看两件事：名字以 skyward-<tag>-malbec- 开头、以 .zip 结尾。**前缀末尾那个
   连字符必须保留**，所以 skyward-v0.5.1-malbec.zip 是不匹配的；连字符后面写什么
   都可以，不写原厂版本号也不影响检测。
4. 该资源必须带 GitHub 记录的 digest（sha256:…），否则会被拒绝。
5. 下载时先请求资源的 API 地址（/releases/assets/<id>，带
   Accept: application/octet-stream），由 302 拿到真实地址；下载完按 SHA-256 校验，
   再解出 zip 里的镜像写进 recovery 分区。

## 本移植改了什么

上游把**更新源和自身版本都写死在二进制里**，device.toml 没有对应字段，改不了：

    pub const LATEST: &str = "https://api.github.com/repos/kirklin/skyward/releases/latest";
    pub const VERSION: &str = env!("CARGO_PKG_VERSION");   // 0.5.1

所以构建时用 scripts/patch-skyward.py 把这两处常量换掉：

- 更新源 → https://api.github.com/repos/youyucloud/Skyward-For-malbec/releases/latest
- 自身版本 → 仓库根目录 VERSION 文件里的值（当前 0.5.1-r1）

做法是把新字符串放进 .rela.plt 与 .rodata 之间、链接器留下的 384 字节对齐空隙——
那一段本来就在第一个可加载段的映射范围内，所以**不需要改任何程序头**。再把所有引用
它的 adrp+add、长度立即数、以及 .data.rel.ro 里的 (指针, 长度) 一起改过去。补丁先
校验上游原始字节，对不上就直接报错退出，不会产出半个坏镜像。

> 曾经试过把字符串追加到文件末尾并延长该段 filesz，结果开机直接
> "fatal runtime error: Unexpected TLS failure"：文件末尾那段（.comment、节头表）
> 和 .bss 在同一页，延长 filesz 后 .bss 被这些元数据填充而不是清零，全局变量全乱。

## 发一个版本

1. 改 VERSION，例如 0.5.1-r2；
2. 跑 scripts/build.ps1（或 build.sh）重新打包；
3. 把 artifacts/skyward-malbec-<VERSION>.img（产物名跟随 VERSION 自动生成）压成 zip，
   命名 skyward-<tag>-malbec-<任意>.zip，例如 skyward-v0.5.1-r2-malbec-recovery.zip；
4. 在 GitHub 建 release，tag 打 v0.5.1-r2，把 zip 传上去，**不要勾
   pre-release / draft**（releases/latest 会跳过它们）。

## 版本号的坑

semver 里 0.5.1-r1 是 0.5.1 的**预发布版**，也就是说：

- 0.5.1-r1 < 0.5.1；
- 0.5.1-r2 > 0.5.1-r1 ✓。

因为构建会把自己报成 VERSION 里的值，所以：

- 发 v0.5.1-r2 会被正确识别为「有新版」；
- **绝不能**把 release 打成 v0.5.1（等于版本倒退，检测不到）；
- 每次发版都要先改 VERSION 再打包，否则装上去之后仍报旧版本，会一直提示有新版本。
