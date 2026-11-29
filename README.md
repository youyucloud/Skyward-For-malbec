# Skyward for Lenovo Xiaoxin Pad Pro 13
为 **联想小新平板pro13** (malbec) 适配的 Skyward recovery。
[原项目地址](https://github.com/kirklin/skyward) 

本仓库为 Skyward 0.5.1 的 yupei（小米平板 8）recovery [项目地址](https://github.com/d2su8/SkywardRecovery-for-Xiaomi-Pad8-yupei) 适配到 TB376FC：

## 做了哪些适配
- **底层适配**：以原厂 recovery 为底座修补 /config、/vendor、/system_root 等 init 目录和 USB 配置。只把 recovery 服务替换成 Skyward，并加入 malbec 的 `device.toml`；
- **屏幕与触控适配**:参考yupei的Skyward项目提供的侧导航、右侧内容的双栏布局，让 Skyward 在 3504×2190 的面板上正确排版，从原厂vbmeta提取的触摸固件，修复了不同面板下驱动不适配的问题。

## 如何安装
注：此recovery仅在官方系统 **ZUXOS 2.0.10.485** 测试并验证，刷机之前请提前备份必要分区！！！
- 1.确认设备为TB376FC并解锁Bootloder；
- 2.前往[Releases](https://github.com/d2su8/SkywardRecovery-for-Xiaomi-Pad8-yupei/releases)下载名字包含**malbec**后缀为.zip的文件并解压
- 3.打开USB调试授权后输入一下命令：
```sh
adb reboot fastboot     #设备会自动重启，稍等片刻后确认当前设备为FastbootD模式执行下一步
fastboot getvar current-slot        #这里假设命令返回为A
fastboot flash recovery_a skyward-malbec-0.5.1-r1.img
```
- 4.提示OKAY后手动重启到bootloder，后输入
 ```sh
fastboot reboot recover
```
 或手动选择Recovery mode

## 已知问题
 1.自动旋转不可用
 2.WALN不可用
 3.遇到进入recovery模式时卡在开机logo界面的情况时刷回官方recovery后vbmeta校验不通过导致设备卡在fastboot模式(解决方法：进入9008刷一遍官方固件，可以不刷super分区)

## 许可与致谢

- 代码：[GPL-3.0-or-later](LICENSE)，来自
  [kirklin/skyward](https://github.com/kirklin/skyward) 0.5.1
  （commit `43ec6da`）。
- 相关参考：
  [d2su8/SkywardRecovery-for-Xiaomi-Pad8-yupei](https://github.com/kirklin/skyward)
  若侵权请联系我，感激不尽
- 本项目不是小米或联想的官方项目；刷机风险自负，务必保留原厂 recovery
  与数据备份。
### 题外话
    这是我的第一个项目也是第一次的编辑与制作，有很多不完善的地方敬请谅解。
    此项目的大部分工作都由ai完成，许多地方都没有进行验证可能会出现大量错误，如发现问题请提交issues我会尽我所能修复，感激不尽。
