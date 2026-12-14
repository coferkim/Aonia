<div align="center">

<img src="assets/brand/aonia.png" width="128" alt="Aonia 图标">

# Aonia

**液态玻璃风格的第三方网易云音乐跨平台客户端**

[![最新版本](https://img.shields.io/github/v/release/coferkim/Aonia?label=%E6%9C%80%E6%96%B0%E7%89%88%E6%9C%AC&color=bf2951)](https://github.com/coferkim/Aonia/releases/latest)
[![下载量](https://img.shields.io/github/downloads/coferkim/Aonia/total?label=%E4%B8%8B%E8%BD%BD&color=bf2951)](https://github.com/coferkim/Aonia/releases)
[![Stars](https://img.shields.io/github/stars/coferkim/Aonia?label=Stars&color=bf2951)](https://github.com/coferkim/Aonia/stargazers)
![平台](https://img.shields.io/badge/Windows%20%C2%B7%20Android%20%C2%B7%20macOS%20%C2%B7%20Linux-555)
[![许可证](https://img.shields.io/badge/license-GPL--3.0-555)](LICENSE)

[下载](#下载) · [界面一览](#界面一览) · [功能](#功能) · [构建](#构建) · [使用指南](docs/guide.md)

<img src="docs/media/hero-nowplaying.png" width="860" alt="Aonia 正在播放《蝶恋》（梶），悬浮卡片中同时展示黑胶封套与同步歌词">

</div>

Aonia 用 Flutter 和 Dart 构建，直接连接网易云音乐服务，无需自建后端。你可以在电脑和手机上听每日推荐、整理歌单、播放本地音乐，也可以在 Windows 上把歌词单独放在桌面一角。

**1.7.2** 重构了星轨的三维平滑运镜与长歌词多样式排版（横排宽屏漫游、上下错落分栏、大小反差双行、三阶梯排布与纯中文竖排阅读），新增内置字体、宽屏比例留白、更易拖动的桌面滚动条、超通透玻璃 MV 界面、原生 Windows 窗口动画与更柔和的逐字高亮过渡，并支持安卓系统相册选图。全屏时可以在逐行黑胶、单句、星轨和对话四种歌词主题之间切换。

本项目与网易云音乐官方无关。歌曲、歌词和封面的版权归各自权利人所有，播放、下载和音质取决于曲目授权与账号权益。

## 界面一览

### 四种全屏歌词主题

点击播放栏的全屏按钮，再点右下角的调节按钮，或按 <kbd>T</kbd> 打开歌词主题面板。也可以在「设置 → 显示与主题 → 全屏样式」里预先选好主题和深浅配色。

**星轨** 把歌词放在三维空间里。镜头沿弯曲的路径单向推进，远处的歌词逐渐靠近、变清晰。歌曲带有逐字时间时，唱到的字会高亮，部分句子还会连续弹出几枚叠影。

<img src="docs/media/lyrics-orbit.webp" width="860" alt="星轨主题中，当前歌词与远处的两句歌词沿三维路径排列">

星轨的发光、景深、叠字和流光可以分别开关。只有逐行时间的歌曲可以用流光带出整句歌词。

**对话** 让歌词在两侧气泡间交替出现。起唱前，下一条消息的头像旁会跳动三个点。唱到这一句时，文字在同一个气泡里展开。左右顺序按歌词行编排，适合把一首歌读成一段对话。

<img src="docs/media/lyrics-dialogue.webp" width="860" alt="对话主题以左右头像和渐变气泡展示歌词">

星轨和对话可以分别设置本地背景图，对话还可以更换左右两侧的头像。支持 JPG、PNG 和 WebP，每张图片不超过 20 MB。

**单句** 在前奏显示歌名与歌手，开唱后只保留当前一句。**逐行** 则能看到前后文，点击带有时间的歌词即可跳到对应位置。按 <kbd>L</kbd> 可从逐行切到单句，或从其他主题回到逐行。

<img src="docs/media/vinyl-fullscreen.png" alt="逐行主题中的旋转黑胶与《蝶恋》（梶）同步歌词">

在逐行主题下，横屏可选「默认」「唱片居右」「唱片右上」三种唱片位置。

<img src="docs/media/vinyl-styles.png" alt="逐行主题下的三种黑胶布局">

<details>
<summary><b>歌词快了或慢了，怎么调？</b></summary>

在全屏主题面板点「校准」。歌词出现太晚就点「提前」或按 <kbd>]</kbd>，出现太早就点「延后」或按 <kbd>[</kbd>。每次调整 0.1 秒，最多提前或延后 15 秒。Aonia 会按歌曲在本机记住调整值，也可以恢复原始时间。

</details>

### 推荐首页与 3D 磁吸歌单

首页可以刷新每日推荐，或从「个人心动」开启私人 FM。鼠标滑过封面时，当前卡片会抬起，周围的卡片跟着指针向内倾斜。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/discover-dark.png">
  <img src="docs/media/discover-light.png" alt="推荐首页与底部迷你播放栏">
</picture>

从推荐页、侧栏打开歌单，或切换到另一张歌单，首屏歌曲会自上而下逐行展开。直接滚动就能立即浏览后面的歌曲。悬停时封面微微抬起，正在播放的歌曲保留自己的标记。

<img src="docs/media/discover-tilt.png" alt="鼠标悬停在推荐歌单上，附近的封面跟随指针倾斜">

### 液态玻璃播放栏、队列与独立浮窗

点击迷你唱片展开播放卡片，旋转中的封面会沿当前角度回正。拖动进度条时，两端显示时间。打开队列即可查看封面和歌手、切换歌曲或调整播放方式。

<img src="docs/media/glass-queue.png" alt="液态玻璃播放栏与队列弹窗">

在 Windows 上，点击卡片右上角的双窗口图标，可以把播放器分离成置顶浮窗。鼠标移开后，控件自动隐藏。关闭浮窗时音乐继续播放。

<img src="docs/media/floating-player.png" alt="浅色与深色模式下的 Windows 独立浮窗">

### 个人主页与多账号管理

点击头像即可查看听歌档案、歌单、关注和粉丝，也能为主页选择本地背景图。

<img src="docs/media/profile-ferkim.png" alt="个人主页中的资料、听歌档案与歌单">

支持扫码与手机号短信验证码登录。进入「账号管理」可添加或切换账号。Windows 使用 DPAPI，Android 使用 Keystore 保护本机保存的登录状态。

<img src="docs/media/account-manager.png" alt="账号管理页中的当前账号和已保存账号">

### 外观、高刷新率与移动适配

在「显示与主题」中可以选择跟随系统、浅色或深色，从 18 种预设主题色中选择，也可以输入 RGB 色值。全屏歌词、星轨粒子和对话气泡沿用主题色。玻璃浓度有通透、均衡、浓郁三档，刷新率默认 60 Hz，可按屏幕能力调整。

<img src="docs/media/settings.png" alt="设置页中的显示模式、主题色、玻璃浓度与刷新率选项">

窄屏下侧栏会收到底部。左右滑动歌曲封面即可切歌。在桌面全屏或 Android 的星轨、对话主题下，闲置 2.6 秒后控件会淡出，移动鼠标或轻触屏幕即可唤回。想减少镜头移动与摇摆，可打开「设置 → 显示与主题 → 减少动态效果」。

<img src="docs/media/mobile-preview.png" alt="移动端推荐页与歌词播放卡片">

## 功能

<table>
<tr>
<td width="50%" valign="top">

**听歌与音效**

- 逐行、单句、星轨、对话四种全屏主题，支持歌词校准与翻译
- 本地音乐、音乐云盘、云盘歌词匹配与自定义歌词
- 支持无损、Hi-Res、超清母带等音质与 0.75× 至 2.0× 倍速播放
- Windows 原生实时音效引擎，提供 8 种预设和强度调节
- 可对队列或指定歌单进行离线「空间补算」
- Windows 与 Android 支持设备播放识曲、麦克风识曲和哼唱识别

</td>
<td width="50%" valign="top">

**发现与社交**

- 每日推荐、官方排行榜、私人 FM 和最近播放
- 搜索歌曲、歌手、专辑、歌单与用户，批量管理搜索历史
- 歌单内筛选、排序、批量编辑和下载
- 个人主页、音乐人主页、听歌档案和动态笔记
- 私信、歌曲分享、楼层评论与歌曲百科
- 「一起听」房间同步播放（实验功能）
- 符合条件的普通用户可看广告领取听歌时长

</td>
</tr>
<tr>
<td valign="top">

**界面与动效**

- 液态玻璃边缘折射与三档玻璃浓度
- 宽屏侧栏、窄屏底栏与触控播放卡片
- 歌单封面跟随指针、详情页封面转场与逐行展开
- 迷你播放栏、可拖动的播放卡片与 Windows 置顶浮窗
- 自定义主题色、本地 TTF / OTF 字体、高刷新率与减少动态效果

</td>
<td valign="top">

**账号与体验**

- 扫码登录、短信验证码登录与多账号切换
- 保存队列（最多 1,000 首）、进度和播放方式，重启后可继续播放
- 非计费网络下可自动缓存完整听过的授权曲目
- Windows 系统托盘、任务栏缩略图和系统媒体键
- Android 后台播放、通知栏控制与耳机断开自动暂停
- 应用内检查更新，Windows 与 Android 支持下载安装和 SHA-256 校验

</td>
</tr>
</table>

<details>
<summary><b>常用操作</b></summary>

- 窗口获得焦点时，按空格暂停或继续播放。
- 全屏时按 <kbd>Esc</kbd> 可逐层返回，依次退出校准、主题面板和全屏。
- Windows 关闭主窗口后默认收进系统托盘。右键托盘图标，选择「退出 Aonia」可彻底退出。
- 更多操作与缓存、隐私说明见[使用指南](docs/guide.md)。

</details>

## 下载

前往 [GitHub Releases](https://github.com/coferkim/Aonia/releases/latest) 下载对应设备的文件。大多数 Intel 或 AMD 电脑选 **Windows x64**，不确定 Android 设备架构时选 **通用 APK**。每个平台只需下载一种格式。

| 平台 | 文件 |
|---|---|
| Windows x64 | `Aonia-Windows-x64-Setup.exe` · `Aonia-Windows-x64.msi` · `Aonia-Windows-x64.zip` |
| Windows ARM64 | `Aonia-Windows-arm64-Setup.exe` · `Aonia-Windows-arm64.msi` · `Aonia-Windows-arm64.zip` |
| Android 通用 | `Aonia-Android.apk` |
| Android 64 位 ARM | `Aonia-Android-arm64-v8a.apk` |
| Android 32 位 ARM | `Aonia-Android-armeabi-v7a.apk` |
| macOS（Intel 与 Apple Silicon） | `Aonia-macOS-universal.zip` |
| Linux AMD64 | `Aonia-Linux-amd64.deb` · `Aonia-Linux-amd64.tar.gz` |
| Linux ARM64 | `Aonia-Linux-arm64.deb` · `Aonia-Linux-arm64.tar.gz` |

- **Windows** 可选 EXE 安装向导、MSI 安装包或 ZIP 便携版。使用便携版时请完整解压，保留 DLL 和 `data/`，再运行 `aonia.exe`。
- **Android** 首次安装时系统可能询问是否允许当前应用安装 APK。覆盖升级需要相同包名和签名。
- **macOS** 解压后把 `aonia.app` 移到「应用程序」。此版本尚未经过 Apple 公证。
- **Linux** 在 Ubuntu 22.04 或兼容系统上可以用 `sudo apt install ./Aonia-Linux-amd64.deb` 安装，ARM64 设备请换成对应文件名。使用压缩包时，解压后运行 `aonia/aonia`。需要 GTK 3、GStreamer 及音频解码插件。

macOS 和 Linux 目前为实验性支持，应用内可以检查版本，更新包需要手动下载。

<details>
<summary><b>如何核对下载文件？</b></summary>

在同一版本的发布页下载 `SHA256SUMS.txt`，计算安装包的 SHA-256，再与清单中同名文件的值对照。在 Windows 的 PowerShell 中可运行以下命令。

```powershell
Get-FileHash .\Aonia-Windows-x64.zip -Algorithm SHA256
```

如果校验值不一致，请勿运行该文件，重新从项目发布页下载。

</details>

遇到问题或有建议，欢迎提交 [Issue](https://github.com/coferkim/Aonia/issues)。

## 构建

项目使用 Flutter 3.50.1 和 Dart 3.14。在项目根目录安装锁定的依赖并运行检查。

```sh
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub
```

<details>
<summary><b>Windows</b></summary>

安装 Visual Studio 的「使用 C++ 的桌面开发」工作负载。在 x64 环境下构建并打包便携版。

```powershell
flutter build windows --release
./tool/package_windows.ps1 -Architecture x64
```

在 Windows ARM64 设备上使用原生 ARM64 Flutter 工具链，将打包参数改为 `-Architecture arm64`。

</details>

<details>
<summary><b>Android</b></summary>

使用 JDK 21、Android SDK 36 和 Build Tools 36.0.0。发布构建需要签名。将环境变量 `AONIA_ANDROID_SIGNING` 指向仓库外的 Java properties 文件，或使用本地的 `android/key.properties`。配置中需要 `storeFile`、`storePassword`、`keyAlias` 和 `keyPassword`。请勿提交密钥库或签名配置。

```sh
flutter build apk --release --target-platform=android-arm,android-arm64
flutter build apk --release --split-per-abi --target-platform=android-arm,android-arm64
```

</details>

<details>
<summary><b>Linux 与 macOS</b></summary>

在 Linux 主机上构建应用、DEB 和压缩包。

```sh
flutter build linux --release
bash tool/package_linux.sh
```

在安装了 Xcode 的 Mac 上构建通用应用。

```sh
flutter config --no-enable-macos-arm64-only
flutter build macos --release
```

桌面构建环境与各平台检查步骤见 [GitHub Actions 工作流](.github/workflows/desktop-builds.yml)。

</details>

## 贡献者

<a href="https://github.com/coferkim/Aonia/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=coferkim/Aonia" alt="贡献者">
</a>

感谢每一位参与开发、提交 PR 与反馈 Issue 的朋友。

## 致谢

- [NeteaseCloudMusicApiEnhanced/api-enhanced](https://github.com/NeteaseCloudMusicApiEnhanced/api-enhanced) · 网易云音乐协议与接口适配参考
- [Flutter](https://flutter.dev) 与 [cupertino_ui](https://pub.dev/packages/cupertino_ui) · 跨平台渲染与界面基础
- [audioplayers](https://pub.dev/packages/audioplayers) 与 [audio_service](https://pub.dev/packages/audio_service) · 音频播放与系统媒体会话支持
- [nya-owo/cloudy](https://github.com/nya-owo/cloudy) · README 排版结构灵感参考

## 许可证

[GPL-3.0](LICENSE) · [第三方许可声明](THIRD_PARTY_NOTICES.md)
