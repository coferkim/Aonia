# 🎧 Aonia

Aonia 是一款用 **Flutter** 开发的开源第三方网易云音乐客户端，支持 **Android、Windows、Linux 和 macOS**。你可以从每日推荐和私人 FM 找歌，边听边看同步歌词，也能在手机和桌面上管理自己的歌单。

## 📸 截图预览

| 🖥️ 桌面推荐页 | 📱 手机推荐页 | 🎙️ 播放器与歌词 |
| :---: | :---: | :---: |
| [占位符] | [占位符] | [占位符] |

**🎞️ 液态玻璃导航动效：** [占位符]

## ✨ 功能特性

- 🫧 **液态玻璃导航**：窄屏用底部导航，宽屏切换为侧栏；拖动选中项时可见跟随、形变和回弹。
- 🎶 **发现音乐**：搜索歌曲和歌手，浏览榜单和每日推荐；私人 FM 会在一首歌播完后补入新歌。
- 🎙️ **同步歌词**：支持定位到某句歌词跳播，Windows 还提供独立歌词浮窗。
- 📚 **歌单与云盘**：搜索、排序和批量编辑歌单，也可以浏览网易云音乐云盘。
- 💬 **私信与朋友圈**：分享歌曲、回复动态，也能直接播放好友分享的歌。
- 🔁 **接着听**：保存登录状态、当前歌曲、队列和进度，重启后可以从上次的位置继续播放。

## 📦 Releases 下载

打开仓库的 **Releases** [占位符]，进入最新稳定版，在 **Assets** 里选择对应的安装包。

| 平台 | 下载与安装 |
| --- | --- |
| 🤖 **Android** | 不确定架构就选通用包 `Aonia-Android.apk`。64 位 ARM（ARM64 / ARMv8）选 `Aonia-Android-arm64-v8a.apk`，32 位 ARMv7 选 `Aonia-Android-armeabi-v7a.apk`。 |
| 🪟 **Windows** | AMD64（x64）选 `Aonia-Windows-x64.zip`，ARM64 选 `Aonia-Windows-arm64.zip`。解压整个目录后运行 `aonia.exe`。 |
| 🐧 **Linux** | `amd64`、`arm64` 均提供 `.deb` 和 `.tar.gz`。Ubuntu 22.04 及兼容的 Debian 系发行版可用 `.deb`；其他发行版可尝试 `.tar.gz`，需兼容的 GTK 3、GStreamer 等运行库。 |
| 🍎 **macOS** | `Aonia-macOS-universal.zip` 同时支持 Intel 和 Apple Silicon。解压后将 `aonia.app` 移到「应用程序」。 |

> 🔐 可用 `SHA256SUMS.txt` 校验下载文件。macOS 发行包未经 Apple 公证，首次打开可能被 Gatekeeper 拦截。

## 🛠️ 本地构建

本版使用 **Flutter 3.50.1**（Dart 3.14）。在项目根目录安装依赖，再按目标平台选择构建命令；桌面版需在对应的操作系统上构建。

```bash
flutter doctor
flutter pub get

flutter build apk --release
flutter build apk --release --split-per-abi --target-platform=android-arm,android-arm64
flutter build windows --release
flutter build linux --release
flutter build macos --release
```

Android Release 构建需要签名配置：将 `AONIA_ANDROID_SIGNING` 指向本地配置文件，或使用 `android/key.properties`。不要提交密钥或密码。完整工具链要求见「使用与构建指南」[占位符]。

## 🙏 致谢

感谢 `NeteaseCloudMusicApiEnhanced/api-enhanced` [占位符]。

**📄 开源许可：** GPL-3.0 [占位符] · **第三方声明：** [占位符]

> ⚠️ **免责声明：** Aonia 与网易云音乐无官方关联，歌曲、歌词和封面的权利归各自权利人所有。

如果 Aonia 对你有帮助，欢迎给项目点个 **⭐ Star**！
