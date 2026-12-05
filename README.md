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

<img src="docs/media/hero-nowplaying.png" width="860" alt="正在播放《蝶恋》（梶）：液态玻璃悬浮卡片、黑胶封套、同步歌词与柔和浪纹">

</div>

Aonia 使用 Flutter 与 Dart 编写，界面采用自研液态玻璃边缘折射着色器与原生动效绘制，无需浏览器套壳；Windows 端内置基于 MediaFoundation / WASAPI 的实时音效引擎与离线空间补算。客户端直接与网易云音乐服务通信，无需额外部署中转后端。

本项目与网易云音乐官方无关，歌曲、歌词和封面的版权归各自权利人所有。

## 界面一览

### 全屏黑胶与沉浸歌词

全屏播放页会根据专辑封面自动提取柔和氛围色，搭配上下动态浪纹、旋转黑胶唱片与逐行聚焦的同步歌词；点击任意歌词即可精准跳播，支持在设置中切换三种全屏黑胶样式。

<img src="docs/media/vinyl-fullscreen.png" alt="深色全屏黑胶播放页：右侧旋转黑胶与《蝶恋》（梶）同步歌词">

全屏视图提供「默认」「唱片居右」「唱片右上」三种构图样式，浅色与深色模式均保持清晰留白与歌词阅读体验。

<img src="docs/media/vinyl-styles.png" alt="三种全屏黑胶样式：默认、唱片居右、唱片右上">

### 推荐首页与 3D 磁吸歌单

左侧为半透明液态玻璃导航栏，点击头像直达个人主页，个人歌单可随时搜索、排序与新建；右侧依次排布扇形展开的私人 FM、支持一键刷新的每日推荐歌曲以及推荐歌单。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/discover-dark.png">
  <img src="docs/media/discover-light.png" alt="FerKim 的推荐首页：液态玻璃侧栏、私人 FM、每日推荐与《蝶恋》（梶）迷你播放栏">
</picture>

推荐页与排行榜的方块歌单支持持续鼠标追踪的 3D 磁吸倾斜与扫光效果：鼠标悬停卡片浮起并亮起描边，周围卡片随指针自然向内倾斜。

<img src="docs/media/discover-tilt.png" alt="推荐歌单封面墙：悬停卡片浮起微光扫过，周围卡片向内 3D 倾斜">

### 液态玻璃播放栏、队列与独立浮窗

底部的半圆胶囊播放栏与顶部菜单、弹窗共用同一套液态玻璃折射材质；打开播放队列即可看到每首歌曲的专辑封面与行内歌手名，随时切歌或切换循环模式。

<img src="docs/media/glass-queue.png" alt="液态玻璃播放栏与队列弹窗：显示专辑封面、当前播放《蝶恋 · 梶》与歌手名">

Windows 端支持将桌面播放卡片分离为置顶独立浮窗，自带抗锯齿圆角与三档自适应排版，鼠标移开后自动隐藏控件，专注歌词阅读，关闭浮窗也不会打断播放。

<img src="docs/media/floating-player.png" alt="Windows 独立悬浮播放窗：浅色与深色模式播放《蝶恋》（梶）">

### 个人主页与多账号管理

个人主页展示自定义或头像氛围背景、会员与等级徽章、关注/粉丝、听歌档案以及本人歌单与动态笔记，普通用户还可直接进入「看广告领免费听歌时长」。

<img src="docs/media/profile-ferkim.png" alt="FerKim 个人主页：资料卡、听歌档案、账号管理入口与个人歌单">

登录页支持扁平化直出二维码扫码与手机号短信验证码登录；全新「账号管理」页面通过系统安全加密通道（Windows DPAPI / Android Keystore）保存多账号凭据，支持一键无缝切换、无损添加新账号与过期自动回滚。

<img src="docs/media/account-manager.png" alt="多账号管理页：FerKim 当前使用与已保存账号一键切换">

### 外观、高刷新率与移动适配

设置页提供深浅色与系统跟随、10 种预设主题色（含纯黑与纯白）、自定义 RGB 配色、导入本地 TTF/OTF 字体、三档玻璃浓度以及**高刷新率设置**（默认 60Hz，最高支持当前屏幕最高刷新率如 120Hz / 144Hz / 165Hz / 240Hz）。

<img src="docs/media/settings.png" alt="设置页：显示模式、主题色、玻璃浓度、高刷新率（165Hz）、全屏样式与空间补算">

窄屏与 Android 端自动切换为底部液态玻璃导航与触控小卡片，点封面翻看歌词、左右滑封面切歌，深浅色视觉体验保持一致。

<img src="docs/media/mobile-preview.png" alt="移动端浅色推荐页与深色歌词卡片播放《蝶恋》（梶）">

## 功能

<table>
<tr>
<td width="50%" valign="top">

**听歌与音效**

- 三种全屏黑胶样式、逐行同步歌词与云盘自定义歌词
- 桌面悬浮播放卡片与 Windows 独立置顶圆角浮窗
- Windows 原生实时音效引擎：8 种音效预设与可调强度
- 离线「空间补算」：支持针对当前队列或指定歌单进行空间音频渲染
- 听歌识曲（Windows / Android）：采集系统正在播放的声音识别曲目
- 支持标准至无损、Hi-Res 与超清母带音质，0.75×–2.0× 倍速调节
- 未计费网络下自动缓存已完整收听的授权曲目，再次播放秒开
- Android 后台播放不抢占游戏音频焦点，耳机断开自动暂停

</td>
<td width="50%" valign="top">

**发现与社交**

- 每日推荐歌曲支持一键刷新（首页与完整列表双向同步）
- 推荐歌单、官方排行榜、私人 FM 连续推荐、最近播放记录
- 综合搜索单曲、歌手、专辑、歌单与用户，本地搜索历史支持批量管理
- 音乐云盘列表、曲目上传与云盘歌词读取
- 歌单内筛选、排序与批量编辑 / 下载
- 个人主页、音乐人主页、听歌档案与自选本地主页背景
- 朋友圈动态、私信聊天与歌曲分享、歌曲楼层评论与歌曲百科
- 普通用户专属「看广告领取免费听歌时长」（仅普通用户展示，严格校验真实广告回调凭据）

</td>
</tr>
<tr>
<td valign="top">

**界面与动效**

- 自研液态玻璃边缘折射着色器，支持通透 / 均衡 / 浓郁三档浓度
- 窄屏底部导航与宽屏侧边栏同一组件平滑变形
- 推荐页与排行榜方块歌单持续鼠标追踪 3D 倾斜与微光扫光
- 全应用骨架屏加载过渡与柔和淡入切换
- 浅色 / 深色 / 跟随系统，10 种预设色（含纯黑纯白）+ 自定义 RGB + 本地 TTF/OTF 字体
- 高刷新率设置：默认 60Hz，最高解锁至屏幕最高刷新率（165Hz/240Hz 等）

</td>
<td valign="top">

**账号与体验**

- 扁平化扫码登录（打开即显示高对比二维码）+ 手机号短信验证码登录
- 多账号管理系统：系统加密存储（DPAPI / Keystore）、一键切换、无损添加与过期回滚
- 自动保存播放队列（最多 1,000 首）、播放进度与循环模式，重启断点续播
- Windows 任务栏缩略图与媒体控制、系统托盘常驻、单实例唤起、空格与系统媒体键控制
- 应用内版本检查与自动更新（支持 GitHub 直连与加速镜像，SHA-256 核验）
- 实验功能「一起听」房间同步播放

</td>
</tr>
</table>

<details>
<summary><b>更多使用细节</b></summary>

- 详细操作说明、隐私与缓存策略、Android 签名与发版说明请见 [docs/guide.md](docs/guide.md)。
- 桌面端在封面左滑/右滑可切歌，窗口有焦点时按空格暂停或继续。
- 退出主窗口默认最小化到 Windows 系统托盘，右键托盘选择「退出 Aonia」可彻底结束进程。

</details>

## 下载

前往 [GitHub Releases](https://github.com/coferkim/Aonia/releases/latest) 下载对应平台包，所有发行文件均附带 `SHA256SUMS.txt` 校验。

| 平台 | 文件 | 说明 |
|---|---|---|
| Windows x64 | `Aonia-Windows-x64.zip` | 解压后运行 `aonia.exe`，保留同目录 DLL 与 `data/` |
| Windows ARM64 | `Aonia-Windows-arm64.zip` | 适用于 ARM64 Windows 设备 |
| Android 7.0+ | `Aonia-Android-arm64-v8a.apk` / `Aonia-Android.apk` | 现代设备优先选 `arm64-v8a`，通用包可选 `Aonia-Android.apk` |
| macOS | `Aonia-macOS-universal.zip` | 实验性 |
| Linux | `Aonia-Linux-amd64.deb` / `.tar.gz` | 实验性（另提供 `arm64` 包） |

<details>
<summary><b>Windows</b>：运行提示「Windows 已保护你的电脑」怎么办</summary>

便携包未做商业代码签名，SmartScreen 可能拦截。点击「更多信息」，再选择「仍要运行」。后续可在应用内「设置 → 软件更新」一键更新。

</details>

<details>
<summary><b>Android</b>：安装 APK 提示需要未知来源权限</summary>

首次安装时仅需向用于打开 APK 的文件管理器或浏览器授予「安装未知应用」权限即可。覆盖升级请使用同一发布渠道的包以保持签名一致。

</details>

遇到问题或有建议欢迎提交 [Issues](https://github.com/coferkim/Aonia/issues)。

## 构建

需要 Flutter 3.50+ / Dart 3.14+（Windows 需要 Visual Studio C++ 桌面开发工作负载；Android 需要 JDK 21 与 Android SDK 36）。

```powershell
flutter pub get
flutter analyze
flutter test

# Windows Release 构建与打包
flutter build windows --release
./tool/package_windows.ps1

# Android Release APK 构建
flutter build apk --release

# 重拍本 README 使用的全部界面截图（输出至 docs/media/）
flutter test tool/render_readme_media.dart
```

## 贡献者

<a href="https://github.com/coferkim/Aonia/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=coferkim/Aonia" alt="贡献者">
</a>

感谢每一位参与开发、提交 PR 与反馈 Issue 的朋友。

## 致谢

- [NeteaseCloudMusicApiEnhanced/api-enhanced](https://github.com/NeteaseCloudMusicApiEnhanced/api-enhanced)：网易云音乐协议与接口适配参考
- [Flutter](https://flutter.dev) 与 [cupertino_ui](https://pub.dev/packages/cupertino_ui)：跨平台渲染与界面基础
- [audioplayers](https://pub.dev/packages/audioplayers) 与 [audio_service](https://pub.dev/packages/audio_service)：音频播放与系统媒体会话支持
- [nya-owo/cloudy](https://github.com/nya-owo/cloudy)：README 排版结构灵感参考

## 许可证

[GPL-3.0](LICENSE) · [第三方许可声明](THIRD_PARTY_NOTICES.md)
