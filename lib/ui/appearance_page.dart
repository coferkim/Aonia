import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageFilter, TileMode;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';

import '../features/social.dart';
import '../studio/controller.dart';
import '../studio/song_download.dart';
import '../studio/still_artwork.dart';
import '../studio/together.dart';
import 'account_manager_page.dart';
import 'ad_rewards.dart';
import 'appearance.dart';
import 'cache_settings.dart';
import 'design.dart';
import 'feature_center.dart' show FeatureCenter;
import 'feature_layout.dart';
import 'lyric_artwork.dart';
import 'photo_picker.dart';
import 'refresh_rate.dart';
import 'release_settings.dart';
import 'spatial_playlists_page.dart';
import 'together_page.dart';

class AppearancePage extends StatelessWidget {
  const AppearancePage({super.key, this.studio});
  final StudioController? studio;

  @override
  Widget build(BuildContext context) {
    final model = AppearanceScope.of(context)!;
    const modes = [null, Brightness.light, Brightness.dark];

    return FeatureFrame(
      name: '设置',
      player: studio,
      maxWidth: 1152,
      child: LayoutBuilder(
        builder: (context, bounds) => ListView(
          scrollCacheExtent: const ScrollCacheExtent.pixels(520),
          key: const ValueKey('settings-scroll'),
          padding: EdgeInsets.fromLTRB(
            bounds.maxWidth < 540 ? 16 : 26,
            8,
            bounds.maxWidth < 540 ? 16 : 26,
            detailClearance(studio?.current != null),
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
                    spacing: 4,
                    runSpacing: 6,
                    children: [
                      for (final tint in StudioTint.values)
                        _TintSwatch(model, tint),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _CustomTintInput(model),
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
                  const _SettingLabel('软件背景'),
                  AppBackgroundEditor(model: model),
                  const SizedBox(height: 17),
                  _RefreshRateSetting(model),
                  const SizedBox(height: 14),
                  StudioRow(
                    title: '减少动态效果',
                    detail: model.reduceMotion ? '已减少位移、回弹和背景动画' : '跟随系统设置',
                    leading: Icon(
                      CupertinoIcons.circle_lefthalf_fill,
                      color: palette(context).muted,
                    ),
                    trailing: CupertinoSwitch(
                      key: const ValueKey('reduce-motion'),
                      value: model.reduceMotion,
                      activeTrackColor: palette(context).lyricInk,
                      onChanged: model.setReduceMotion,
                    ),
                  ),
                  const SizedBox(height: 10),
                  StudioRow(
                    title: '屏幕防拖影优化',
                    detail: model.antiGhosting
                        ? '已抬升暗部灰阶并关闭滚动模糊，减轻老旧/更换屏幕残影'
                        : '针对老旧或更换屏幕减轻滑动与歌词拖影',
                    leading: Icon(
                      CupertinoIcons.eye,
                      color: palette(context).muted,
                    ),
                    trailing: CupertinoSwitch(
                      key: const ValueKey('anti-ghosting'),
                      value: model.antiGhosting,
                      activeTrackColor: palette(context).lyricInk,
                      onChanged: model.setAntiGhosting,
                    ),
                  ),
                  const _SettingDivider(),
                  const _SettingLabel('全屏样式'),
                  AdaptiveLyricOptions(
                    layout: ModeSelector(
                      LyricScene.values.map((scene) => scene.label).toList(),
                      model.lyricScene.index,
                      (index) => model.setLyricScene(LyricScene.values[index]),
                      key: const ValueKey('lyric-stage-mode'),
                    ),
                    tone: ModeSelector(
                      const ['自动', '浅色', '深色'],
                      model.lyricTone == null
                          ? 0
                          : model.lyricTone == Brightness.light
                          ? 1
                          : 2,
                      (index) => model.setLyricTone(
                        const [null, Brightness.light, Brightness.dark][index],
                      ),
                      key: const ValueKey('lyric-stage-tone'),
                    ),
                  ),
                  LyricArtworkEditor(scene: model.lyricScene),
                  StageOptions(scene: model.lyricScene),
                ],
              ),
            ),
            if (studio?.mediaCache case final cache?)
              _SettingsSection('自动缓存', child: CacheSettings(cache)),
            if (studio case final controller?)
              _SettingsSection('下载', child: _DownloadSection(controller)),
            _CustomAppearance(model),
            if (studio case final controller?)
              _SettingsSection('账号', child: _AccountSection(controller)),
            if (ReleaseScope.of(context) case final releases?)
              _SettingsSection(
                '软件更新',
                child: ReleaseSettings(model: releases, showHeading: false),
              ),
            if (studio case final controller?)
              _SettingsSection(
                '实验与开发',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ListenableBuilder(
                      listenable: controller.spatial ?? controller,
                      builder: (context, _) {
                        final spatial = controller.spatial;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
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
                                        SpatialPlaylistsPage(
                                          studio: controller,
                                        ),
                                      ),
                                    ),
                            ),
                          ],
                        );
                      },
                    ),
                    const _SettingDivider(),
                    ListenableBuilder(
                      listenable: controller.together,
                      builder: (context, _) {
                        final together = controller.together;
                        final detail = together.room != null
                            ? '正在与 ${together.partner?.name ?? '好友'} 一起听 · ${formatTogetherSummary(together.sessionDuration)}'
                            : together.enabled
                            ? '已开启 · 断联重连自动同步播放进度'
                            : '开启后可与好友同步播放进度与队列';
                        return StudioRow(
                          key: const ValueKey('settings-together'),
                          title: '一起听',
                          detail: detail,
                          leading: Icon(
                            CupertinoIcons.headphones,
                            color: together.room != null
                                ? palette(context).accent
                                : palette(context).muted,
                          ),
                          onTap: !together.enabled
                              ? null
                              : () => Navigator.push(
                                  context,
                                  featureRoute(
                                    context,
                                    TogetherPage(controller),
                                  ),
                                ),
                          trailing: CupertinoSwitch(
                            value: together.enabled,
                            activeTrackColor: palette(context).accent,
                            onChanged: (value) async {
                              try {
                                await together.setEnabled(value);
                              } catch (_) {
                                controller.notifyUser('未能保存一起听设置');
                              }
                            },
                          ),
                        );
                      },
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
            _SettingsSection('开源项目', child: _GitHubProjectCard(studio: studio)),
          ],
        ),
      ),
    );
  }
}

class _DownloadSection extends StatelessWidget {
  const _DownloadSection(this.studio);
  final StudioController studio;

  bool get _mobile =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  Future<void> _pick(BuildContext context) async {
    try {
      final picked = await pickDownloadDirectory(
        initialDirectory: studio.downloadDirectory,
      );
      if (picked == null) return;
      await studio.setDownloadDirectory(picked);
      studio.notifyUser('已设置下载目录');
    } on PlatformException catch (error) {
      studio.notifyUser(error.message ?? '无法打开文件夹选择器');
    } catch (_) {
      studio.notifyUser('无法选择下载目录');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return ListenableBuilder(
      listenable: studio,
      builder: (context, _) {
        final dir = studio.downloadDirectory;
        final display = dir == null
            ? (_mobile ? '默认 · 系统「下载 (Downloads)」文件夹' : '未设置 · 每次下载时询问保存位置')
            : formatDownloadDirectoryLabel(dir);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StudioRow(
              key: const ValueKey('settings-download-dir'),
              leading: Icon(CupertinoIcons.folder, color: colors.muted),
              title: '下载目录',
              detail: display,
              onTap: () => _pick(context),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionPill(
                  dir == null ? '选择下载目录' : '更改目录',
                  key: const ValueKey('settings-pick-download-dir'),
                  icon: CupertinoIcons.folder_badge_plus,
                  onTap: () => _pick(context),
                ),
                if (dir != null)
                  ActionPill(
                    _mobile ? '恢复系统下载目录' : '恢复每次询问',
                    key: const ValueKey('settings-clear-download-dir'),
                    icon: CupertinoIcons.arrow_counterclockwise,
                    onTap: () async {
                      await studio.setDownloadDirectory(null);
                      studio.notifyUser(
                        _mobile ? '已恢复为系统「下载」文件夹' : '已恢复为每次下载时询问',
                      );
                    },
                  ),
              ],
            ),
          ],
        );
      },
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
                    leading: Icon(CupertinoIcons.person_2, color: colors.muted),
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

class AdaptiveLyricOptions extends StatelessWidget {
  const AdaptiveLyricOptions({
    super.key,
    required this.layout,
    required this.tone,
  });
  final Widget layout, tone;

  @override
  Widget build(BuildContext context) {
    Widget group(String name, Widget field) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [_SettingLabel(name), field],
    );
    // The scene strip now carries seven labels, so it spans the full row
    // instead of sharing it with the tone picker.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        group('歌词布局', layout),
        const SizedBox(height: 16),
        group('全屏配色', tone),
      ],
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection(this.title, {required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final heading = Semantics(
      header: true,
      child: Text(title, style: type(20, weight: FontWeight.w700)),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: colors.surface.withValues(
          alpha: colors.glassAlpha(colors.dark ? .72 : .78),
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: palette(context).rule),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: MediaQuery.sizeOf(context).width < 540 ? 12 : 22,
        vertical: 13,
      ),
      child: LayoutBuilder(
        builder: (context, bounds) => bounds.maxWidth >= 900
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 224,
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
                      color: swatch.computeLuminance() > .20
                          ? const Color(0xff191b20)
                          : white,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tint.label,
              style: type(12, color: selected ? colors.ink : colors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomTintInput extends StatefulWidget {
  const _CustomTintInput(this.model);
  final Appearance model;

  @override
  State<_CustomTintInput> createState() => _CustomTintInputState();
}

class _CustomTintInputState extends State<_CustomTintInput> {
  late final TextEditingController color = TextEditingController(
    text: widget.model.rgb == null
        ? ''
        : '#${widget.model.rgb!.toRadixString(16).padLeft(6, '0').toUpperCase()}',
  );
  String? error;

  @override
  void didUpdateWidget(_CustomTintInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.model.rgb == null && color.text.isNotEmpty) {
      color.clear();
      error = null;
    }
  }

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

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final previewRgb = Appearance.parseRgb(color.text) ?? widget.model.rgb;
    final previewColor = previewRgb != null
        ? Color(0xff000000 | previewRgb)
        : colors.accent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SettingLabel('自定义主题色 · RGB'),
        Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: previewColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: widget.model.rgb != null ? colors.ink : colors.line,
                  width: widget.model.rgb != null ? 1.5 : 1,
                ),
              ),
              child: widget.model.rgb == null
                  ? null
                  : Icon(
                      CupertinoIcons.checkmark,
                      size: 13,
                      color: previewColor.computeLuminance() > .20
                          ? const Color(0xff191b20)
                          : white,
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GlassInput(
                key: const ValueKey('theme-rgb'),
                controller: color,
                placeholder: '#RRGGBB 或 R,G,B',
                decoration: fieldDecoration(context),
                onChanged: (_) => setState(() => error = null),
                onSubmitted: (_) => apply(),
              ),
            ),
            const SizedBox(width: 8),
            RoundTool(
              label: '应用颜色',
              icon: CupertinoIcons.checkmark,
              fill: colors.accentWash,
              onTap: apply,
            ),
          ],
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(error!, style: type(13, color: colors.error)),
          ),
      ],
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
  String? error;
  bool loading = false;

  Future<void> pick({bool reuse = false}) async {
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      if (reuse) {
        await widget.model.selectImportedFont();
        return;
      }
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
      if (mounted) {
        setState(
          () => error = reuse
              ? '未找到已导入的字体，请重新导入'
              : '未能导入字体，请选择小于 48 MB 的 TTF 或 OTF 文件',
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    return _SettingsSection(
      '字体与排版',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: _SettingLabel('界面字体')),
              ActionPill(
                loading ? '载入中' : '导入字体',
                key: const ValueKey('font-import'),
                icon: CupertinoIcons.plus,
                onTap: loading ? null : pick,
              ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, box) {
              final compact =
                  box.maxWidth < 435 ||
                  MediaQuery.textScalerOf(context).scale(14) > 18;
              final options = [
                for (final font in [null, ...BuiltInFont.values])
                  _FontChoice(
                    font: font,
                    compact: compact,
                    selected: model.fontId == font?.id,
                    onTap: loading
                        ? null
                        : () {
                            if (error != null) setState(() => error = null);
                            model.selectFont(font);
                          },
                  ),
              ];
              return compact
                  ? Column(spacing: 6, children: options)
                  : Row(
                      spacing: 10,
                      children: [
                        for (final option in options) Expanded(child: option),
                      ],
                    );
            },
          ),
          if (model.importedFontName case final name?)
            StudioRow(
              key: const ValueKey('font-imported'),
              title: '已导入字体',
              detail: name,
              leading: Icon(
                CupertinoIcons.textformat,
                color: palette(context).muted,
              ),
              trailing: model.usingImportedFont
                  ? Icon(
                      CupertinoIcons.checkmark_circle_fill,
                      color: palette(context).lyricInk,
                    )
                  : null,
              onTap: loading ? null : () => pick(reuse: true),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                error!,
                style: type(13, color: palette(context).error),
              ),
            ),
          const SizedBox(height: 12),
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
        ],
      ),
    );
  }
}

class _FontChoice extends StatelessWidget {
  const _FontChoice({
    required this.font,
    required this.compact,
    required this.selected,
    required this.onTap,
  });

  final BuiltInFont? font;
  final bool compact, selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final title = font?.label ?? '系统默认';
    final label = Text(
      title,
      style: type(13, color: selected ? colors.lyricInk : colors.muted),
    );
    final sample = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        '听见春天',
        style: type(
          compact ? 18 : 23,
          color: colors.ink,
          weight: FontWeight.w400,
        ).copyWith(fontFamily: font?.family ?? systemFace),
      ),
    );
    final mark = AnimatedOpacity(
      opacity: selected ? 1 : 0,
      duration: motionTime(context, feedbackTime),
      child: Icon(
        CupertinoIcons.checkmark_circle_fill,
        size: 18,
        color: colors.lyricInk,
      ),
    );
    return SpringTap(
      key: ValueKey('font-${font?.name ?? 'system'}'),
      radius: 14,
      hint: false,
      label: title,
      selected: selected,
      onTap: onTap,
      child: AnimatedContainer(
        duration: motionTime(context, feedbackTime),
        curve: stateEase,
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? colors.accentWash : colors.surface,
          border: Border.all(color: selected ? colors.lyricInk : colors.rule),
          borderRadius: BorderRadius.circular(14),
        ),
        child: compact
            ? Row(
                spacing: 10,
                children: [
                  Expanded(child: sample),
                  Flexible(child: label),
                  mark,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  sample,
                  Row(
                    children: [
                      Expanded(child: label),
                      mark,
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

class _Contributor {
  const _Contributor({
    required this.name,
    required this.handle,
    required this.role,
    required this.bio,
    required this.avatarUrl,
    required this.profileUrl,
    required this.tier,
  });

  final String name, handle, role, bio, avatarUrl, profileUrl;
  // 0 = author (FerKim), 1 = major contributor (Ceality), 2 = contributor (Falliiing)
  final int tier;
}

class _GitHubProjectCard extends StatelessWidget {
  const _GitHubProjectCard({this.studio});
  final StudioController? studio;

  static const _repoUrl = 'https://github.com/coferkim/Aonia';
  static const _contributors = [
    _Contributor(
      name: 'FerKim',
      handle: '@coferkim',
      role: '作者 · Author',
      bio: '项目创建者与核心维护者',
      avatarUrl: 'https://avatars.githubusercontent.com/u/117432474?v=4',
      profileUrl: 'https://github.com/coferkim',
      tier: 0,
    ),
    _Contributor(
      name: 'Ceality',
      handle: '@Ceality',
      role: '核心贡献者',
      bio: '主要功能与界面体验贡献者',
      avatarUrl: 'https://avatars.githubusercontent.com/u/289346325?v=4',
      profileUrl: 'https://github.com/Ceality',
      tier: 1,
    ),
    _Contributor(
      name: 'Falliiing',
      handle: '@Falliiing',
      role: '贡献者',
      bio: '社区代码贡献者',
      avatarUrl: 'https://avatars.githubusercontent.com/u/269442178?v=4',
      profileUrl: 'https://github.com/Falliiing',
      tier: 2,
    ),
  ];

  Future<void> _openUrl(String url, String label) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host != 'github.com') {
      return;
    }
    try {
      if (Platform.isWindows) {
        await Process.start('explorer.exe', [url]);
        return;
      }
      if (Platform.isMacOS) {
        await Process.start('open', [url]);
        return;
      }
      if (Platform.isLinux) {
        await Process.start('xdg-open', [url]);
        return;
      }
    } catch (_) {}
    await Clipboard.setData(ClipboardData(text: url));
    studio?.notifyUser('已复制 $label 链接');
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final featured = _contributors.where((c) => c.tier <= 1).toList();
    final others = _contributors.where((c) => c.tier > 1).toList();

    return Column(
      key: const ValueKey('settings-github-card'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Project header: Aonia icon, repo name, license & GitHub button
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: Image.asset(
                'assets/brand/aonia.png',
                width: 46,
                height: 46,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  width: 46,
                  height: 46,
                  color: colors.accentWash,
                  alignment: Alignment.center,
                  child: Icon(
                    CupertinoIcons.music_note_2,
                    color: colors.accent,
                    size: 24,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('Aonia', style: type(19, weight: FontWeight.w800)),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.fill,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'GPL-3.0',
                          style: type(
                            11,
                            color: colors.muted,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'github.com/coferkim/Aonia',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type(12, color: colors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ActionPill(
              'GitHub',
              key: const ValueKey('github-repo-link'),
              icon: CupertinoIcons.arrow_up_right_square,
              primary: true,
              onTap: () => _openUrl(_repoUrl, 'Aonia GitHub'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Minimalist README summary
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: colors.fill.withValues(alpha: colors.dark ? .55 : .70),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.rule),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(CupertinoIcons.doc_text, size: 14, color: colors.muted),
                  const SizedBox(width: 6),
                  Text(
                    'README',
                    style: type(
                      12,
                      color: colors.muted,
                      weight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '液态玻璃风格的跨平台网易云音乐客户端。使用 Flutter 与 Dart 原生绘制，内置液态玻璃边缘折射着色器、全屏黑胶、桌面透明浮窗、实时音效引擎与多账号管理，直连官方服务无需自建后端。',
                style: type(13, color: colors.ink, height: 1.5),
              ),
              const SizedBox(height: 9),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final tag in const [
                    'Windows',
                    'Android',
                    'macOS',
                    'Linux',
                    '液态玻璃',
                  ])
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surface.withValues(
                          alpha: colors.dark ? .48 : .82,
                        ),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: colors.rule),
                      ),
                      child: Text(
                        tag,
                        style: type(
                          11,
                          color: colors.muted,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          '贡献者',
          style: type(13, color: colors.muted, weight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        // Prominent cards for Author (FerKim) and Major Contributor (Ceality)
        LayoutBuilder(
          builder: (context, constraints) {
            final sideBySide = constraints.maxWidth >= 420;
            final cards = [
              for (final person in featured)
                _ContributorCard(
                  person: person,
                  onTap: () => _openUrl(person.profileUrl, person.name),
                ),
            ];
            if (sideBySide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 12, child: cards[0]),
                  const SizedBox(width: 10),
                  Expanded(flex: 11, child: cards[1]),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [cards[0], const SizedBox(height: 8), cards[1]],
            );
          },
        ),
        if (others.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final person in others)
            _ContributorCard(
              person: person,
              onTap: () => _openUrl(person.profileUrl, person.name),
            ),
        ],
      ],
    );
  }
}

class _ContributorCard extends StatelessWidget {
  const _ContributorCard({required this.person, required this.onTap});
  final _Contributor person;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final isAuthor = person.tier == 0;
    final isMajor = person.tier == 1;
    final avatarSize = isAuthor ? 44.0 : (isMajor ? 40.0 : 32.0);
    final bgColor = isAuthor
        ? colors.accentWash.withValues(alpha: colors.dark ? .55 : .80)
        : isMajor
        ? colors.surface.withValues(alpha: colors.dark ? .55 : .88)
        : colors.fill.withValues(alpha: colors.dark ? .35 : .48);
    final borderColor = isAuthor
        ? colors.accent.withValues(alpha: colors.dark ? .58 : .42)
        : isMajor
        ? colors.accent.withValues(alpha: colors.dark ? .32 : .24)
        : colors.rule;

    return SpringTap(
      key: ValueKey('github-contributor-${person.name}'),
      label: '${person.name} · ${person.role}',
      onTap: onTap,
      radius: 16,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: isAuthor || isMajor ? 12 : 11,
          vertical: isAuthor ? 11 : (isMajor ? 10 : 8),
        ),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor, width: isAuthor ? 1.35 : 1.0),
        ),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.all(isAuthor ? 2.0 : (isMajor ? 1.5 : 0)),
              decoration: isAuthor || isMajor
                  ? BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: colors.accent.withValues(
                          alpha: isAuthor ? .85 : .48,
                        ),
                        width: isAuthor ? 1.8 : 1.2,
                      ),
                    )
                  : null,
              child: ClipOval(
                child: Image.network(
                  person.avatarUrl,
                  width: avatarSize,
                  height: avatarSize,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    width: avatarSize,
                    height: avatarSize,
                    color: colors.accentWash,
                    alignment: Alignment.center,
                    child: Text(
                      person.name.substring(0, 1).toUpperCase(),
                      style: type(
                        isAuthor ? 18 : 15,
                        color: colors.accent,
                        weight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        person.name,
                        style: type(
                          isAuthor ? 16 : (isMajor ? 15 : 13.5),
                          weight: isAuthor || isMajor
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: isAuthor
                              ? colors.accent
                              : isMajor
                              ? colors.accentWash
                              : colors.fill,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          person.role,
                          style: type(
                            10.5,
                            color: isAuthor
                                ? white
                                : isMajor
                                ? colors.accent
                                : colors.muted,
                            weight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isAuthor || isMajor
                        ? '${person.handle} · ${person.bio}'
                        : person.handle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type(11.5, color: colors.muted),
                  ),
                ],
              ),
            ),
            Icon(CupertinoIcons.chevron_right, size: 14, color: colors.muted),
          ],
        ),
      ),
    );
  }
}

class AppBackgroundEditor extends StatefulWidget {
  const AppBackgroundEditor({
    super.key,
    required this.model,
    this.pick = pickPhoto,
  });
  final Appearance model;
  final Future<XFile?> Function() pick;

  @override
  State<AppBackgroundEditor> createState() => _AppBackgroundEditorState();
}

class _AppBackgroundEditorState extends State<AppBackgroundEditor> {
  bool _busy = false;
  String? _error;

  Future<void> _edit({bool reset = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (reset) {
        await widget.model.resetAppBackground();
      } else {
        final file = await widget.pick();
        if (file == null || !mounted) return;
        if (await file.length() > maxArtworkBytes) {
          throw const FormatException('请选择 20 MB 以内的图片');
        }
        final bytes = await file.readAsBytes();
        if (mounted) await widget.model.importAppBackground(bytes);
      }
    } catch (failure) {
      if (mounted) {
        _error = failure is FormatException
            ? failure.message
            : reset
            ? '恢复默认失败，请重试'
            : '导入失败，请检查图片或本地存储空间';
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      widget.model.appBackgroundMode == AppBackgroundMode.cover
          ? ListenableBuilder(
              listenable: widget.model.coverBackground,
              builder: (context, _) => _editor(context),
            )
          : _editor(context);

  Widget _editor(BuildContext context) {
    final colors = palette(context);
    final model = widget.model;
    final mode = model.appBackgroundMode;
    final customBg = model.appBackground;
    final activeBg = model.activeAppBackground;
    final blur = model.appBackgroundBlur;
    final previewBlur = (blur * .22).clamp(0.0, 8.0);
    final showBlurSlider =
        mode == AppBackgroundMode.cover ||
        (mode == AppBackgroundMode.custom && customBg != null);

    Widget thumb = activeBg == null
        ? ColoredBox(
            color: colors.ink.withValues(alpha: .07),
            child: Center(
              child: Icon(
                mode == AppBackgroundMode.cover
                    ? CupertinoIcons.music_albums
                    : CupertinoIcons.photo_on_rectangle,
                color: colors.muted,
                size: 19,
              ),
            ),
          )
        : Image(
            key: ValueKey(activeBg),
            image: mode == AppBackgroundMode.cover
                ? ResizeImage.resizeIfNeeded(144, null, activeBg)
                : activeBg,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => const Icon(CupertinoIcons.music_albums),
            filterQuality: FilterQuality.medium,
            excludeFromSemantics: true,
          );
    if (activeBg != null && previewBlur > .1) {
      thumb = ImageFiltered(
        imageFilter: ImageFilter.blur(
          sigmaX: previewBlur,
          sigmaY: previewBlur,
          tileMode: TileMode.clamp,
        ),
        child: thumb,
      );
    }

    final title = switch (mode) {
      AppBackgroundMode.none => '默认主题渐变',
      AppBackgroundMode.cover => '跟随当前歌曲封面',
      AppBackgroundMode.custom =>
        customBg == null ? '未选择自定义图片' : '自定义背景图',
    };
    final subtitle = switch (mode) {
      AppBackgroundMode.none => '柔和主题渐变，也可切换歌曲封面或本地图片',
      AppBackgroundMode.cover =>
        activeBg == null
            ? '播放歌曲后自动同步封面作为全局背景'
            : blur <= .1
            ? '原图清晰 · 切歌自动平滑过渡'
            : '模糊强度 ${blur.round()} · 切歌自动平滑过渡',
      AppBackgroundMode.custom =>
        customBg == null
            ? '选择本地图片作为全局背景'
            : blur <= .1
            ? '原图清晰 · 可在下方调节模糊'
            : '模糊强度 ${blur.round()} · 支持实时调节',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ModeSelector(
          AppBackgroundMode.values.map((item) => item.label).toList(),
          mode.index,
          (index) {
            final next = AppBackgroundMode.values[index];
            model.setAppBackgroundMode(next);
            if (next == AppBackgroundMode.custom &&
                model.appBackground == null &&
                !_busy) {
              unawaited(_edit());
            }
          },
          key: const ValueKey('app-background-mode'),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: colors.ink.withValues(alpha: .045),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: colors.high ? colors.ink : colors.rule,
              width: colors.high ? 1 : .8,
            ),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(width: 66, height: 42, child: thumb),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type(14, color: colors.ink, weight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type(12, color: colors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (mode == AppBackgroundMode.custom && customBg != null) ...[
                RoundTool(
                  key: const ValueKey('app-background-reset'),
                  label: '恢复默认背景',
                  icon: CupertinoIcons.arrow_counterclockwise,
                  iconSize: 16,
                  size: 34,
                  color: colors.ink,
                  onTap: _busy ? null : () => _edit(reset: true),
                ),
                const SizedBox(width: 6),
              ],
              if (mode != AppBackgroundMode.cover)
                ActionPill(
                  _busy ? '处理中' : (customBg == null ? '添加' : '替换'),
                  key: const ValueKey('app-background-pick'),
                  icon: customBg == null
                      ? CupertinoIcons.photo
                      : CupertinoIcons.arrow_2_circlepath,
                  onTap: _busy ? null : _edit,
                ),
            ],
          ),
        ),
        if (showBlurSlider) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Text('背景模糊程度', style: type(13, color: colors.muted)),
              const Spacer(),
              Text(
                blur <= .1 ? '清晰 (0)' : '${blur.round()}',
                key: const ValueKey('app-background-blur-value'),
                style: mono(13, color: colors.lyricInk),
              ),
            ],
          ),
          SizedBox(
            width: double.infinity,
            child: CupertinoSlider(
              key: const ValueKey('app-background-blur-slider'),
              value: blur,
              min: 0,
              max: 36,
              activeColor: colors.lyricInk,
              onChanged: (value) =>
                  model.setAppBackgroundBlur(value, persist: false),
              onChangeEnd: (value) =>
                  model.setAppBackgroundBlur(value, persist: true),
            ),
          ),
        ],
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(_error!, style: type(13, color: colors.error)),
          ),
      ],
    );
  }
}
