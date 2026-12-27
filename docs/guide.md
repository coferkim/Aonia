# Aonia 使用与构建指南

Aonia 是一个适用于 Android、Windows、Linux 和 macOS 的第三方网易云音乐客户端。打开即可浏览在线推荐，也可在「本地音乐」中导入歌曲、整理曲库，并批量补全封面与歌词。窄屏用底部液态玻璃导航，宽屏时同一条导航向左上变形成侧栏，主内容随之右移。两种布局都支持拖动、悬浮、键盘和减少动态效果。

## 安装

安装包可以在 [GitHub Releases](https://github.com/coferkim/Aonia/releases/latest) 下载。本地打包的文件位于 `build/releases/`。

| 平台 | 文件 | 使用方式 |
| --- | --- | --- |
| Android | `Aonia-Android.apk`（通用）、`Aonia-Android-arm64-v8a.apk`（ARM64 / 64 位 ARMv8）、`Aonia-Android-armeabi-v7a.apk`（32 位 ARMv7） | 不确定架构时选通用包。若系统询问，只给用于打开这个文件的应用「安装未知应用」权限。 |
| Windows | `Aonia-Windows-x64.zip`（AMD64）、`Aonia-Windows-arm64.zip` | 也可选择相同架构的 Setup.exe 或 MSI 安装包。使用 ZIP 时，解压整个目录后运行 `aonia.exe`，请保留同目录的 DLL 和 `data/`。 |
| Linux | `Aonia-Linux-{amd64,arm64}.deb`、`Aonia-Linux-{amd64,arm64}.tar.gz` | Ubuntu 22.04 及兼容的 Debian 系发行版可用 `sudo apt install ./下载的文件.deb`。其他发行版解压后运行 `aonia/aonia`，需要兼容的 glibc、GTK 3 和 GStreamer 运行时及音频解码插件。 |
| macOS | `Aonia-macOS-universal.zip` | 解压后将 `aonia.app` 移到「应用程序」。同时支持 Intel 和 Apple Silicon；未获 Apple 公证，首次打开可能被 Gatekeeper 拦截。 |

Linux 和 macOS 的内置更新目前仅检查版本，下载安装需手动完成；听歌识曲、Windows 浮窗和系统加密会话等原生功能仍以各自支持的平台为准。下载后可用 Release 中的 `SHA256SUMS.txt` 核对文件。

## 使用

- **推荐与搜索**：首页依次是私人 FM、推荐歌曲和推荐歌单。在同一个搜索框输入歌名、歌手名、昵称或用户 ID，提交后可在结果中切换「歌曲」「歌手」「用户」。清空搜索框可查看设备上最近的搜索，点标签复搜，点 × 单条删除，或用「批量管理」删除选中的记录。
- **主页与外观**：可以关注或取消关注其他用户；已绑定音乐人身份的账号可以在个人页和音乐人页之间切换。设置中可导入 TTF/OTF 字体、调节字号，并用 `#RRGGBB` 或 `R,G,B` 指定主题色，重启后保留。
- **主页背景**：优先显示自选原图，其次是账号的网易云资料封面；接口只给默认山景、没有封面或加载失败时，用模糊头像作背景。点本人卡片左上角可选图或恢复默认。自选图按账号保存在本机，不会上传。
- **听歌时长**：本人主页请求上游的 [`/listen/data/total`](https://github.com/NeteaseCloudMusicApiEnhanced/api-enhanced/blob/main/module/listen_data_total.js)，将 `data.totalDuration` 的秒数换算为小时，例如 5,400 秒显示为 1.5 小时。接口可能要求会员或额外权限；没有统计或请求被拒时不会把它算成零，也不使用歌曲数估算。
- **私信**：聊天框的音符按钮可附上歌曲；右键歌曲或打开播放器的「更多」，也可以分享给最近的私信联系人或关注的人。聊天里的歌曲点一下即可播放。
- **一起听（实验）**：默认关闭。点私信旁的耳机按钮或在设置中开启后，可创建房间或用邀请链接加入。房间同步曲目、播放／暂停和进度，并固定为 1 倍速；效果仍受网络和双方曲目权限影响。房间不收发消息。
- **听歌识曲**：可选择「设备播放」或「麦克风·哼唱」。设备播放模式采集系统音频，麦克风模式需授权使用麦克风。Windows 使用默认播放设备，需要 Edge WebView2。Android 10 及以上使用设备播放模式需要系统播放捕获授权；不会录屏，禁止捕获的应用不能识别。
- **歌词**：滑动时歌词逐渐变清晰，播放换句不会打断浏览。松手且滚动停下两秒后，自动回到当下唱的那一句；也可以点定位按钮立即返回。
- **桌面侧栏**：点头像进入主页。侧栏依次是推荐、个人心动、排行榜、最近播放、我的音乐云盘。搜索、私信与朋友圈在顶部工具区。
- **歌单**：在侧栏或个人主页搜索、排序歌单。打开歌单可按歌名、歌手或专辑筛选曲目。点封面旁的播放键播放整张歌单，点「更多 → 批量编辑」下载所选曲目；自己的歌单还可批量移除曲目。删除整张歌单需要确认，收藏和系统歌单不可删除。
- **播放器**：迷你播放条右侧是队列、音量和「更多」。「更多」中有 0.75 至 2 倍速以及标有免费、VIP 或 SVIP 的音质选项；实际可用音质以曲目与账号授权为准。歌单、个人页和音乐人页也可以直接控制播放。
- **快捷控制**：在正在播放的封面上左滑切到下一首、右滑切到上一首，轻点封面仍保留原功能。窗口有焦点时可用空格暂停或继续；输入框和已有键盘控件不受影响。开始播放后，Windows 和 Android 支持系统媒体键和耳机发出的播放／暂停、上一首与下一首指令；按法取决于耳机型号和系统设置。
- **自动缓存**：在未按流量计费的网络上，Aonia 根据实际收听时长自动缓存有完整授权的歌曲，收藏曲目更早符合条件，不会预载播放队列。再次用同一账号和音质播放时优先读取本地缓存。「设置 → 自动缓存」可查看占用、调整上限或清理；清理不会影响手动下载或播放记录。
- **系统播放**：Android 可从通知暂停或继续播放；正在使用的耳机断开、系统即将切到扬声器时自动暂停，重新连接不会自动播放。Windows 关闭主窗口会收进托盘；点托盘图标或再次运行 Aonia 都会唤回同一个主窗口。右键选「退出 Aonia」才会停止播放并退出。
- **最近播放**：优先显示网易云的播放次数。网易云没有返回次数时，显示在 Aonia 实际播放过的「本机 N 次」；没有记录时不计为零。「批量选择」只移除本设备当前账号的记录，不会改写网易云历史。
- **手机小卡片**：轻点封面打开歌词，轻点有时间轴的歌词即可跳到那一句；点歌词以外的空白处才会返回封面。音符列表图标打开队列。点扬声器后，向上拖增大音量，向下拖减小。
- **桌面小卡片**：点迷你唱片，卡片在窗口中央打开；拖顶部短横线移动，拖左下弧线缩放。点右上双窗口图标可分离为 Windows 置顶窗。独立浮窗采用随显示器缩放的圆角，关闭不会停歌。Android 保留触屏播放器，不启动桌面浮窗。
- **桌面阅读与浮窗**：鼠标移开卡片两秒后，工具栏收起，封面、署名与歌词平滑移到阅读位置。鼠标离开独立浮窗 0.3 秒后，播放键收起。浮窗默认横排，封面在左，右侧是歌曲信息和当前歌词。拉高可滚动浏览歌词，缩窄则上下排列。长短句切换不会挪动封面，系统「减少动态效果」可停用位移动画。
- 左右拖动播放器中的大封面可以切歌。唱片套、黑胶和阴影会一起滑动，向左切到下一首，向右返回上一首。拖动距离较短且缓慢松手时，唱片会滑回原位。
- 在「歌词主题」里选择「星轨」，可在「星轨背景」下方调节模糊度，范围为 0–36，默认值为 12。拖动时实时预览，松手自动保存。「景深」单独控制歌词效果。开启「同步软件背景」后，星轨跟随软件背景设置。
- **队列与私人 FM**：在队列中点播放方式图标，选择顺序、单曲循环、歌单循环或随机。私人 FM 会在歌曲自然结束后为当前队列补一首不同的推荐；切到普通歌单就停止补歌。推荐暂不可用时可以手动重试。
- **音乐人、全屏与歌词**：点作者可查看音乐人的公开粉丝量、热门作品和专辑，合作曲可按头像和姓名选择成员。音乐人绑定了个人账号时，人像图标通往个人页。全屏时点右上角的调节按钮或按 T，可在逐行、双句、星轨、对话、纸面歌词和雪幕之间切换。「逐行」可以开启「3D倾斜」。「雪幕」将歌名、歌手和歌词居中显示，可单独开关「旋转模糊」和「飘雪」。在「逐行」或「雪幕」下，点击带时间戳的歌词可跳到对应位置。点「校准」可为当前歌曲单独调整歌词时间。播放器的「更多 → 歌曲百科」展示网易云收录的曲风、语种、BPM 等资料，具体条目因曲而异。
- **朋友圈与评论**：点动态下方的爱心点赞或取消。动态详情和歌曲评论共用底部回复栏，发送失败会保留草稿。歌曲评论下方可展开楼层、加载更多回复，也可直接回复某一层。

## 数据与隐私

右上角工具栏的三道滑杆打开「设置」。主程序每次启动向 GitHub 检查一次最新稳定 Release，浮窗不单独发请求。点「30 天不再提示」只隐藏自动提醒，手动点「软件更新」右侧的刷新键仍可检查。恢复启动提醒后下次启动生效。

发现新版后，在更新提醒或设置里选择「GitHub 直连」或「加速镜像」，点「下载更新」。可查看进度、取消或换线路重试。两条线路都以 GitHub 官方发布记录中的 SHA-256 核验文件，不向镜像提供账号或令牌。官方记录不可用时不会安装未经验证的文件。

Android 点「安装更新」，按系统提示允许 Aonia 安装此来源的应用并确认。取消后可从应用里重试，不必重新下载。包名、开发者签名必须与设备中已安装的 Aonia 相同。Windows 点「安装并重启」更新当前便携目录，请确保该目录可写。账号和播放记录不在程序目录内，不需卸载。`1.4.0` 及更早版本没有内置下载器，首次升级需要手动安装一次。

客户端直接请求网易云服务，封面来自官方 CDN。Windows 使用当前用户的 DPAPI，Android 使用 Keystore 的 AES-GCM 密钥保存登录状态。凭据过期或在网易云撤销后仍需扫码；主动退出请到「我的主页 → 账号管理」。退出会清除保存的会话和播放队列，不影响云端歌单。

重启时恢复上次的歌、队列（最多 1,000 首）、进度和播放方式，默认暂停。点播放时重新获取授权地址，不保存有时效的音频链接。播放时每约五秒保存一次，暂停、跳播及应用进入后台也会保存。主题偏好和专辑图缓存位于系统应用数据目录，不扫描本机曲库。

## 构建与验证

本版使用 Flutter 3.50.1、Dart 3.14。Windows 需要带 C++ 桌面工作负载的 Visual Studio 和插件链接支持；Android 使用 JDK 21、Android SDK 36、Build Tools 36.0.0、NDK 28.2.13676358。

```powershell
flutter pub get
flutter analyze
flutter test
dart run tool/verify_public_music.dart
flutter build windows --release
./tool/package_windows.ps1
dart run tool/verify_floating_window.dart build/windows/x64/runner/Release/aonia.exe
flutter build apk --release --target-platform=android-arm,android-arm64
./tool/verify_android_release.ps1 build/app/outputs/flutter-apk/app-release.apk
flutter build apk --release --split-per-abi --target-platform=android-arm,android-arm64
```

发布 APK 前设置 `AONIA_ANDROID_SIGNING`，指向仓库外的 Java properties 文件（也可用已忽略的 `android/key.properties`）。必需字段为 `storeFile`、`storePassword`、`keyAlias`、`keyPassword`；相对密钥库路径以 properties 所在目录为准。**请私下备份整个目录，后续覆盖升级须使用相同证书，不要上传密钥或密码。** 未提供密钥时不会回退到调试签名。

桌面包可由 GitHub Actions 的 **Desktop release builds** 构建。它在 `codex/aonia-*` 发布准备分支推送时运行，也可手动触发；只产出构建附件，不发布 Release，也不使用 Android 签名密钥。在 Windows ARM64 上使用原生 ARM64 Flutter 工具链构建后，运行 `./tool/package_windows.ps1 -Architecture arm64`。Linux 用 `flutter build linux --release` 和 `bash tool/package_linux.sh`，macOS 用 `flutter build macos --release` 构建通用 `.app`。

真实账号的只读验收可运行 `dart run tool/verify_live_login.dart <新的临时目录> --inspect-ui`。用网易云音乐扫描临时目录中的 `login.png` 并确认，进程会读取私人 FM、最近播放、云盘、账号歌单、歌词和授权播放地址，并检查侧栏头像、歌单封面和主页背景是否实际画出。官方图片节点不可用时会重试同一图片的官方备用节点。测试报告不包含账号名、歌单名、Cookie 或截图；请勿把二维码提交到仓库。创建、删除和添加等写操作只在受控测试中回归。

## 预览与许可

**桌面浮窗**：[小窗](previews/floating-caption.png) · [唱片封套](previews/floating-sleeve.png) · [宽窗滚动歌词](previews/floating-spread.png) · [深色与播放控制](previews/floating-spread-dark.png)。下图为正式组件的悬停动效，使用公开曲目《晴天》，不含账号资料。

![悬停时播放键从中央展开，移开后收回](previews/floating-hover.gif)

播放器预览：[桌面侧栏与迷你播放条](previews/sidebar-player.png) · [深色歌词卡片](previews/lyrics-glass.png)。专辑封面和歌词归相应权利人所有。

要在本机重现预览，将 `AONIA_PUBLIC_PREVIEWS` 指向一个输出目录，运行 `flutter test tool/render_floating_player.dart` 可生成三档浮窗与悬停动图；`flutter test tool/render_public_player.dart` 可渲染主播放器。两者都不读取私人账号，也不出声。

新版界面预览：[深色全屏播放器](previews/readme-hero.webp) · [液态玻璃导航](previews/readme-navigation.gif)。截图使用示例数据；动图录自应用的玻璃导航组件，背景为 NASA 拍摄的巴哈马浅滩。运行 `flutter test --dart-define=AONIA_PREVIEW_DIR=build/previews tool/capture_previews.dart` 可生成原始素材。

早期界面预览：[推荐](previews/desktop.png) · [个人主页](previews/profile.png) · [朋友圈](previews/friends.png) · [播放器](previews/player.png)。这些样例不含真实账号的私有数据。

应用图标的矢量原稿为 [`assets/brand/aonia.svg`](../assets/brand/aonia.svg)。设计用的 Node 环境安装 `sharp` 后，在项目根目录运行 `node tool/render_brand.cjs` 可重新导出各平台的图标；构建应用不需要 Node。

网易云接口适配基于 [api-enhanced 4.41.1](https://github.com/NeteaseCloudMusicApiEnhanced/api-enhanced/tree/23d9e9d7ee5dfeccfc3b15916ccd9da1f76d3ea4)。项目采用 [GPL-3.0](../LICENSE)，第三方许可与预览素材来源见 [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md)。
