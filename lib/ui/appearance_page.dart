import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_selector/file_selector.dart';

import '../features/social.dart';
import '../studio/controller.dart';
import 'account_manager_page.dart';
import 'ad_rewards.dart';
import 'appearance.dart';
import 'cache_settings.dart';
import 'design.dart';
import 'feature_center.dart' show FeatureCenter;
import 'feature_layout.dart';
import 'refresh_rate.dart';
import 'release_settings.dart';
import 'spatial_playlists_page.dart';

class AppearancePage extends StatelessWidget {
  const AppearancePage({super.key, this.studio});
  final StudioController? studio;

  @override
  Widget build(BuildContext context) {
    final model = AppearanceScope.of(context)!;
    const modes = [null, Brightness.light, Brightness.dark];

    return FeatureFrame(
      name: '设置',
      maxWidth: 1152,
      child: LayoutBuilder(
        builder: (context, bounds) => ListView(
          key: const ValueKey('settings-scroll'),
          padding: EdgeInsets.fromLTRB(
            bounds.maxWidth < 540 ? 16 : 26,
            8,
            bounds.maxWidth < 540 ? 16 : 26,
            32,
          ),
          children: [
            _SettingsSection(
              '显示与主题',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _SettingLabel('显示模式'),
                  ModeSelector(
                    const ['系统', '浅色', '深色'],
                    modes.indexOf(model.brightness),
                    (index) => model.change(modes[index], model.tint),
                  ),
                  const SizedBox(height: 18),
                  const _SettingLabel('主题色'),
                  Wrap(
                    spacing: 5,
                    runSpacing: 6,
                    children: [
                      for (final tint in StudioTint.values)
                        _TintSwatch(model, tint),
                    ],
                  ),
                  const SizedBox(height: 17),
                  const _SettingLabel('玻璃浓度'),
                  ModeSelector(
                    GlassFinish.values.map((finish) => finish.label).toList(),
                    model.finish.index,
                    (index) => model.change(
                      model.brightness,
                      model.tint,
                      material: GlassFinish.values[index],
                    ),
                  ),
                  const SizedBox(height: 17),
                  _RefreshRateSetting(model),
                ],
              ),
            ),
            if (studio?.mediaCache case final cache?)
              _SettingsSection('自动缓存', child: CacheSettings(cache)),
            _SettingsSection(
              '全屏样式',
              child: ModeSelector(
                FullVinylStyle.values.map((style) => style.label).toList(),
                model.fullVinyl.index,
                (index) => model.setFullVinyl(FullVinylStyle.values[index]),
              ),
            ),
            if (studio case final controller?)
              _SettingsSection(
                '音效',
                child: ListenableBuilder(
                  listenable: controller.spatial ?? controller,
                  builder: (context, _) {
                    final spatial = controller.spatial;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _SettingLabel('实验项目'),
                        StudioRow(
                          title: '空间补算',
                          detail: spatial?.statusText ?? '仅支持桌面端',
                          leading: Icon(
                            CupertinoIcons.waveform,
                            color: palette(context).muted,
                          ),
                          trailing: CupertinoSwitch(
                            value: controller.spatialEnabled,
                            activeTrackColor: palette(context).accent,
                            onChanged: spatial == null || !spatial.supported
                                ? null
                                : (value) {
                                    model.setSpatial(value);
                                    controller.setSpatial(value);
                                  },
                          ),
                        ),
                        const _SettingDivider(),
                        StudioRow(
                          title: '补算歌单',
                          detail: model.spatialPlaylists.isEmpty
                              ? '未选择 · 仅补算当前播放队列'
                              : '已选择 ${model.spatialPlaylists.length} 个歌单',
                          leading: Icon(
                            CupertinoIcons.music_note_list,
                            color: palette(context).muted,
                          ),
                          onTap: spatial == null || !spatial.supported
                              ? null
                              : () => Navigator.push(
                                  context,
                                  featureRoute(
                                    context,
                                    SpatialPlaylistsPage(studio: controller),
                                  ),
                                ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            _CustomAppearance(model),
            if (studio case final controller?)
              _SettingsSection(
                '账号',
                child: _AccountSection(controller),
              ),
            if (ReleaseScope.of(context) case final releases?)
              _SettingsSection(
                '软件更新',
                child: ReleaseSettings(model: releases, showHeading: false),
              ),
            if (studio case final controller?)
              _SettingsSection(
                '实验与开发',
                child: Column(
                  children: [
                    ListenableBuilder(
                      listenable: controller.together,
                      builder: (context, _) => StudioRow(
                        title: '一起听 · 实验功能',
                        detail: '尚不完善',
                        leading: Icon(
                          CupertinoIcons.headphones,
                          color: palette(context).muted,
                        ),
                        trailing: CupertinoSwitch(
                          value: controller.together.enabled,
                          activeTrackColor: palette(context).accent,
                          onChanged: (value) async {
                            try {
                              await controller.together.setEnabled(value);
                            } catch (_) {
                              controller.notifyUser('未能保存一起听设置');
                            }
                          },
                        ),
                      ),
                    ),
                    const _SettingDivider(),
                    StudioRow(
                      key: const ValueKey('features'),
                      title: '音乐服务',
                      detail: '开发者模式',
                      leading: Icon(
                        CupertinoIcons.square_grid_2x2,
                        color: palette(context).muted,
                      ),
                      onTap: () => Navigator.push(
                        context,
                        featureRoute(
                          context,
                          FeatureCenter(studio: controller),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AccountSection extends StatefulWidget {
  const _AccountSection(this.studio);
  final StudioController studio;

  @override
  State<_AccountSection> createState() => _AccountSectionState();
}

class _AccountSectionState extends State<_AccountSection> {
  late Future<({SocialUser? user, Membership? membership})> _info = _load();

  @override
  void initState() {
    super.initState();
    unawaited(widget.studio.accounts.load());
  }

  Future<({SocialUser? user, Membership? membership})> _load() async {
    try {
      final user = await widget.studio.viewer;
      if (user == null) return (user: null, membership: null);
      final api = SocialApi(widget.studio.backend.runFeature);
      Membership? member;
      try {
        member = await api.membership(user.id);
      } catch (_) {}
      return (user: user, membership: member ?? user.membership);
    } catch (_) {
      return (user: null, membership: null);
    }
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _info = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.studio;
    final colors = palette(context);
    return ListenableBuilder(
      listenable: controller.accounts,
      builder: (context, _) =>
          FutureBuilder<({SocialUser? user, Membership? membership})>(
            future: _info,
            builder: (context, snapshot) {
              final user = snapshot.data?.user;
              final member = snapshot.data?.membership;
              final standard =
                  user != null && member?.tier == MemberTier.standard;
              final savedCount = controller.accounts.saved.length;
              final detail = user != null
                  ? savedCount > 1
                        ? '${user.name} · 已保存 $savedCount 个账号'
                        : '${user.name} · 切换或管理账号'
                  : savedCount > 0
                  ? '未登录 · 已保存 $savedCount 个账号'
                  : '扫码或短信登录';
              return Column(
                children: [
                  StudioRow(
                    key: const ValueKey('settings-account-manager'),
                    title: '账号管理',
                    detail: detail,
                    leading: Icon(
                      CupertinoIcons.person_2,
                      color: colors.muted,
                    ),
                    onTap: () async {
                      await Navigator.push(
                        context,
                        featureRoute(
                          context,
                          AccountManagementPage(studio: controller),
                        ),
                      );
                      if (mounted) _reload();
                    },
                  ),
                  if (standard) ...[
                    const _SettingDivider(),
                    StudioRow(
                      key: const ValueKey('settings-ad-reward'),
                      title: '看广告领听歌时长',
                      detail: '普通用户观看广告领取免费听歌时长',
                      leading: Icon(
                        CupertinoIcons.play_rectangle,
                        color: colors.accent,
                      ),
                      onTap: () => Navigator.push(
                        context,
                        featureRoute(
                          context,
                          AdRewardPage(studio: controller, uid: user.id),
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection(this.title, {required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final heading = Semantics(
      header: true,
      child: Text(title, style: type(20, weight: FontWeight.w700)),
    );
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: palette(context).rule)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 19),
      child: LayoutBuilder(
        builder: (context, bounds) => bounds.maxWidth >= 900
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 280,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 5, right: 16),
                      child: heading,
                    ),
                  ),
                  Expanded(child: child),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [heading, const SizedBox(height: 12), child],
              ),
      ),
    );
  }
}

class _SettingDivider extends StatelessWidget {
  const _SettingDivider();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Container(height: 1, color: palette(context).rule),
  );
}

class _SettingLabel extends StatelessWidget {
  const _SettingLabel(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      label,
      style: type(13, color: palette(context).muted, weight: FontWeight.w600),
    ),
  );
}

class _RefreshRateSetting extends StatefulWidget {
  const _RefreshRateSetting(this.model);
  final Appearance model;

  @override
  State<_RefreshRateSetting> createState() => _RefreshRateSettingState();
}

class _RefreshRateSettingState extends State<_RefreshRateSetting> {
  @override
  void initState() {
    super.initState();
    unawaited(DisplayRefresh.instance.refreshCapabilities());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: DisplayRefresh.instance,
    builder: (context, _) {
      final display = DisplayRefresh.instance;
      final options = display.options;
      final active = DisplayRefresh.activeOption(
        widget.model.refreshRate,
        options,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SettingLabel(
            display.maxHz > 60
                ? '高刷新率 · 屏幕最高 ${display.maxHz}Hz'
                : '高刷新率 · 当前屏幕最高 60Hz',
          ),
          ModeSelector(
            [for (final hz in options) '${hz}Hz'],
            options.indexOf(active),
            (index) => widget.model.setRefreshRate(options[index]),
            key: const ValueKey('refresh-rate-selector'),
            enabled: options.length > 1,
          ),
        ],
      );
    },
  );
}

class _TintSwatch extends StatelessWidget {
  const _TintSwatch(this.model, this.tint);
  final Appearance model;
  final StudioTint tint;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final selected = model.rgb == null && model.tint == tint;
    final swatch = colors.dark ? tint.dark : tint.light;
    return SpringTap(
      key: ValueKey('tint-${tint.name}'),
      label: tint.label,
      selected: selected,
      hint: false,
      onTap: () => model.change(model.brightness, tint, preset: true),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: motionTime(context, 195),
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? colors.ink : clear,
                  width: 1.5,
                ),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: swatch,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: colors.line.withValues(alpha: .72),
                    width: 1,
                  ),
                ),
                child: SizedBox.square(
                  dimension: 32,
                  child: AnimatedOpacity(
                    duration: motionTime(context, 160),
                    opacity: selected ? 1 : 0,
                    child: Icon(
                      CupertinoIcons.checkmark,
                      size: 15,
                      color: swatch.computeLuminance() > .45
                          ? const Color(0xff191b20)
                          : white,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(tint.label, style: type(11, color: colors.muted)),
          ],
        ),
      ),
    );
  }
}

class _CustomAppearance extends StatefulWidget {
  const _CustomAppearance(this.model);
  final Appearance model;

  @override
  State<_CustomAppearance> createState() => _CustomAppearanceState();
}

class _CustomAppearanceState extends State<_CustomAppearance> {
  late final color = TextEditingController(
    text: widget.model.rgb == null
        ? ''
        : '#${widget.model.rgb!.toRadixString(16).padLeft(6, '0').toUpperCase()}',
  );
  String? error;
  bool loading = false;

  @override
  void dispose() {
    color.dispose();
    super.dispose();
  }

  void apply() {
    final next = Appearance.parseRgb(color.text);
    setState(() => error = next == null ? '颜色格式：#3B82F6 或 59,130,246' : null);
    if (next != null) widget.model.setRgb(next);
  }

  Future<void> pick() async {
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'TTF / OTF',
            extensions: ['ttf', 'otf'],
            mimeTypes: ['font/ttf', 'font/otf', 'application/octet-stream'],
            uniformTypeIdentifiers: [
              'public.truetype-font',
              'public.opentype-font',
            ],
          ),
        ],
      );
      if (file == null || !mounted) return;
      if (await file.length() > 48 * 1024 * 1024) throw const FormatException();
      final bytes = await file.readAsBytes();
      if (mounted) await widget.model.importFont(bytes, file.name);
    } catch (_) {
      if (mounted) setState(() => error = '未能导入字体，请选择小于 48 MB 的 TTF 或 OTF 文件');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    return _SettingsSection(
      '颜色与字体',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SettingLabel('自定义颜色 · RGB'),
          Row(
            children: [
              Expanded(
                child: GlassInput(
                  key: const ValueKey('theme-rgb'),
                  controller: color,
                  placeholder: '#RRGGBB 或 R,G,B',
                  decoration: fieldDecoration(context),
                  onSubmitted: (_) => apply(),
                ),
              ),
              const SizedBox(width: 8),
              RoundTool(
                label: '应用颜色',
                icon: CupertinoIcons.checkmark,
                fill: palette(context).accentWash,
                onTap: apply,
              ),
            ],
          ),
          const SizedBox(height: 11),
          StudioRow(
            title: '界面字体',
            detail: model.fontName ?? '系统默认',
            leading: Icon(
              CupertinoIcons.textformat,
              color: palette(context).muted,
            ),
            onTap: loading ? null : pick,
            trailing: model.fontId == null
                ? null
                : RoundTool(
                    label: '恢复系统字体',
                    icon: CupertinoIcons.arrow_counterclockwise,
                    onTap: model.resetFont,
                  ),
          ),
          const _SettingDivider(),
          StudioRow(
            title: '字号',
            detail: '${(model.fontScale * 100).round()}%',
            leading: Icon(
              CupertinoIcons.textformat_size,
              color: palette(context).muted,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                RoundTool(
                  label: '缩小字号',
                  icon: CupertinoIcons.minus,
                  size: 36,
                  onTap: model.fontScale <= .8
                      ? null
                      : () => model.setScale(model.fontScale - .05),
                ),
                RoundTool(
                  label: '放大字号',
                  icon: CupertinoIcons.plus,
                  size: 36,
                  onTap: model.fontScale >= 1.5
                      ? null
                      : () => model.setScale(model.fontScale + .05),
                ),
              ],
            ),
          ),
          if (error != null)
            Text(error!, style: type(13, color: palette(context).error)),
        ],
      ),
    );
  }
}
