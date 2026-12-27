import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_selector/file_selector.dart';

import '../studio/still_artwork.dart';
import 'appearance.dart';
import 'design.dart';
import 'photo_picker.dart';

/// A slot is independent of the current track. Keep its decoded image through
/// lyric ticks and theme edits. Fall back to the song art if its file is lost.
class LyricArtwork extends StatefulWidget {
  const LyricArtwork({
    super.key,
    required this.slot,
    required this.fallback,
    this.syncedDefaultFallback,
    this.blurScale = 1.0,
  });
  final LyricArt? slot;
  final Widget fallback;
  final Widget? syncedDefaultFallback;
  final double blurScale;

  @override
  State<LyricArtwork> createState() => _LyricArtworkState();
}

class _LyricArtworkState extends State<LyricArtwork> {
  FileImage? requested, visible;
  bool initialized = false;
  bool syncingAppBackground = false;
  double syncBlur = 0.0;

  void updateImage() {
    final slot = widget.slot;
    final look = AppearanceScope.of(context);
    final syncing =
        slot != null &&
        look != null &&
        look.canSyncLyricWithAppBackground &&
        look.isLyricSyncingAppBackground(slot);
    syncingAppBackground = syncing;
    syncBlur = syncing && look.appBackgroundMode == AppBackgroundMode.custom
        ? (look.appBackgroundBlur * widget.blurScale).clamp(0.0, 36.0)
        : 0.0;
    final source = slot == null
        ? null
        : syncing
        ? (look.appBackgroundMode == AppBackgroundMode.custom
              ? look.appBackground
              : null)
        : look?.lyricArt(slot);
    // A new chat bubble should paint its cached avatar on frame one, without
    // mounting the default avatar for a frame or starting a fallback request.
    if (!initialized) {
      initialized = true;
      visible = requested = source;
      return;
    }
    if (identical(source, requested)) return;
    requested = source;
    if (source == null) {
      visible = null;
      return;
    }
    // Retain the old picture while the new one decodes, including when an
    // edited slot keeps its file name but has new pixels and a new identity.
    var failed = false;
    precacheImage(source, context, onError: (_, _) => failed = true).then((_) {
      if (mounted && identical(source, requested)) {
        setState(() => visible = failed ? null : source);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    updateImage();
  }

  @override
  void didUpdateWidget(LyricArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.slot != widget.slot ||
        oldWidget.blurScale != widget.blurScale) {
      updateImage();
    }
  }

  @override
  Widget build(BuildContext context) {
    final source = visible;
    final emptyFallback = syncingAppBackground
        ? (widget.syncedDefaultFallback ?? widget.fallback)
        : widget.fallback;
    Widget content;
    if (source == null) {
      content = emptyFallback;
    } else {
      content = Image(
        key: ObjectKey(source),
        image: source,
        fit: BoxFit.cover,
        filterQuality: widget.slot?.avatar == true
            ? FilterQuality.medium
            : FilterQuality.low,
        excludeFromSemantics: true,
        errorBuilder: (context, _, _) => emptyFallback,
      );
      if (syncBlur > .1) {
        content = RepaintBoundary(
          key: ValueKey((source, syncBlur.round())),
          child: ClipRect(
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(
                sigmaX: syncBlur,
                sigmaY: syncBlur,
                tileMode: TileMode.clamp,
              ),
              child: content,
            ),
          ),
        );
      }
    }
    return softSwap(
      context,
      millis: widget.slot?.avatar == true ? 160 : 330,
      expand: true,
      child: content,
    );
  }
}

/// Shared by the settings page and the live, per-scene theme inspector.
class StageOptions extends StatelessWidget {
  const StageOptions({super.key, required this.scene});
  final LyricScene scene;
  @override
  Widget build(BuildContext context) {
    final model = AppearanceScope.of(context);
    if (model == null) return const SizedBox.shrink();
    final c = palette(context);
    Widget toggle(
      String key,
      String title,
      bool enabled,
      VoidCallback change, {
      String prefix = 'orbit',
    }) => Expanded(
      child: SpringTap(
        key: ValueKey('$prefix-$key'),
        label: title,
        selected: enabled,
        onTap: change,
        hint: false,
        radius: 12,
        child: AnimatedContainer(
          height: 36,
          duration: motionTime(context, 185),
          curve: cleanEase,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            color: enabled ? c.accentWash : c.ink.withValues(alpha: .055),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.high && enabled ? c.ink : clear),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  enabled
                      ? CupertinoIcons.checkmark_circle_fill
                      : CupertinoIcons.circle,
                  size: 14,
                  color: enabled ? c.lyricInk : c.muted,
                ),
                const SizedBox(width: 5),
                Text(
                  title,
                  style: type(
                    13,
                    color: enabled ? c.lyricInk : c.muted,
                    weight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (scene == LyricScene.classic) {
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('唱片位置', style: type(13, color: c.muted)),
            const SizedBox(height: 7),
            ModeSelector(
              FullVinylStyle.values.map((style) => style.label).toList(),
              model.fullVinyl.index,
              (index) => model.setFullVinyl(FullVinylStyle.values[index]),
              key: const ValueKey('theme-vinyl'),
            ),
            const SizedBox(height: 12),
            _ClassicControls(
              model: model,
              tilt: toggle(
                'tilt',
                '3D倾斜',
                model.classicTilt,
                () => model.setClassicTilt(!model.classicTilt),
                prefix: 'classic',
              ),
              glow: toggle(
                'glow',
                '发光',
                model.classicGlow,
                () => model.setClassicGlow(!model.classicGlow),
                prefix: 'classic',
              ),
            ),
          ],
        ),
      );
    }
    if (scene == LyricScene.snow) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Row(
            children: [
              toggle(
                'blur',
                '旋转模糊',
                model.snowBlur,
                () => model.setSnowEffects(blur: !model.snowBlur),
                prefix: 'snow',
              ),
              const SizedBox(width: 8),
              toggle(
                'flakes',
                '飘雪',
                model.snowflakes,
                () => model.setSnowEffects(flakes: !model.snowflakes),
                prefix: 'snow',
              ),
            ],
          ),
        ),
      );
    }
    if (scene != LyricScene.orbit) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Row(
          children: [
            toggle(
              'glow',
              '发光',
              model.orbitGlow,
              () => model.setOrbitEffects(glow: !model.orbitGlow),
            ),
            const SizedBox(width: 6),
            toggle(
              'blur',
              '景深',
              model.orbitBlur,
              () => model.setOrbitEffects(blur: !model.orbitBlur),
            ),
            const SizedBox(width: 6),
            toggle(
              'echo',
              '叠字',
              model.orbitEcho,
              () => model.setOrbitEffects(echo: !model.orbitEcho),
            ),
            const SizedBox(width: 6),
            toggle(
              'sweep',
              '流光',
              model.orbitSweep,
              () => model.setOrbitEffects(sweep: !model.orbitSweep),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClassicControls extends StatefulWidget {
  const _ClassicControls({
    required this.model,
    required this.tilt,
    required this.glow,
  });

  final Appearance model;
  final Widget tilt, glow;

  @override
  State<_ClassicControls> createState() => _ClassicControlsState();
}

class _ClassicControlsState extends State<_ClassicControls> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) {
    final c = palette(context);
    final model = widget.model;
    final margin = model.classicMargin;
    return Column(
      children: [
        Row(
          children: [
            widget.tilt,
            const SizedBox(width: 6),
            widget.glow,
            const SizedBox(width: 6),
            Expanded(
              child: SpringTap(
                key: const ValueKey('classic-margin'),
                label: '歌词边距，向右移动 ${margin.round()}',
                selected: expanded,
                onTap: () => setState(() => expanded = !expanded),
                hint: false,
                radius: 12,
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: expanded
                        ? c.accentWash
                        : c.ink.withValues(alpha: .055),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          CupertinoIcons.slider_horizontal_3,
                          size: 14,
                          color: c.lyricInk,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '歌词边距',
                          style: type(
                            13,
                            color: c.lyricInk,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        AnimatedSize(
          duration: motionTime(context, 185),
          alignment: Alignment.topCenter,
          curve: cleanEase,
          onEnd: () {
            if (!expanded) return;
            Scrollable.ensureVisible(
              context,
              alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
              duration: motionTime(context, 150),
              curve: cleanEase,
            );
          },
          child: !expanded
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 68,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '向右 +${margin.round()}',
                            style: mono(12, color: c.muted),
                          ),
                        ),
                      ),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, box) {
                            // CupertinoSlider only hit-tests its thumb. Let a
                            // click anywhere on the rail set the value too.
                            void setAt(double dx, {bool persist = true}) {
                              if (box.maxWidth <= 0) return;
                              final t = (dx / box.maxWidth).clamp(0.0, 1.0);
                              final value =
                                  Directionality.of(context) ==
                                      TextDirection.rtl
                                  ? 1 - t
                                  : t;
                              model.setClassicMargin(
                                (value * Appearance.maxLyricMargin)
                                    .roundToDouble(),
                                persist: persist,
                              );
                            }

                            return GestureDetector(
                              key: const ValueKey('classic-margin-slider'),
                              behavior: HitTestBehavior.opaque,
                              onTapUp: (e) => setAt(e.localPosition.dx),
                              onHorizontalDragUpdate: (e) =>
                                  setAt(e.localPosition.dx, persist: false),
                              onHorizontalDragEnd: (_) =>
                                  model.setClassicMargin(model.classicMargin),
                              child: CupertinoSlider(
                                value: margin,
                                max: Appearance.maxLyricMargin,
                                activeColor: c.lyricInk,
                                onChanged: (v) => model.setClassicMargin(
                                  v.roundToDouble(),
                                  persist: false,
                                ),
                                onChangeEnd: (v) =>
                                    model.setClassicMargin(v.roundToDouble()),
                              ),
                            );
                          },
                        ),
                      ),
                      SpringTap(
                        key: const ValueKey('classic-margin-reset'),
                        label: '重置歌词边距',
                        onTap: () => model.setClassicMargin(0),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text('重置', style: type(12, color: c.lyricInk)),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class LyricArtworkEditor extends StatefulWidget {
  const LyricArtworkEditor({
    super.key,
    required this.scene,
    this.pick = pickPhoto,
  });
  final LyricScene scene;
  final Future<XFile?> Function() pick;

  @override
  State<LyricArtworkEditor> createState() => _LyricArtworkEditorState();
}

class _LyricArtworkEditorState extends State<LyricArtworkEditor> {
  LyricArt? busy;

  @override
  void didUpdateWidget(LyricArtworkEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.scene != oldWidget.scene) error = null;
  }

  String? error;

  Future<void> edit(LyricArt slot, {bool reset = false}) async {
    if (busy != null) return;
    final look = AppearanceScope.of(context)!;
    setState(() {
      busy = slot;
      error = null;
    });
    try {
      if (reset) {
        await look.resetLyricArt(slot);
      } else {
        final file = await widget.pick();
        if (file == null || !mounted) return;
        if (await file.length() > maxArtworkBytes) {
          throw const FormatException('请选择 20 MB 以内的图片');
        }
        final bytes = await file.readAsBytes();
        if (mounted) await look.importLyricArt(slot, bytes);
      }
    } catch (failure) {
      if (mounted) {
        error = failure is FormatException
            ? failure.message
            : reset
            ? '恢复默认失败，请重试'
            : '导入失败，请检查图片或本地存储空间';
      }
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  Widget tile(LyricArt slot, String label, {required bool wide}) {
    final colors = palette(context);
    final look = AppearanceScope.of(context)!;
    final syncing =
        look.canSyncLyricWithAppBackground &&
        look.isLyricSyncingAppBackground(slot);
    final custom = !syncing && look.lyricArt(slot) != null;
    final action = syncing ? '自定义' : (custom ? '替换' : '添加');
    final preview = ClipRRect(
      borderRadius: BorderRadius.circular(slot.avatar ? 40 : 10),
      child: SizedBox(
        width: slot.avatar ? 42 : 66,
        height: 42,
        child: LyricArtwork(
          slot: slot,
          blurScale: .22,
          syncedDefaultFallback: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  colors.accent.withValues(alpha: colors.dark ? .46 : .28),
                  colors.paper,
                ],
              ),
            ),
          ),
          fallback: ColoredBox(
            color: colors.ink.withValues(alpha: .07),
            child: Center(
              child: Icon(
                slot.avatar
                    ? CupertinoIcons.person_badge_plus
                    : CupertinoIcons.photo_on_rectangle,
                color: colors.muted,
                size: 19,
              ),
            ),
          ),
        ),
      ),
    );
    final reset = RoundTool(
      key: ValueKey('lyric-artwork-reset-${slot.name}'),
      label: '恢复默认${slot.label}',
      icon: CupertinoIcons.arrow_counterclockwise,
      iconSize: wide ? 17 : 14,
      size: wide ? 36 : 29,
      fill: wide ? null : colors.surface,
      color: colors.ink,
      onTap: busy == null ? () => edit(slot, reset: true) : null,
    );
    final name = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: type(wide ? 14 : 13, color: colors.ink, weight: FontWeight.w600),
    );
    final pick = SpringTap(
      key: ValueKey('lyric-artwork-pick-${slot.name}'),
      label: '$action${slot.label}',
      onTap: busy == null ? () => edit(slot) : null,
      radius: 14,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
        child: wide
            ? Row(
                children: [
                  preview,
                  const SizedBox(width: 12),
                  Expanded(child: name),
                  if (busy == slot)
                    const CupertinoActivityIndicator()
                  else
                    Text(
                      action,
                      style: type(
                        13,
                        color: colors.lyricInk,
                        weight: FontWeight.w600,
                      ),
                    ),
                  const SizedBox(width: 6),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 42,
                    child: Center(
                      child: busy == slot
                          ? const CupertinoActivityIndicator()
                          : preview,
                    ),
                  ),
                  const SizedBox(height: 6),
                  name,
                ],
              ),
      ),
    );
    if (wide) {
      return Row(
        children: [
          Expanded(child: pick),
          if (custom) reset,
        ],
      );
    }
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        pick,
        if (custom) Positioned(top: 24, right: 0, child: reset),
      ],
    );
  }

  Widget _orbitBlurControl(Appearance look) {
    final c = palette(context);
    return ValueListenableBuilder<double>(
      valueListenable: look.orbitBackgroundBlur,
      builder: (context, value, _) => Padding(
        padding: const EdgeInsets.only(left: 4, top: 4, right: 4),
        child: Row(
          children: [
            Text(
              '模糊度',
              style: type(13, color: c.ink, weight: FontWeight.w600),
            ),
            Expanded(
              child: Semantics(
                label: '星轨背景模糊度',
                child: CupertinoSlider(
                  key: const ValueKey('orbit-background-blur-slider'),
                  value: value,
                  max: Appearance.maxOrbitBackgroundBlur,
                  divisions: Appearance.maxOrbitBackgroundBlur.toInt(),
                  activeColor: c.lyricInk,
                  onChanged: (v) =>
                      look.setOrbitBackgroundBlur(v, persist: false),
                  onChangeEnd: (v) => look.setOrbitBackgroundBlur(v),
                ),
              ),
            ),
            SizedBox(
              width: 27,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  value.round().toString(),
                  key: const ValueKey('orbit-background-blur-value'),
                  style: type(13, weight: FontWeight.w600, color: c.muted),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _syncAppBackgroundToggle(LyricArt slot, Appearance look) {
    final colors = palette(context);
    final enabled = look.isLyricSyncingAppBackground(slot);
    final sourceNote =
        look.appBackgroundMode == AppBackgroundMode.custom &&
            look.appBackground != null
        ? '跟随自定义背景'
        : '跟随默认主题渐变';
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: SpringTap(
        key: ValueKey('lyric-sync-app-bg-${slot.name}'),
        label: '同步软件背景',
        selected: enabled,
        onTap: busy == null
            ? () => look.setLyricSyncAppBackground(slot, !enabled)
            : null,
        hint: false,
        radius: 12,
        child: AnimatedContainer(
          height: 38,
          duration: motionTime(context, 185),
          curve: cleanEase,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: enabled
                ? colors.accentWash
                : colors.ink.withValues(alpha: .055),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colors.high && enabled ? colors.ink : clear,
            ),
          ),
          child: Row(
            children: [
              Icon(
                enabled
                    ? CupertinoIcons.checkmark_circle_fill
                    : CupertinoIcons.circle,
                size: 15,
                color: enabled ? colors.lyricInk : colors.muted,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  '同步软件背景',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type(
                    13,
                    color: enabled ? colors.lyricInk : colors.ink,
                    weight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                sourceNote,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: type(
                  11.5,
                  color: enabled ? colors.lyricInk : colors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final image = widget.scene.background;
    final look = AppearanceScope.of(context);
    if (look == null) return const SizedBox.shrink();
    return softSwap(
      context,
      alignment: Alignment.topCenter,
      sizeAxis: Axis.vertical,
      millis: 230,
      child: image == null
          ? const SizedBox.shrink()
          : Column(
              key: ValueKey('artwork-${widget.scene.name}'),
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 1,
                  margin: const EdgeInsets.only(top: 14, bottom: 10),
                  color: colors.rule,
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 380),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (image == LyricArt.orbitBackground)
                          tile(image, image.label, wide: true)
                        else
                          Row(
                            children: [
                              Expanded(child: tile(image, '背景', wide: false)),
                              Expanded(
                                child: tile(
                                  LyricArt.leftAvatar,
                                  '左侧头像',
                                  wide: false,
                                ),
                              ),
                              Expanded(
                                child: tile(
                                  LyricArt.rightAvatar,
                                  '右侧头像',
                                  wide: false,
                                ),
                              ),
                            ],
                          ),
                        if (image == LyricArt.orbitBackground &&
                            !(look.canSyncLyricWithAppBackground &&
                                look.orbitSyncAppBackground))
                          _orbitBlurControl(look),
                        if (look.canSyncLyricWithAppBackground)
                          _syncAppBackgroundToggle(image, look),
                      ],
                    ),
                  ),
                ),
                if (error case final message?)
                  Semantics(
                    liveRegion: true,
                    child: Text(message, style: type(12, color: colors.error)),
                  ),
              ],
            ),
    );
  }
}
