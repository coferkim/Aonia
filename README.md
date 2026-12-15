<div align="center">

<img src="assets/brand/aonia.png" width="128" alt="Aonia 图标">

# Aonia

**液态玻璃风格的第三方网易云音乐跨平台客户端**

[![最新版本](https://img.shields.io/github/v/release/coferkim/Aonia?label=%E6%9C%80%E6%96%B0%E7%89%88%E6%9C%AC&color=3d485c)](https://github.com/coferkim/Aonia/releases/latest)
[![官网](https://img.shields.io/badge/%E5%AE%98%E6%96%B9%E7%BD%91%E7%AB%99-Aonia-3d485c)](https://coferkim.github.io/Aonia/)
[![下载量](https://img.shields.io/github/downloads/coferkim/Aonia/total?label=%E4%B8%8B%E8%BD%BD&color=3d485c)](https://github.com/coferkim/Aonia/releases)
[![Stars](https://img.shields.io/github/stars/coferkim/Aonia?label=Stars&color=3d485c)](https://github.com/coferkim/Aonia/stargazers)
![平台](https://img.shields.io/badge/Windows%20%C2%B7%20Android%20%C2%B7%20macOS%20%C2%B7%20Linux-555)
[![许可证](https://img.shields.io/badge/license-GPL--3.0-555)](LICENSE)

[官方网站](https://coferkim.github.io/Aonia/) · [下载 1.7.3](#下载) · [界面一览](#界面一览) · [功能](#功能) · [构建](#构建) · [使用指南](docs/guide.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/let-go-player.png">
  <img src="docs/media/hero-nowplaying.png" width="880" alt="FerKim 账号下 Aonia 正在播放《冬与你》（万乐体 / 鱼骨妹）与《Let Go》（Beau Young Prince），封面背景融合液态玻璃播放卡片与景深同步歌词">
</picture>

</div>

Aonia 使用 Flutter 与 Dart 构建，直连网易云音乐服务，无需自建后端。支持 Windows、Android、macOS 与 Linux，集成了液态玻璃光学折射、四种全屏歌词剧场、封面动态背景、音乐云盘上传与本地曲库管理。

> **1.7.3 重磅更新**：升级**双句歌词**并移除冗余阴影块；**统一四种全屏主题的顶部工具栏、底部液态玻璃悬浮播放条与右下角播放队列**；新增**软件背景（支持跟随歌曲封面或自定义本地图片并自由调节模糊度）**；新增**音乐云盘音频导入**与**本地音乐单曲 / 批量上传到云盘**；迷你播放栏默认升级为**通透液态玻璃折射**，默认主题色焕新为**石墨**；逐字歌词升级为**从左到右逐像素羽化扫光**；支持**边输入边搜索**与**排行榜封面飞入转场**；深度优化星轨 GPU 渲染帧率与英文整词叠影，并修复深色全屏标题文字与移动端黑胶旋转流畅度。

本项目与网易云音乐官方无关。歌曲、歌词和封面的版权归各自权利人所有，播放、下载和音质取决于曲目授权与账号权益。

---

## 界面一览

### 四种全屏歌词主题 · 统一交互排版

点击播放栏的全屏按钮进入沉浸剧场，在右上角打开主题调节或按 <kbd>T</kbd> 随时切换主题与深浅配色，右下角一键唤出播放队列，底部统一采用通透液态玻璃悬浮播放条。

#### 星轨（Orbit）· 《Let Go》— Beau Young Prince

把歌词安放在三维星河之中。镜头沿三维路径以临界阻尼平滑推进，长歌词自动匹配宽幅横排、上下分栏、阶梯或竖排阅读，逐字歌词从左向右平滑羽化点亮，英文叠影按完整单词浮现，并针对桌面端大幅优化了粒子图集与远景绘制帧率。

<img src="docs/media/lyrics-orbit.png" width="880" alt="全屏星轨主题播放 Beau Young Prince《Let Go》，展现英文整词叠影、逐字扫光与统一底部液态玻璃悬浮播放条">

#### 双句（Dual-Line）· 《冬与你》— 万乐体 / 鱼骨妹

由旧版「单句」全面升级。当前歌词居中柔和点亮，下方以纤细分隔线与轻景深预告下一句，轻点带时间戳的下一句即可直接跳转；纯净无杂块的通透背景让歌词像杂志版面一样呼吸。

<img src="docs/media/lyrics-duet.png" width="880" alt="全屏双句主题播放万乐体 / 鱼骨妹《冬与你》，居中主歌词配下一句预告与统一底部悬浮播放条">

#### 逐行黑胶（Classic Vinyl）· 《冬与你》— 万乐体 / 鱼骨妹

经典黑胶旋转唱片配前后文渐进景深模糊歌词——越远离当前句越柔和退后。横屏支持「默认」「唱片居右」「唱片右上」三种黑胶构图，移动端横屏唱片旋转采用单时钟平滑驱动，彻底告别掉帧卡顿。

<img src="docs/media/vinyl-fullscreen.png" width="880" alt="全屏逐行黑胶主题播放《冬与你》，左侧渐进景深歌词配右侧旋转黑胶唱片与统一液态玻璃控制条">

#### 对话（Dialogue）· 《Let Go》— Beau Young Prince

将每一句歌词排布为左右往复的渐变对话气泡。镜头随当前演唱柔和推近聚焦正在唱出的气泡，起唱前头像旁会跳动输入指示点，支持自定义背景图与双侧头像。

<img src="docs/media/lyrics-dialogue.png" width="880" alt="全屏对话主题播放《Let Go》，以左右头像与渐变气泡呈现歌词对话，底部统一悬浮播放条与队列按钮">

<details>
<summary><b>快捷键与歌词时间校准</b></summary>

- 按 <kbd>T</kbd> 打开/关闭全屏歌词主题面板，按 <kbd>L</kbd> 快速切换「逐行」与「双句」，按 <kbd>Esc</kbd> 逐层返回。
- 在主题面板点击「校准」：歌词偏慢按 <kbd>]</kbd> 提前 0.1 秒，偏快按 <kbd>[</kbd> 延后 0.1 秒（最多 ±15 秒），按曲目自动记忆在本机。
- 窗口获得焦点时按 <kbd>Space</kbd> 暂停/继续播放。

</details>

---

### 推荐首页、封面动态背景与真·通透液态玻璃

登录 **FerKim** 账号即可在首页浏览私人 FM「个人心动」、每日推荐（如《冬与你》《Let Go》）与 3D 磁吸歌单。开启「歌曲封面背景」后，整窗与标题栏随当前歌曲封面平滑交叉淡入；底部迷你播放栏默认采用**通透液态玻璃**折射光学透镜，随列表滚动折射真实色彩。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/discover-dark.png">
  <img src="docs/media/discover-light.png" width="880" alt="FerKim 账号下的推荐首页，展示每日推荐《冬与你》与《Let Go》及底部通透液态玻璃迷你播放栏">
</picture>

---

### 个人主页、播放队列与云盘互通

点击侧栏 **FerKim** 头像进入个人主页，集中查看听歌档案、创建与收藏的歌单以及多账号管理。右下角或迷你播放栏随时展开毛玻璃播放队列，快速查看《冬与你》《Let Go》等待播曲目并切歌。

<img src="docs/media/profile-ferkim.png" width="880" alt="FerKim 个人主页，默认石墨主题色搭配通透液态玻璃播放栏正在播放《冬与你》">

<img src="docs/media/glass-queue.png" width="880" alt="毛玻璃播放队列弹窗展示《冬与你》与《Let Go》等当前播放队列">

在 **我的音乐云盘** 中可直接点击「导入歌曲」上传本地音频文件，或点击「从本地曲库导入」批量挑歌上传；在 **本地音乐** 中也可通过单曲菜单或批量管理栏一键将本地音乐上传至网易云盘。

---

### 主题外观、软件背景与移动全场景适配

「显示与主题」默认选用克制高级的 **石墨** 配色（支持 18 种预设与自定义 RGB），玻璃浓度提供 **通透（液态玻璃）/ 均衡 / 浓郁** 三档，软件背景支持 **默认 / 歌曲封面 / 自定义图片** 并可实时拖动滑块调节模糊强度。

<img src="docs/media/settings.png" width="880" alt="1.7.3 设置页面，展示石墨默认主题色、通透/均衡/浓郁三档玻璃浓度以及跟随当前歌曲封面的软件背景与模糊度调节">

窄屏与移动端下，侧栏自动变形为底部液态玻璃导航胶囊，播放卡片呈现完整的渐进景深模糊与逐字左向右羽化扫光，并支持左右滑动封面切歌。

<img src="docs/media/mobile-preview.png" width="860" alt="移动端浅色推荐页与深色播放卡片，展示《冬与你》与《Let Go》的液态玻璃导航与逐字羽化歌词">

---

## 功能

<table>
<tr>
<td width="50%" valign="top">

**听歌、歌词与音效**

- 逐行黑胶、双句、星轨、对话四种统一排版的全屏歌词剧场
- 逐像素左向右羽化卡拉 OK 扫光、渐进景深模糊、翻译切换与 ±15 秒歌词校准
- 支持无损、Hi-Res、超清母带等音质与 0.75× 至 2.0× 倍速播放
- Windows 原生实时音效引擎（8 种预设 + 强度调节）与实验性离线「空间补算」
- Windows 与 Android 设备播放识曲、麦克风识曲及哼唱识别

</td>
<td width="50%" valign="top">

**云盘、本地与发现**

- **我的音乐云盘**：支持导入本地音频文件、从本地曲库选择上传与云盘歌词匹配
- **本地音乐**：文件夹多核增量扫描、标签封面歌词自动补全、单曲/批量上传至云盘
- **边输入边搜索**：防抖实时联想与结果直出，支持歌曲、歌手、专辑、歌单与用户
- 每日推荐、官方排行榜（封面飞入转场）、私人 FM、最近播放与歌单批量编辑下载
- 个人主页、音乐人主页、私信分享、楼层评论、歌曲百科与「一起听」同步房间

</td>
</tr>
<tr>
<td valign="top">

**液态玻璃与桌面体验**

- 真·通透光学液态玻璃折射、三档玻璃浓度与全局封面/自定义模糊背景
- 宽屏比例留白、3D 磁吸歌单封面、歌单逐行展开动效
- Windows 原生窗口缩放动画、置顶独立浮窗、超通透玻璃 MV 界面
- Windows 系统托盘、任务栏缩略图与全局媒体键
- 内置字体试用、自定义 TTF / OTF 字体、高刷新率与减少动态效果

</td>
<td valign="top">

**账号与安全更新**

- 扫码登录、手机号短信验证码登录与多账号安全切换
- Windows DPAPI / Android Keystore 本地加密保护登录凭证
- 断点续播与队列记忆（最多 1,000 首），非计费网络自动缓存完整听过的授权曲目
- Android 后台播放、系统相册选图、通知栏控制与耳机断开自动暂停
- 应用内检查更新、多线路下载与 SHA-256 完整性校验

</td>
</tr>
</table>

---

## 下载

推荐访问 **[Aonia 官方网站](https://coferkim.github.io/Aonia/#download)** 自动匹配你的设备，或前往 **[GitHub Releases (v1.7.3)](https://github.com/coferkim/Aonia/releases/tag/v1.7.3)** 直接下载。每个平台只需任选一种格式：

| 平台 | 推荐直链（v1.7.3） |
|---|---|
| **Windows x64**（大多数 Intel / AMD 电脑） | [Setup 安装向导](https://github.com/coferkim/Aonia/releases/download/v1.7.3/Aonia-Windows-x64-Setup.exe) · [MSI 安装包](https://github.com/coferkim/Aonia/releases/download/v1.7.3/Aonia-Windows-x64.msi) · [ZIP 便携版](https://github.com/coferkim/Aonia/releases/download/v1.7.3/Aonia-Windows-x64.zip) |
| **Windows ARM64** | [Setup 安装向导](https://github.com/coferkim/Aonia/releases/download/v1.7.3/Aonia-Windows-arm64-Setup.exe) · [MSI 安装包](https://github.com/coferkim/Aonia/releases/download/v1.7.3/Aonia-Windows-arm64.msi) · [ZIP 便携版](https://github.com/coferkim/Aonia/releases/download/v1.7.3/Aonia-Windows-arm64.zip) |
| **Android** | [通用 APK（推荐）](https://github.com/coferkim/Aonia/releases/download/v1.7.3/Aonia-Android.apk) · [arm64-v8a](https://github.com/coferkim/Aonia/releases/download/v1.7.3/Aonia-Android-arm64-v8a.apk) · [armeabi-v7a](https://github.com/coferkim/Aonia/releases/download/v1.7.3/Aonia-Android-armeabi-v7a.apk) |
| **macOS**（Apple Silicon 与 Intel） | [Universal ZIP](https://github.com/coferkim/Aonia/releases/download/v1.7.3/Aonia-macOS-universal.zip) |
| **Linux AMD64** | [DEB 安装包](https://github.com/coferkim/Aonia/releases/download/v1.7.3/Aonia-Linux-amd64.deb) · [tar.gz 压缩包](https://github.com/coferkim/Aonia/releases/download/v1.7.3/Aonia-Linux-amd64.tar.gz) |
| **Linux ARM64** | [DEB 安装包](https://github.com/coferkim/Aonia/releases/download/v1.7.3/Aonia-Linux-arm64.deb) · [tar.gz 压缩包](https://github.com/coferkim/Aonia/releases/download/v1.7.3/Aonia-Linux-arm64.tar.gz) |
| **完整性校验清单** | [SHA256SUMS.txt](https://github.com/coferkim/Aonia/releases/download/v1.7.3/SHA256SUMS.txt) |

- **Windows**：推荐使用 EXE 安装向导或 MSI 安装包；使用 ZIP 便携版时请完整解压并保留全部 DLL 与 `data/` 目录后运行 `aonia.exe`。
- **Android**：不确定处理器架构时直接下载 `Aonia-Android.apk`；覆盖升级需保持相同签名。
- **macOS**：解压后将 `aonia.app` 拖入「应用程序」（尚未经过 Apple 公证）。
- **Linux**：Ubuntu 22.04 及兼容发行版可使用 `sudo apt install ./Aonia-Linux-amd64.deb` 安装，需 GTK 3 与 GStreamer 音频插件。

<details>
<summary><b>校验下载文件的 SHA-256</b></summary>

下载同版本的 [`SHA256SUMS.txt`](https://github.com/coferkim/Aonia/releases/download/v1.7.3/SHA256SUMS.txt)，在 Windows PowerShell 中计算本地文件哈希并核对：

```powershell
Get-FileHash .\Aonia-Windows-x64-Setup.exe -Algorithm SHA256
```

</details>

遇到问题或有功能建议，欢迎在 [Issues](https://github.com/coferkim/Aonia/issues) 反馈，或查阅 [使用指南](docs/guide.md)。

---

## 构建

项目基于 Flutter 3.50.1 与 Dart 3.14。安装锁定依赖并运行静态分析与测试：

```sh
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub
```

<details>
<summary><b>各平台打包命令</b></summary>

**Windows（Visual Studio C++ 桌面开发工作负载）：**
```powershell
flutter build windows --release
./tool/package_windows.ps1 -Architecture x64
```

**Android（JDK 21 + Android SDK 36，通过 `AONIA_ANDROID_SIGNING` 或 `android/key.properties` 提供签名）：**
```sh
flutter build apk --release --target-platform=android-arm,android-arm64
flutter build apk --release --split-per-abi --target-platform=android-arm,android-arm64
```

**Linux 与 macOS：**
```sh
flutter build linux --release && bash tool/package_linux.sh
flutter config --no-enable-macos-arm64-only && flutter build macos --release
```

完整自动化流水线见 [.github/workflows/desktop-builds.yml](.github/workflows/desktop-builds.yml)。

</details>

## 贡献者

<a href="https://github.com/coferkim/Aonia/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=coferkim/Aonia" alt="贡献者">
</a>

感谢每一位参与开发、提交 PR 与反馈建议的朋友。

## 致谢

- [NeteaseCloudMusicApiEnhanced/api-enhanced](https://github.com/NeteaseCloudMusicApiEnhanced/api-enhanced) · 网易云音乐接口协议适配参考
- [Flutter](https://flutter.dev) 与 [cupertino_ui](https://pub.dev/packages/cupertino_ui) · 跨平台渲染与界面基础
- [audioplayers](https://pub.dev/packages/audioplayers) 与 [audio_service](https://pub.dev/packages/audio_service) · 音频播放与媒体会话支持
- [nya-owo/cloudy](https://github.com/nya-owo/cloudy) · README 排版灵感参考

## 许可证

[GPL-3.0](LICENSE) · [第三方许可声明](THIRD_PARTY_NOTICES.md)
