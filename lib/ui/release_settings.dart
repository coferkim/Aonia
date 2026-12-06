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
    Navigator.of(context).push<void>(
      RawDialogRoute<void>(
        barrierLabel: '关闭更新提醒',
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
                constraints: const BoxConstraints(maxWidth: 390),
                child: LiquidSurface(
                  radius: 30,
                  density: .96,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(23),
                    child: _ReleaseNotice(model),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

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
          transfer.platform == UpdatePlatform.android ? '等待系统安装确认' : '正在准备重启…',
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
                  ? (transfer.platform == UpdatePlatform.windows
                        ? '安装并重启'
                        : '安装更新')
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
                '独立界面预览，不连接账号、播放服务或自动更新。',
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
          ActionPill(
            designPreview
                ? '仅正式版启用'
                : model.muted
                ? '恢复启动提醒'
                : '30 天不再提示',
            key: const ValueKey('settings-snooze'),
            icon: CupertinoIcons.bell,
            onTap: disabled ? null : () => act(() => model.mute(!model.muted)),
          ),
          if (error != null) Text(error!, style: type(14, color: colors.error)),
        ],
      );
    },
  );
}
