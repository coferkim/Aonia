import 'package:cupertino_ui/cupertino_ui.dart';

import '../updates/releases.dart';
import 'design.dart';
import 'design_mode.dart';
import 'liquid_surface.dart';

class ReleaseScope extends InheritedWidget {
  const ReleaseScope({super.key, required this.model, required super.child});
  final ReleaseUpdates model;
  static ReleaseUpdates? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ReleaseScope>()?.model;
  @override
  bool updateShouldNotify(ReleaseScope oldWidget) => oldWidget.model != model;
}

Future<void> showReleaseNotice(BuildContext context, ReleaseUpdates model) =>
    _showReleaseDialog(context, _ReleaseNotice(model));

Future<void> showReleaseNotes(BuildContext context, ReleaseUpdates model) =>
    _showReleaseDialog(
      context,
      _ReleaseNotes('${model.installed}'),
      barrierLabel: '关闭更新内容',
      width: 456,
    );

Future<void> _showReleaseDialog(
  BuildContext context,
  Widget content, {
  String barrierLabel = '关闭更新提醒',
  double width = 390,
}) => Navigator.of(context).push<void>(
  RawDialogRoute<void>(
    barrierLabel: barrierLabel,
    barrierColor: const Color(0x520c121b),
    transitionDuration: motionTime(context, 220),
    transitionBuilder: (_, animation, _, child) => FadeTransition(
      opacity: animation,
      child: ScaleTransition(
        scale: Tween(
          begin: .96,
          end: 1.0,
        ).animate(animation.drive(CurveTween(curve: cleanEase))),
        child: child,
      ),
    ),
    pageBuilder: (dialog, _, _) => SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width),
            child: LiquidSurface(
              radius: 30,
              density: .96,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(23),
                child: content,
              ),
            ),
          ),
        ),
      ),
    ),
  ),
);

// Bundle the installed version's changes so opening this dialog needs no network.
const releaseNotes = <String, List<(IconData, String, String)>>{
  '1.7.9': [
    (
      CupertinoIcons.slider_horizontal_3,
      '星轨背景模糊度可调',
      '恢复星轨浅色模式的柔和遮罩。在「歌词主题」中选择「星轨」，拖动背景下方的滑杆即可预览，松手后自动保存。默认值为 12，设为 0 可关闭模糊。',
    ),
    (
      CupertinoIcons.music_note_list,
      '整张唱片随手势切换',
      '左右拖动唱片时，封面、黑胶和阴影一起滑动。可以提前看到相邻歌曲的封面，切换失败时会滑回当前歌曲。',
    ),
    (
      CupertinoIcons.rectangle_on_rectangle,
      '封面过渡与横屏布局',
      '切歌时保留当前背景，等新封面加载好再淡入。手机横屏全屏播放时，控制栏收起后唱片会移到垂直居中的位置。',
    ),
  ],
  '1.7.8': [
    (
      CupertinoIcons.rectangle_on_rectangle,
      '悬浮窗播放键更快收起',
      '鼠标移出独立悬浮窗 0.3 秒后收起播放键。横条、小窗和宽窗会为按钮留出空间，减少歌词和歌名被遮挡的情况。',
    ),
    (
      CupertinoIcons.music_note_list,
      '歌词跟随播放进度',
      '修正英文歌词换行后逐字高亮偏拍的问题，跳过片头快速闪过的密集制作署名，改善跳转和缓冲时的歌词同步。',
    ),
    (
      CupertinoIcons.waveform,
      '桌面播放与显示',
      '优化 Windows 音频缓冲和切歌响应，改进灵动岛的展开收起效果，让歌词动画跟随屏幕刷新率。',
    ),
  ],
  '1.7.7': [
    (
      CupertinoIcons.arrowtriangle_down_fill,
      '桌面灵动岛轮廓与展开动画修正',
      '重新对齐屏幕边缘的收起轮廓和展开卡片的裁剪边角，修复折返尖角与底部被削掉的问题；悬停展开、离开收起和按钮控制保持连贯。',
    ),
    (
      CupertinoIcons.music_note_list,
      '悬浮歌词与播放控件布局优化',
      '调整悬浮歌词与播放控件的位置和窄窗口排版，保留原有液态玻璃背景与过渡效果。',
    ),
  ],
  '1.7.6': [
    (
      CupertinoIcons.snow,
      '新增全屏「雪幕」歌词主题',
      '歌名、歌手和歌词居中显示，随音乐轻轻摇晃；当前句带柔和流动光晕。旋转模糊和飘雪可以分别开关，暂停时效果同步停下。',
    ),
    (
      CupertinoIcons.textformat,
      '默认字体更换为荆南麦圆体',
      '内置荆南麦圆体并作为默认字体，可在显示与主题中切换系统字体、雅致宋体或导入自己的字体。',
    ),
    (
      CupertinoIcons.waveform,
      '歌词同步与全屏播放体验优化',
      '修复云盘歌曲跳转后歌词进度错位，优化星轨与歌词光效的绘制和资源管理，并修正推荐歌单展示、悬浮反馈和全屏布局细节。',
    ),
  ],
  '1.7.5': [
    (
      CupertinoIcons.textformat,
      '全新「纸面歌词」主题与「逐行」3D 倾斜开关',
      '在歌词主题面板或「显示与主题」中新增「纸面歌词」；原右倾 3D 效果已整合进「逐行」主题，点击「3D倾斜」即可自由开关（默认关闭），完整保留逐行歌词的排版、扫光与唱片布局。',
    ),
    (
      CupertinoIcons.pencil,
      '修复逐字歌词长行溢出重影',
      '逐字时间戳歌词恰好铺满一整行时，末尾一字会被折到下一行形成重影；现已为逐字扫光预留排版余量，长歌词与逐字歌词均保持单行完整显示，倾斜主题下超长歌词也会自动收缩在屏幕内。',
    ),
    (
      CupertinoIcons.sparkles,
      '星轨性能大幅优化与前奏间奏呼吸运镜',
      '保持原有画面效果不变的前提下重构星轨与逐行歌词渲染管线，消除切换卡顿并减轻非高亮歌词景深模糊；歌曲前奏与间奏支持柔和晃动，手机端译文字幕随界面隐藏平滑下移。',
    ),
    (
      CupertinoIcons.folder,
      '本地音乐文件夹与整夹上传云盘',
      '本地音乐新增「文件夹」分栏，支持新建管理自建文件夹与按目录自动分组，一键将整个文件夹内的歌曲批量上传到网易云音乐云盘。',
    ),
    (
      CupertinoIcons.eye,
      '安卓老屏防拖影优化与界面细节打磨',
      '安卓端采用原生 sRGB/VSync 对齐与防拖影滚动策略，并在设置中新增「屏幕防拖影优化」开关；重新排布音乐人主页入口避免挤压，修正圆形播放键光学居中对齐。',
    ),
  ],
  '1.7.4': [
    (
      CupertinoIcons.slider_horizontal_3,
      '更轻巧的移动端全屏悬浮条',
      '移动端全屏底部进度与控制条收窄为更克制的半透明毛玻璃胶囊，减少遮挡，把更多空间留给歌词与背景画面。',
    ),
    (
      CupertinoIcons.photo_on_rectangle,
      '星轨与对话同步软件背景',
      '当软件背景不是「歌曲封面」时，星轨和对话主题现在可以直接开启「同步软件背景」，并继承自定义背景与模糊设置。',
    ),
    (
      CupertinoIcons.cloud,
      '个人主页直达云盘与界面修复',
      '在个人主页快捷栏加入「云盘歌曲」入口；修复「个人心动」卡片透底串字问题，并将玻璃浓度默认调回「均衡」。',
    ),
  ],
  '1.7.3': [
    (
      CupertinoIcons.music_note_2,
      '双句歌词',
      '原来的「单句」升级为「双句」。唱到哪一句，下一句就在下方等你。四种全屏主题的切换、队列和播放控件也放在了相同的位置。',
    ),
    (
      CupertinoIcons.photo,
      '让封面成为背景',
      '在「显示与主题」里选择「软件背景」，让背景随歌曲封面切换，或选一张自己的图片。拖动滑块即可调整模糊程度。',
    ),
    (
      CupertinoIcons.cloud_upload,
      '上传到音乐云盘',
      '登录后，在音乐云盘中选择音频文件或从本地曲库导入。也可以在本地音乐中多选歌曲，批量上传到云盘。',
    ),
  ],
  '1.7.2': [
    (
      CupertinoIcons.sparkles,
      '星轨与歌词体验',
      '星轨采用临界阻尼平滑运镜，镜头随 3D 倾斜歌词柔和转向并保留立体纵深，长歌词自动轮换宽幅横排、错落双行、大小反差、三段阶梯与竖排从上到下阅读；逐字高亮过渡更柔和，并修复特殊符号曲目的歌词异常。',
    ),
    (
      CupertinoIcons.rectangle_on_rectangle,
      '桌面交互与视觉',
      '恢复 Windows 原生窗口缩放动画，MV 控制层升级为超通透轻玻璃，桌面滚动条常驻且更易抓握，宽屏两侧按比例留白，导航按钮跟随主题色。',
    ),
    (CupertinoIcons.textformat, '内置字体', '在设置中可以直接试用和切换内置字体，也可以继续使用自己导入的字体。'),
    (CupertinoIcons.photo, '安卓相册', '在安卓上选择图片时，优先打开系统相册。'),
  ],
};

class _ReleaseNotes extends StatelessWidget {
  const _ReleaseNotes(this.version);
  final String version;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final changes = releaseNotes[version];
    return Column(
      key: const ValueKey('release-notes'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Aonia $version',
                    style: type(14, color: colors.lyricInk),
                  ),
                  const SizedBox(height: 3),
                  Text('本次更新', style: type(25, weight: FontWeight.w700)),
                ],
              ),
            ),
            RoundTool(
              label: '关闭',
              icon: CupertinoIcons.xmark,
              size: 36,
              onTap: () => Navigator.pop(context),
            ),
          ],
        ),
        if (changes == null)
          Text('当前版本暂无更新说明', style: type(15, color: colors.muted))
        else
          for (final (icon, title, description) in changes)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 21, color: colors.lyricInk),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: type(16, weight: FontWeight.w600)),
                        const SizedBox(height: 3),
                        Text(
                          description,
                          style: type(14, height: 1.45, color: colors.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        const SizedBox(height: 20),
        ActionPill(
          '知道了',
          key: const ValueKey('release-notes-dismiss'),
          primary: true,
          onTap: () => Navigator.pop(context),
        ),
        const SizedBox(height: 10),
        Text(
          '更新后首次打开时显示，可在「软件更新」中回看。',
          textAlign: TextAlign.center,
          style: type(12, color: colors.muted),
        ),
      ],
    );
  }
}

class _ReleaseNotice extends StatefulWidget {
  const _ReleaseNotice(this.model);
  final ReleaseUpdates model;
  @override
  State<_ReleaseNotice> createState() => _ReleaseNoticeState();
}

class _ReleaseNoticeState extends State<_ReleaseNotice> {
  String? error;
  bool busy = false;
  Future<void> act(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = '操作未完成，请稍后在设置中重试';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              'Aonia ${widget.model.latest}',
              style: type(25, weight: FontWeight.w700),
            ),
          ),
          RoundTool(
            label: '关闭',
            icon: CupertinoIcons.xmark,
            size: 36,
            onTap: () => Navigator.pop(context),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        '新版本已发布，当前版本 ${widget.model.installed}。',
        style: type(16, color: palette(context).muted),
      ),
      const SizedBox(height: 18),
      _UpdateControls(model: widget.model),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ActionPill(
            '30 天不再提示',
            key: const ValueKey('release-snooze'),
            onTap: busy ? null : () => act(() => widget.model.mute(true)),
          ),
        ],
      ),
      if (error != null)
        Text(error!, style: type(14, color: palette(context).error)),
    ],
  );
}

class ReleaseSettings extends StatefulWidget {
  const ReleaseSettings({
    super.key,
    required this.model,
    this.showHeading = true,
  });
  final ReleaseUpdates model;
  final bool showHeading;
  @override
  State<ReleaseSettings> createState() => _ReleaseSettingsState();
}

class _UpdateControls extends StatelessWidget {
  const _UpdateControls({required this.model});
  final ReleaseUpdates model;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model.transfer,
    builder: (context, _) {
      final transfer = model.transfer, colors = palette(context);
      if (transfer.platform == null) {
        return Text('此平台暂不支持应用内安装', style: type(14, color: colors.muted));
      }
      final total = transfer.total, received = transfer.received;
      final fraction = total == null || total == 0
          ? null
          : (received / total).clamp(0.0, 1.0);
      final phase = transfer.phase;
      final message = switch (phase) {
        TransferPhase.idle => null,
        TransferPhase.resolving => '正在获取官方校验信息…',
        TransferPhase.downloading =>
          '已下载 ${(received / 1048576).toStringAsFixed(1)}${total == null ? '' : ' / ${(total / 1048576).toStringAsFixed(1)}'} MB',
        TransferPhase.verifying => '正在校验安装包…',
        TransferPhase.ready => '安装包已验证',
        TransferPhase.installing =>
          transfer.platform?.isAndroid == true ? '等待系统安装确认' : '正在准备重启…',
        TransferPhase.handedOff => '安装已交由系统处理',
        TransferPhase.failed => transfer.error ?? '更新未完成，请重试',
      };
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 6),
          ModeSelector(
            [for (final route in DownloadRoute.values) route.label],
            transfer.route.index,
            (index) => transfer.choose(DownloadRoute.values[index]),
            enabled: !transfer.busy,
          ),
          const SizedBox(height: 8),
          if (phase == TransferPhase.downloading && fraction != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                height: 5,
                color: colors.fill,
                alignment: Alignment.centerLeft,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: fraction),
                  duration: motionTime(context, 140),
                  builder: (_, value, _) => FractionallySizedBox(
                    widthFactor: value,
                    child: ColoredBox(
                      color: colors.accent,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
          ],
          if (message != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Semantics(
                liveRegion: phase != TransferPhase.downloading,
                child: Text(
                  message,
                  style: type(
                    14,
                    color: phase == TransferPhase.failed
                        ? colors.error
                        : colors.muted,
                  ),
                ),
              ),
            ),
          if (phase != TransferPhase.handedOff)
            ActionPill(
              transfer.busy && phase != TransferPhase.installing
                  ? '取消下载'
                  : transfer.canInstall || phase == TransferPhase.installing
                  ? (transfer.platform?.isWindows == true ? '安装并重启' : '安装更新')
                  : phase == TransferPhase.failed
                  ? '重新下载'
                  : '下载更新',
              key: const ValueKey('release-transfer-action'),
              primary: !transfer.busy,
              icon: transfer.busy
                  ? CupertinoIcons.clock
                  : transfer.canInstall
                  ? CupertinoIcons.checkmark_circle
                  : CupertinoIcons.arrow_down_circle,
              onTap: phase == TransferPhase.installing
                  ? null
                  : transfer.busy
                  ? transfer.cancel
                  : transfer.canInstall
                  ? model.install
                  : model.download,
            ),
        ],
      );
    },
  );
}

class _ReleaseSettingsState extends State<ReleaseSettings> {
  bool saving = false;
  String? error;

  Future<void> act(Future<void> Function() operation) async {
    if (saving) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await operation();
    } catch (_) {
      if (mounted) setState(() => error = '操作未完成，请检查设备或重试');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.model, widget.model.transfer]),
    builder: (context, _) {
      final model = widget.model,
          colors = palette(context),
          disabled =
              designPreview ||
              saving ||
              model.transfer.busy ||
              model.status == UpdateStatus.checking;
      final description = switch (model.status) {
        UpdateStatus.idle => designPreview ? '视觉预览版' : '稳定版',
        UpdateStatus.checking => '正在连接 GitHub…',
        UpdateStatus.current =>
          model.transfer.confirmedVersion == null
              ? '已是最新稳定版'
              : '已更新至 ${model.installed}',
        UpdateStatus.available => '有新版本 ${model.latest}',
        UpdateStatus.limited => 'GitHub 请求过多，请稍后重试',
        UpdateStatus.unavailable => '暂时无法检查更新，请稍后重试',
      };
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.showHeading) ...[
            Text('软件更新', style: type(22, weight: FontWeight.w700)),
            const SizedBox(height: 12),
          ],
          if (designPreview)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                '视觉预览版保留音乐播放和登录功能，使用独立数据目录，已关闭自动更新。',
                style: type(14, color: colors.muted),
              ),
            ),
          Row(
            children: [
              Icon(
                CupertinoIcons.arrow_down_circle,
                size: 24,
                color: colors.accent,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Aonia ${model.installed}',
                  style: type(18, weight: FontWeight.w600),
                ),
              ),
              RoundTool(
                key: const ValueKey('check-release'),
                label: '检查更新',
                icon: CupertinoIcons.refresh,
                fill: colors.fill,
                onTap: disabled ? null : () => model.check(manual: true),
              ),
            ],
          ),
          Semantics(
            liveRegion: true,
            child: softSwap(
              context,
              alignment: Alignment.centerLeft,
              child: Text(
                description,
                key: ValueKey(description),
                style: type(15, color: colors.muted),
              ),
            ),
          ),
          if (model.status == UpdateStatus.available)
            _UpdateControls(model: model),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionPill(
                '查看更新内容',
                key: const ValueKey('view-release-notes'),
                icon: CupertinoIcons.sparkles,
                onTap: () => showReleaseNotes(context, model),
              ),
              ActionPill(
                designPreview
                    ? '仅正式版启用'
                    : model.muted
                    ? '恢复启动提醒'
                    : '30 天不再提示',
                key: const ValueKey('settings-snooze'),
                icon: CupertinoIcons.bell,
                onTap: disabled
                    ? null
                    : () => act(() => model.mute(!model.muted)),
              ),
            ],
          ),
          if (error != null) Text(error!, style: type(14, color: colors.error)),
        ],
      );
    },
  );
}
