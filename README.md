# Skyward for Lenovo Xiaoxin Pad Pro 13
为 **联想小新平板pro13** (malbec) 适配的 Skyward recovery。
[原项目地址](https://github.com/kirklin/skyward) 

本仓库为 Skyward 0.5.1 的 yupei（小米平板 8）recovery [项目地址](https://github.com/d2su8/SkywardRecovery-for-Xiaomi-Pad8-yupei) 适配到 TB376FC：

- 以 **TB376FC 原厂 recovery** 为底，保留 malbec 的 init、fstab、内核模块；
- 只把 recovery 服务替换成 Skyward，并加入 malbec 的 `device.toml`；
- 附带一个从上游 `skyward-pack` 0.5.1 裁剪的迷你打包器，Windows/Linux 都能构建；
- 构建脚本从给定的源镜像直接提取 Skyward 二进制，不依赖手工解包。

##做了哪些适配
- **底层适配**:以原厂 recovery 为底座修补 /config、/vendor、/system_root 等 init 目录和 USB 配置。
- **屏幕与触控适配**:参考yupei的Skyward项目提供的侧导航、右侧内容的双栏布局，让 Skyward 在 3504×2190 的面板上正确排版。

##如何安装
注：此recovery仅在官方系统 **ZUXOS 2.0.10.485** 测试并验证，刷机之前请提前备份必要分区！！！
1.确认设备为TB376FC并解锁Bootloder，确认当前AB槽位并备份当前槽位的recovery
2.前往[Releases](https://github.com/d2su8/SkywardRecovery-for-Xiaomi-Pad8-yupei/releases)下载名字包含**malbec**后缀为.zip的文件并解压
3.打开USB调试授权后输入一下命令：
```sh
adb reboot fastboot     #设备会自动重启，稍等片刻后确认当前设备为FastbootD模式执行下一步
fastboot getvar current-slot        #这里假设命令返回为A
fastboot flash recovery_a 
```
