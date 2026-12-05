import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_selector/file_selector.dart';

import '../studio/controller.dart';
import 'appearance.dart';
import 'cache_settings.dart';
import 'design.dart';
import 'feature_account.dart';
import 'feature_center.dart' show FeatureCenter;
import 'feature_layout.dart';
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
                ],
              ),
            ),
            if (studio?.mediaCache case final cache?)
              _SettingsSection('自动缓存', child: CacheSettings(cache)),
            _SettingsSection(
              '全屏黑胶',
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
                child: StudioRow(
                  title: '账号管理',
                  leading: Icon(
                    CupertinoIcons.person_crop_circle,
                    color: palette(context).muted,
                  ),
                  onTap: () async {
                    try {
                      final user = await controller.viewer;
                      if (!context.mounted) return;
                      await Navigator.push(
                        context,
                        featureRoute(
                          context,
                          QrAccountPage(
                            call: controller.backend.runFeature,
                            signedIn: user != null,
                            onAccountChanged: controller.refreshAccount,
                          ),
                        ),
                      );
                    } catch (_) {
                      controller.notifyUser('无法获取账号状态');
                    }
                  },
                ),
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

class _TintSwatch extends StatelessWidget {
  const _TintSwatch(this.model, this.tint);
  final Appearance model;
  final StudioTint tint;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final selected = model.rgb == null && model.tint == tint;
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
                  color: colors.dark ? tint.dark : tint.light,
                  shape: BoxShape.circle,
                ),
                child: SizedBox.square(
                  dimension: 32,
                  child: AnimatedOpacity(
                    duration: motionTime(context, 160),
                    opacity: selected ? 1 : 0,
                    child: Icon(
                      CupertinoIcons.checkmark,
                      size: 15,
                      color: colors.paper,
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
