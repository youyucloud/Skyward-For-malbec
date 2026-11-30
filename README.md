# Skyward for Lenovo Xiaoxin Pad Pro 13
为 **联想小新平板pro13** (malbec) 适配的 [Skyward recovery](https://github.com/kirklin/skyward) 。

本仓库为 Skyward 的 [yupei（小米平板 8）recovery](https://github.com/d2su8/SkywardRecovery-for-Xiaomi-Pad8-yupei) 适配到 TB376FC;

## 做了哪些适配
- **底层适配**：以原厂 recovery 为底座修补 /config、/vendor、/system_root 等 init 目录和 USB 配置。只把 recovery 服务替换成 Skyward，并加入 malbec 的 `device.toml`。
- **屏幕与触控适配**：参考yupei的Skyward项目提供的侧导航、右侧内容的双栏布局，让 Skyward 在 3504×2190 的面板上正确排版，从原厂vbmeta提取的触摸固件，修复了不同面板下驱动不适配的问题。
- **网络适配**：添加原厂驱动使WCN7750调用正常，添加三个开机脚本wlan-up.sh 起 WLAN 驱动链并固定 MAC、wlan-ps.sh 持续关闭射频省电、sensor-up.sh 放开传感器节点权限，尽量避免获取ip地址过久的问题。
- **更新通道适配**：将Skyward更新定向到此仓库已实现远程更新功能。

## 如何安装
注：此recovery仅在官方系统 **ZUXOS 2.0.10.485** 测试并验证，其他版本刷入可能导致设备卡在bootloder界面，刷机之前请提前备份必要分区！！！
- 1.确认设备为TB376FC并解锁Bootloder；
- 2.前往[Releases](https://github.com/d2su8/SkywardRecovery-for-Xiaomi-Pad8-yupei/releases)下载名字包含**malbec**后缀为.zip的文件并解压
- 3.打开USB调试授权后输入一下命令：
```sh
adb reboot fastboot     #设备会自动重启，稍等片刻后确认当前设备为FastbootD模式执行下一步
fastboot getvar current-slot        #这里假设命令返回为A
fastboot flash recovery_a skyward-malbec-0.5.1.img       #这里以0.5.1版本为例，不同版本需要修改版本号
```
- 4.提示OKAY后手动重启到bootloder，后输入
 ```sh
fastboot reboot recovery
```
 或手动选择Recovery mode

## 已知问题
- 1.连接wifi时可能出现卡在获取ip地址过久导致显示无法获取ip地址，已添加开机脚本尽量避免此问题。(解决方法：等待约40秒后即可显示已连接)。
- 2.遇到进入recovery模式时卡在开机logo界面的情况时刷回官方recovery后vbmeta校验不通过导致设备卡在fastboot模式。(解决方法：进入9008刷一遍官方固件，无需重刷super分区)。

 ## 已修复的问题
- 1.界面无WLAN按键，无法使用WLAN的问题
- 2.屏幕无法自动旋转，仅能横屏使用的问题
- 3.Skyward更新显示没有本机的安装包的问题

## 许可与致谢

- 代码：[GPL-3.0-or-later](LICENSE)，来自
  [kirklin/skyward](https://github.com/kirklin/skyward) 0.5.1
  （commit `43ec6da`）。
- 相关项目参考：
  [d2su8/SkywardRecovery-for-Xiaomi-Pad8-yupei](https://github.com/d2su8/SkywardRecovery-for-Xiaomi-Pad8-yupei)
  特别感谢此项目提供的方案与新特新！！！
- 感谢[SUkiSU Nova](https://git.zako.shirkneko.top:20004/shirkneko/SukiSU)提供的管理器与su方案
- 感谢：deepseek-v4.1v-flash

### 题外话
   这是我的第一个项目也是第一次的编辑与制作的项目，有很多不完善的地方敬请谅解。
   **特别注意** 此项目的大部分工作都由 **ai** 完成，许多地方可能会出现大量错误，如发现问题请提交issues我会尽我所能修复，感激不尽。
