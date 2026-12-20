<div align="center">

<img src="assets/brand/aonia.png" width="128" alt="Aonia 图标">

# Aonia

**液态玻璃风格的第三方网易云音乐跨平台客户端**

[![官方网站](https://img.shields.io/badge/%E5%AE%98%E6%96%B9%E7%BD%91%E7%AB%99-Aonia-2f3542)](https://coferkim.github.io/Aonia/)
[![下载量](https://img.shields.io/github/downloads/coferkim/Aonia/total?label=%E4%B8%8B%E8%BD%BD&color=2f3542)](https://github.com/coferkim/Aonia/releases/latest)
[![Stars](https://img.shields.io/github/stars/coferkim/Aonia?label=Stars&color=2f3542)](https://github.com/coferkim/Aonia/stargazers)
![平台](https://img.shields.io/badge/Windows%20%C2%B7%20Android%20%C2%B7%20macOS%20%C2%B7%20Linux-555)
[![许可证](https://img.shields.io/badge/license-GPL--3.0-555)](LICENSE)

[官方网站](https://coferkim.github.io/Aonia/) · [下载](#下载) · [界面一览](#界面一览) · [功能](#功能) · [构建](#构建) · [使用指南](docs/guide.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/let-go-player.png">
  <img src="docs/media/hero-nowplaying.png" width="880" alt="FerKim 账号下 Aonia 正在播放《冬与你》（万乐体 / 鱼骨妹）与《Let Go》（Beau Young Prince），封面背景融合液态玻璃播放卡片与景深同步歌词">
</picture>

</div>

Aonia 使用 Flutter 与 Dart 构建，直连网易云音乐服务，无需自建后端。支持 Windows、Android、macOS 与 Linux，包含真·通透液态玻璃折射、七种统一排版的全屏歌词剧场、封面与自定义模糊背景、音乐云盘上传以及本地曲库管理。

本项目与网易云音乐官方无关。歌曲、歌词和封面的版权归各自权利人所有，播放、下载和音质取决于曲目授权与账号权益。

---

## 界面一览

### 七种全屏歌词剧场 · 实录动效

点击播放栏的全屏按钮进入沉浸剧场，在右上角打开主题调节或按 <kbd>T</kbd> 切换主题与深浅配色，右下角随时唤出播放队列，底部统一为通透液态玻璃悬浮播放条，静置片刻自动隐去不挡视线。

#### 星轨（Orbit）· 《Let Go》— Beau Young Prince

把歌词安放在三维星河之中。镜头沿三维路径平滑推进，长歌词自动匹配宽幅横排、上下分栏、阶梯或竖排阅读，逐字歌词从左向右平滑羽化扫光，英文叠影按完整单词浮现。

<img src="docs/media/lyrics-orbit.webp" width="880" alt="全屏星轨动效实录：Beau Young Prince《Let Go》三维镜头推进与逐字扫光">

#### 双句（Dual-Line）· 《冬与你》— 万乐体 / 鱼骨妹

当前歌词居中柔和点亮，下方以细微分隔线与轻景深预告下一句，轻点带时间戳的下一句可直接跳转；通透纯净的氛围背景与柔和星尘粒子相伴呼吸。

<img src="docs/media/lyrics-duet.webp" width="880" alt="全屏双句动效实录：万乐体 / 鱼骨妹《冬与你》居中主歌词与下一句预告切换">

#### 逐行黑胶（Classic Vinyl）· 《冬与你》— 万乐体 / 鱼骨妹

旋转黑胶唱片搭配前后文渐进景深模糊歌词——越远离当前句越柔和退后。横屏支持「默认」「唱片居右」「唱片右上」三种黑胶构图，移动端横屏唱片单时钟平滑旋转。

<img src="docs/media/vinyl-fullscreen.webp" width="880" alt="全屏逐行黑胶动效实录：《冬与你》黑胶匀速旋转与景深同步歌词滚动">

#### 对话（Dialogue）· 《Let Go》— Beau Young Prince

将每句歌词排布为左右往复的渐变对话气泡。镜头随演唱轻柔推近当前气泡，起唱前头像旁会跳动输入提示点，支持自定义背景图与双侧头像。

<img src="docs/media/lyrics-dialogue.webp" width="880" alt="全屏对话动效实录：《Let Go》输入提示点与镜头柔和聚焦对话气泡">

#### 纸面歌词（Paper Lyrics）

参考 CapCut 3D Lyrics 的排版纵深：多行歌词沿纵深轴纵向排成透视倾斜的一列，当前句居中清晰点亮，上方远句渐次缩小退远，下方近句放大并以景深模糊迎面而来；整体随演唱逐句缓缓向上滚动，歌词平面带极轻的悬浮摇摆，让文字像在空间里流动。

#### 3D歌词·左倾 / 右倾（3D Lyrics Tilt）

在纸面歌词的基础上借来**一本摊开的书的角度**：舞台从正中被分为左右两半，两半各自以中线为轴向外翻开约 35.5°（两侧夹角约 109°，像一本摊开到接近平放的书，落在 90°–120° 之间），外缘离镜头最近、字最大，靠中线的一侧折向远处、逐渐缩小并柔和淡出。画面上**不画书**——没有书页底色、页框、中缝阴影或 V 形页边，歌词与封面只是以这个折角悬浮在空间里。**左倾**时左半是随演唱缓缓上滚的歌词，右半是同样随角度倾斜的专辑封面（带投影）与歌名、歌手、专辑；**右倾**镜像互换（歌词在右半、封面在左半）。歌词字号、行高与行距直接取「逐行」场景的行规格（宽屏 36 / 短屏 26 / 竖屏等 28，行距为行高加两倍行内边距，长句只在超出半屏时才等比缩小），聚焦句下方显示四句、上方最多五句（屏幕够高时自动多向上扩展一句），整体均匀铺满；排版角度固定不晃动、字不抖动。超长歌词会自动收缩在各自半屏内，不会越过中线；手机竖屏同样保持两半折合的构图。

<details>
<summary><b>快捷键与歌词时间校准</b></summary>

- 按 <kbd>T</kbd> 打开/关闭全屏歌词主题面板，按 <kbd>L</kbd> 在「逐行」与「双句」间快速切换，按 <kbd>Esc</kbd> 逐层返回。
- 在主题面板点击「校准」：歌词偏慢按 <kbd>]</kbd> 提前 0.1 秒，偏快按 <kbd>[</kbd> 延后 0.1 秒（最多 ±15 秒），按曲目记忆在本机。
- 窗口获得焦点时按 <kbd>Space</kbd> 暂停/继续播放。

</details>

---

### 推荐首页、封面动态背景与通透液态玻璃

登录 **FerKim** 账号即可在首页浏览私人 FM「个人心动」、每日推荐（《冬与你》《Let Go》等）与 3D 磁吸歌单。开启「歌曲封面背景」后，整个窗口与标题栏随当前歌曲封面平滑过渡；底部迷你播放栏默认采用**通透液态玻璃**折射光学透镜，列表内容滑过时自然折射色彩。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/discover-dark.png">
  <img src="docs/media/discover-light.png" width="880" alt="FerKim 账号下的推荐首页，展示每日推荐《冬与你》与《Let Go》及底部通透液态玻璃迷你播放栏">
</picture>

---

### 个人主页、播放队列与音乐云盘

点击侧栏 **FerKim** 头像进入个人主页，集中查看听歌档案、创建与收藏的歌单以及多账号管理。右下角或迷你播放栏随时展开毛玻璃播放队列，快速查看《冬与你》《Let Go》等待播曲目并切歌。

<img src="docs/media/profile-ferkim.png" width="880" alt="FerKim 个人主页，石墨主题色搭配通透液态玻璃播放栏正在播放《冬与你》">

<img src="docs/media/glass-queue.png" width="880" alt="毛玻璃播放队列弹窗展示《冬与你》与《Let Go》等待播曲目">

在 **我的音乐云盘** 中可直接点击「导入歌曲」上传本地音频文件，或点击「从本地曲库导入」批量挑歌上传；在 **本地音乐** 中也可以通过单曲菜单或批量管理栏一键上传至网易云盘。

---

### 主题外观、软件背景与移动端体验

「显示与主题」默认采用克制的**石墨**主题色（提供 18 种预设与自定义 RGB），玻璃浓度支持**通透（液态玻璃）/ 均衡 / 浓郁**三档切换，软件背景支持**默认 / 歌曲封面 / 自定义图片**，并可实时滑动调节背景模糊强度。

<img src="docs/media/settings.png" width="880" alt="设置页面展示石墨默认主题色、通透/均衡/浓郁三档玻璃浓度以及跟随当前歌曲封面的软件背景与模糊度调节">

窄屏与手机端下，侧栏自动收束为底部液态玻璃导航胶囊；播放卡片提供完整的渐进景深模糊歌词与从左向右逐像素羽化扫光，并支持左右滑动封面切歌。

<img src="docs/media/mobile-preview.png" width="860" alt="移动端浅色推荐页与深色播放卡片，展示《冬与你》与《Let Go》的液态玻璃导航与逐字羽化歌词">

---

## 功能

<table>
<tr>
<td width="50%" valign="top">

**听歌、歌词与音效**

- 逐行黑胶、双句、星轨、对话、纸面歌词与左倾 / 右倾 3D歌词七种统一排版的全屏歌词剧场
- 从左向右逐像素羽化扫光、渐进景深模糊、翻译切换与 ±15 秒歌词校准
- 无损、Hi-Res、超清母带等音质切换与 0.75× 至 2.0× 倍速播放
- Windows 原生实时音效引擎（8 种预设 + 强度调节）与实验性离线「空间补算」
- Windows 与 Android 设备播放识曲、麦克风识曲及哼唱识别

</td>
<td width="50%" valign="top">

**云盘、本地与发现**

- **我的音乐云盘**：直接导入本地音频文件、从本地曲库批量选择上传、云盘歌词匹配
- **本地音乐**：文件夹多核增量扫描、标签封面歌词自动补全、单曲/批量上传至云盘
- **边输入边搜索**：防抖实时联想与结果直出，覆盖歌曲、歌手、专辑、歌单与用户
- 每日推荐、官方排行榜（封面飞入转场）、私人 FM、最近播放与歌单批量编辑下载
- 个人主页、音乐人主页、私信分享、楼层评论、歌曲百科与「一起听」同步房间

</td>
</tr>
<tr>
<td valign="top">

**液态玻璃与桌面细节**

- 真·通透光学液态玻璃折射、三档玻璃浓度与全局封面/自定义模糊背景
- 宽屏比例留白、3D 磁吸歌单封面、歌单逐行展开动效
- Windows 原生窗口缩放动画、置顶独立浮窗、半透明玻璃 MV 界面
- Windows 系统托盘、任务栏缩略图控制与全局媒体键
- 内置字体试用、自定义 TTF / OTF 字体、高刷新率与减少动态效果

</td>
<td valign="top">

**账号与安全**

- 扫码登录、手机号短信验证码登录与多账号切换
- Windows DPAPI / Android Keystore 本地加密保护登录凭证
- 断点续播与队列记忆（最多 1,000 首），非计费网络自动缓存完整听过的授权曲目
- Android 后台播放、系统相册选图、通知栏控制与耳机断开自动暂停
- 应用内检查更新、多线路下载与 SHA-256 完整性校验

</td>
</tr>
</table>

---

## 下载

前往 **[Aonia 官方网站](https://coferkim.github.io/Aonia/#download)** 自动匹配你的设备，或从 **[GitHub Releases](https://github.com/coferkim/Aonia/releases/latest)** 获取最新构建。每个平台任选一种格式即可：

| 平台 | 直接下载（始终指向最新构建） |
|---|---|
| **Windows x64**（常见 Intel / AMD 电脑） | [Setup 安装向导](https://github.com/coferkim/Aonia/releases/latest/download/Aonia-Windows-x64-Setup.exe) · [MSI 安装包](https://github.com/coferkim/Aonia/releases/latest/download/Aonia-Windows-x64.msi) · [ZIP 便携版](https://github.com/coferkim/Aonia/releases/latest/download/Aonia-Windows-x64.zip) |
| **Windows ARM64** | [Setup 安装向导](https://github.com/coferkim/Aonia/releases/latest/download/Aonia-Windows-arm64-Setup.exe) · [MSI 安装包](https://github.com/coferkim/Aonia/releases/latest/download/Aonia-Windows-arm64.msi) · [ZIP 便携版](https://github.com/coferkim/Aonia/releases/latest/download/Aonia-Windows-arm64.zip) |
| **Android** | [通用 APK（推荐）](https://github.com/coferkim/Aonia/releases/latest/download/Aonia-Android.apk) · [arm64-v8a](https://github.com/coferkim/Aonia/releases/latest/download/Aonia-Android-arm64-v8a.apk) · [armeabi-v7a](https://github.com/coferkim/Aonia/releases/latest/download/Aonia-Android-armeabi-v7a.apk) |
| **macOS**（Apple Silicon 与 Intel） | [Universal ZIP](https://github.com/coferkim/Aonia/releases/latest/download/Aonia-macOS-universal.zip) |
| **Linux AMD64** | [DEB 安装包](https://github.com/coferkim/Aonia/releases/latest/download/Aonia-Linux-amd64.deb) · [tar.gz 压缩包](https://github.com/coferkim/Aonia/releases/latest/download/Aonia-Linux-amd64.tar.gz) |
| **Linux ARM64** | [DEB 安装包](https://github.com/coferkim/Aonia/releases/latest/download/Aonia-Linux-arm64.deb) · [tar.gz 压缩包](https://github.com/coferkim/Aonia/releases/latest/download/Aonia-Linux-arm64.tar.gz) |
| **完整性校验清单** | [SHA256SUMS.txt](https://github.com/coferkim/Aonia/releases/latest/download/SHA256SUMS.txt) |

- **Windows**：推荐使用 EXE 安装向导或 MSI 安装包；使用 ZIP 便携版时请完整解压并保留全部 DLL 与 `data/` 目录后运行 `aonia.exe`。
- **Android**：不确定处理器架构时直接下载 `Aonia-Android.apk`；覆盖升级需保持相同签名。
- **macOS**：解压后将 `aonia.app` 拖入「应用程序」（尚未经过 Apple 公证）。
- **Linux**：Debian / Ubuntu 及兼容发行版可使用 `sudo apt install ./Aonia-Linux-amd64.deb` 安装，需 GTK 3 与 GStreamer 音频插件。

<details>
<summary><b>校验下载文件的 SHA-256</b></summary>

下载 [`SHA256SUMS.txt`](https://github.com/coferkim/Aonia/releases/latest/download/SHA256SUMS.txt)，在 Windows PowerShell 中计算本地文件哈希并核对：

```powershell
Get-FileHash .\Aonia-Windows-x64-Setup.exe -Algorithm SHA256
```

</details>

遇到问题或有功能建议，欢迎在 [Issues](https://github.com/coferkim/Aonia/issues) 反馈，或查阅 [使用指南](docs/guide.md)。

---

## 构建

项目基于 Flutter 与 Dart，锁定依赖详见 [`pubspec.lock`](pubspec.lock)。安装依赖并运行静态分析与测试：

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

**Android（通过 `AONIA_ANDROID_SIGNING` 或 `android/key.properties` 提供签名）：**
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
