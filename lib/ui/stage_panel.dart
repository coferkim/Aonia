part of 'full_player.dart';

class _ThemePanel extends StatelessWidget {
  static const double width = 352;
  const _ThemePanel({
    super.key,
    required this.studio,
    required this.timing,
    required this.onTiming,
    required this.onNudge,
    required this.track,
    required this.scene,
    required this.tone,
    required this.onScene,
    required this.onTone,
    required this.onClose,
  });
  final StudioController studio;
  final bool timing;
  final VoidCallback onTiming;
  final ValueChanged<int> onNudge;
  final StudioTrack track;
  final LyricScene scene;
  final Brightness? tone;
  final ValueChanged<LyricScene> onScene;
  final ValueChanged<Brightness?> onTone;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = palette(context);
    final size = MediaQuery.sizeOf(context);
    final inset = size.width < 390 ? 10.0 : 20.0;
    // Keep the four targets stationary when scene-specific tools unfold.
    final top = math.max(inset, (size.height - 520) * .5);
    Widget card(LyricScene mode) => Expanded(
      child: _SceneCard(
        mode: mode,
        selected: mode == scene,
        onTap: () => onScene(mode),
        cover: mode == LyricScene.classic
            ? RecordArt(
                track,
                backend: studio.backend,
                online: true,
                size: 54,
                radius: 8,
              )
            : null,
      ),
    );
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onClose,
            child: const ColoredBox(color: Color(0x18070b18)),
          ),
        ),
        SafeArea(
          child: Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: EdgeInsets.fromLTRB(inset, top, inset, inset),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: width),
                child: AnimatedContainer(
                  duration: motionTime(context, 220),
                  curve: cleanEase,
                  decoration: BoxDecoration(
                    color: c.surface.withValues(alpha: c.high ? 1 : .985),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: c.high
                          ? c.line
                          : white.withValues(alpha: c.dark ? .1 : .85),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xff0b1022)
                            .withValues(alpha: c.dark ? .32 : .14),
                        blurRadius: 36,
                        offset: const Offset(0, 13),
                      ),
                    ],
                  ),
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      size.width < 365 ? 14 : 18,
                      12,
                      size.width < 365 ? 14 : 18,
                      16,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                timing ? '歌词校准' : '歌词主题',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: type(
                                  19,
                                  color: c.ink,
                                  weight: FontWeight.w700,
                                ),
                              ),
                            ),
                            SpringTap(
                              key: const ValueKey('theme-timing'),
                              label: timing ? '返回主题' : '歌词校准',
                              onTap: onTiming,
                              hint: false,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      timing
                                          ? CupertinoIcons.chevron_left
                                          : CupertinoIcons.clock,
                                      size: 16,
                                      color: c.ink,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      timing ? '主题' : '校准',
                                      style: type(
                                        13,
                                        weight: FontWeight.w600,
                                        color: c.ink,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 5),
                            RoundTool(
                              key: const ValueKey('theme-close'),
                              label: '关闭主题',
                              icon: CupertinoIcons.xmark,
                              size: 36,
                              iconSize: 15,
                              fill: c.ink.withValues(alpha: .06),
                              onTap: onClose,
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        AnimatedSize(
                          duration: motionTime(context, 245),
                          alignment: Alignment.topCenter,
                          curve: cleanEase,
                          child: softSwap(
                            context,
                            alignment: Alignment.topCenter,
                            millis: 160,
                            child: timing
                                ? _LyricTiming(
                                    track: track,
                                    offset: studio.lyricOffsetMs,
                                    onNudge: onNudge,
                                  )
                                : Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      _ToneStrip(tone: tone, onTone: onTone),
                                      const SizedBox(height: 16),
                                      Row(
                                        children: [
                                          card(LyricScene.classic),
                                          const SizedBox(width: 12),
                                          card(LyricScene.focus),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          card(LyricScene.orbit),
                                          const SizedBox(width: 12),
                                          card(LyricScene.chat),
                                        ],
                                      ),
                                      StageOptions(scene: scene),
                                      LyricArtworkEditor(scene: scene),
                                    ],
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _LyricTiming extends StatelessWidget {
  const _LyricTiming({
    required this.track,
    required this.offset,
    required this.onNudge,
  });
  final StudioTrack track;
  final int offset;
  final ValueChanged<int> onNudge;

  @override
  Widget build(BuildContext context) {
    final c = palette(context);
    final desktop =
        defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS;
    final label = offset == 0
        ? '0.0 秒'
        : '${offset > 0 ? "提前" : "延后"} ${(offset.abs() / 1000).toStringAsFixed(1)} 秒';
    Widget step(bool earlier) {
      final delta = earlier ? 100 : -100;
      final enabled = (offset + delta).abs() <= 15000;
      final title = earlier ? '提前 0.1 秒' : '延后 0.1 秒';
      return Expanded(
        child: SpringTap(
          key: ValueKey(earlier ? 'timing-advance' : 'timing-delay'),
          label: title,
          hint: false,
          radius: 14,
          onTap: enabled ? () => onNudge(delta) : null,
          child: Container(
            alignment: Alignment.center,
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: c.ink.withValues(alpha: .065),
              borderRadius: BorderRadius.circular(14),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    earlier ? CupertinoIcons.plus : CupertinoIcons.minus,
                    size: 15,
                    color: enabled ? c.ink : c.muted,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    title,
                    style: type(
                      14,
                      weight: FontWeight.w600,
                      color: enabled ? c.ink : c.muted,
                    ),
                  ),
                  if (desktop) ...[
                    const SizedBox(width: 9),
                    Text(earlier ? ']' : '[', style: mono(12, color: c.muted)),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '仅应用于《${track.title}》',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: type(13, color: c.muted),
        ),
        const SizedBox(height: 18),
        Semantics(
          liveRegion: true,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: type(29, weight: FontWeight.w700, color: c.ink),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TweenAnimationBuilder<double>(
          duration: motionTime(context, 180),
          curve: cleanEase,
          tween: Tween(end: offset / 100),
          builder: (_, position, _) => CustomPaint(
            size: const Size(double.infinity, 32),
            painter: _TimingRuler(position, c.muted, c.lyricInk),
          ),
        ),
        const SizedBox(height: 18),
        Row(children: [step(false), const SizedBox(width: 10), step(true)]),
        const SizedBox(height: 8),
        SpringTap(
          key: const ValueKey('timing-reset'),
          label: '恢复原始时间',
          hint: false,
          onTap: offset == 0 ? null : () => onNudge(-offset),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
            child: Text(
              '恢复原始时间',
              style: type(13, color: offset == 0 ? c.muted : c.lyricInk),
            ),
          ),
        ),
      ],
    );
  }
}

class _TimingRuler extends CustomPainter {
  const _TimingRuler(this.position, this.ink, this.accent);
  final double position;
  final Color ink, accent;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.5;
    for (var i = position.floor() - 17; i <= position.ceil() + 17; i++) {
      if (i.abs() > 150) continue;
      final dx = (i - position) * size.width / 32;
      final alpha = (1 - dx.abs() / center.dx).clamp(0.0, 1.0);
      paint.color = ink.withValues(alpha: alpha * .75);
      final height = i % 5 == 0 ? 9.0 : 4.5;
      canvas.drawLine(
        center.translate(dx, -height),
        center.translate(dx, height),
        paint,
      );
    }
    canvas.drawLine(
      center.translate(0, -14),
      center.translate(0, 14),
      paint
        ..color = accent
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_TimingRuler old) =>
      old.position != position || old.ink != ink || old.accent != accent;
}

class _ToneStrip extends StatelessWidget {
  const _ToneStrip({required this.tone, required this.onTone});
  final Brightness? tone;
  final ValueChanged<Brightness?> onTone;

  @override
  Widget build(BuildContext context) {
    final c = palette(context);
    const options = [
      (null, '自动', CupertinoIcons.circle_lefthalf_fill),
      (Brightness.light, '浅色', CupertinoIcons.sun_max_fill),
      (Brightness.dark, '深色', CupertinoIcons.moon_fill),
    ];
    final index = options.indexWhere((option) => option.$1 == tone);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        color: c.ink.withValues(alpha: .06),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              duration: motionTime(context, 300),
              curve: cleanEase,
              alignment: Alignment(index - 1.0, 0),
              child: FractionallySizedBox(
                widthFactor: 1 / options.length,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: c.dark ? c.line : c.surface,
                    border: Border.all(color: c.high ? c.ink : c.rule),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x13040a14),
                        blurRadius: 6,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final (style, title, icon) in options)
                Expanded(
                  child: SpringTap(
                    key: ValueKey('tone-${style?.name ?? "auto"}'),
                    label: title,
                    selected: tone == style,
                    hint: false,
                    radius: 12,
                    onTap: () => onTone(style),
                    child: SizedBox(
                      height: 36,
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AnimatedRotation(
                                turns: style == tone ? 0 : -.07,
                                duration: motionTime(context, 290),
                                curve: cleanEase,
                                child: Icon(
                                  icon,
                                  size: 15,
                                  color: style == tone ? c.ink : c.muted,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                title,
                                style: type(
                                  13,
                                  color: style == tone ? c.ink : c.muted,
                                  weight: style == tone
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SceneCard extends StatefulWidget {
  const _SceneCard({
    required this.mode,
    required this.selected,
    required this.onTap,
    this.cover,
  });
  final LyricScene mode;
  final bool selected;
  final VoidCallback onTap;
  final Widget? cover;

  @override
  State<_SceneCard> createState() => _SceneCardState();
}

class _SceneCardState extends State<_SceneCard> {
  bool hover = false;
  @override
  Widget build(BuildContext context) {
    final c = palette(context);
    final mode = widget.mode, selected = widget.selected;
    final accent = c.lyricInk;
    final active = hover && !quiet(context);
    return MouseRegion(
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      child: SpringTap(
        key: ValueKey('theme-${mode.name}'),
        label: mode.label,
        selected: selected,
        hint: false,
        hoverTint: false,
        radius: 17,
        onTap: widget.onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: motionTime(context, 215),
              curve: cleanEase,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(17),
                border: Border.all(
                  color: selected
                      ? accent
                      : active
                      ? c.ink.withValues(alpha: .23)
                      : clear,
                  width: 2,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: AspectRatio(
                  aspectRatio: 160 / 94,
                  child: RepaintBoundary(
                    child: FittedBox(
                      child: SizedBox(
                        width: 160,
                        height: 94,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(
                            end: active
                                ? 1
                                : selected
                                ? .38
                                : 0,
                          ),
                          duration: motionTime(context, active ? 465 : 385),
                          curve: cleanEase,
                          child: _PreviewBackdrop(mode: mode),
                          builder: (context, phase, backdrop) => Stack(
                            fit: StackFit.expand,
                            children: [
                              Transform.scale(
                                scale: 1 + .065 * phase,
                                child: backdrop,
                              ),
                              CustomPaint(
                                painter: _SceneTypography(mode, phase),
                              ),
                              if (widget.cover != null)
                                Positioned(
                                  left: 13,
                                  top: 20 - phase * 2,
                                  child: Transform.rotate(
                                    angle: -.035 * phase,
                                    child: widget.cover,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 3, 6, 1),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      mode.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type(
                        14,
                        color: selected ? accent : c.ink,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                  AnimatedScale(
                    duration: motionTime(context, 280),
                    curve: Curves.easeOutBack,
                    scale: selected ? 1 : 0,
                    child: Icon(
                      CupertinoIcons.checkmark_circle_fill,
                      size: 17,
                      color: accent,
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

class _PreviewBackdrop extends StatelessWidget {
  const _PreviewBackdrop({required this.mode});
  final LyricScene mode;

  @override
  Widget build(BuildContext context) {
    final colors = switch (mode) {
      LyricScene.classic => const [Color(0xff354b63), Color(0xff182537)],
      LyricScene.focus => const [Color(0xfff6e7d8), Color(0xffe8b5aa)],
      LyricScene.orbit => const [Color(0xff1b1c40), Color(0xff8068b5)],
      LyricScene.chat => const [Color(0xffcceee4), Color(0xff8ab8c1)],
    };
    final base = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
    );
    final slot = mode.background;
    if (slot == null) return base;
    return Stack(
      fit: StackFit.expand,
      children: [
        LyricArtwork(
          slot: slot,
          blurScale: .22,
          syncedDefaultFallback: base,
          fallback: base,
        ),
        ColoredBox(
          color: colors.first.withValues(
            alpha: mode == LyricScene.orbit ? .49 : .27,
          ),
        ),
      ],
    );
  }
}

/// Four small stage compositions in a fixed 160 × 94 view box. They react to
/// hover or selection without running a second playback loop per thumbnail.
class _SceneTypography extends CustomPainter {
  const _SceneTypography(this.mode, this.phase);
  final LyricScene mode;
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    void words(
      String text,
      double x,
      double y,
      double size,
      Color color, {
      bool serif = false,
    }) {
      final style = type(size, color: color, weight: FontWeight.w700).copyWith(
        fontFamily: serif ? 'SimSun' : systemFace,
        fontFamilyFallback: [systemFace, ...systemFallback],
      );
      final copy = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      copy.paint(canvas, Offset(x - copy.width / 2, y - copy.height / 2));
      copy.dispose();
    }

    final paint = Paint();
    switch (mode) {
      case LyricScene.classic:
        final lengths = [41.0, 54.0, 64.0, 48.0, 36.0];
        for (final (line, width) in lengths.indexed) {
          final y = 47 + 13.0 * (line - 2) - phase * 5;
          final strength = 1 - ((line - 2) - phase * .45).abs().clamp(0.0, 1.0);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(81, y - 2, width, 3 + strength * 2),
              const Radius.circular(4),
            ),
            paint..color = white.withValues(alpha: .32 + .66 * strength),
          );
        }
        break;
      case LyricScene.focus:
        final center = Offset(80, 38 - 3 * phase);
        canvas.drawCircle(
          center,
          36 + phase * 4,
          paint..color = white.withValues(alpha: .16),
        );
        canvas.drawCircle(
          center,
          26 + phase * 5,
          paint..color = white.withValues(alpha: .28),
        );
        words('听见微风', 80, center.dy, 18.5, const Color(0xff77423c));
        canvas.save();
        canvas.clipRect(Rect.fromLTWH(37, 0, 30 + phase * 56, 94));
        words('听见微风', 80, center.dy, 18.5, const Color(0xffbc4945));
        canvas.restore();
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(80, 54 - 2 * phase),
              width: 26 + 10 * phase,
              height: 1.4,
            ),
            const Radius.circular(2),
          ),
          paint..color = const Color(0xffbc4945).withValues(alpha: .42),
        );
        words(
          '掠过远方海面',
          80,
          68 - 2 * phase,
          11,
          const Color(0xff77423c).withValues(alpha: .54),
        );
        break;
      case LyricScene.orbit:
        for (int i = 0; i < 58; i++) {
          final x = (i * 61.83 + phase * i * .24) % 160;
          final y = (i * i * 3.75 + i * 8.42 + phase * i * .08) % 94;
          canvas.drawCircle(
            Offset(x, y),
            i % 7 == 0 ? 1 : .55,
            paint..color = white.withValues(alpha: .35 + .12 * (i % 5)),
          );
        }
        canvas.save();
        canvas.translate(80, 46 - 2 * phase);
        canvas.rotate(-.26 + phase * .08);
        canvas.drawOval(
          const Rect.fromLTWH(-99, -29, 198, 58),
          paint
            ..color = white.withValues(alpha: .47)
            ..style = PaintingStyle.stroke
            ..strokeWidth = .7,
        );
        canvas.drawCircle(
          const Offset(43, 26),
          2.5,
          paint
            ..color = white
            ..style = PaintingStyle.fill,
        );
        canvas.scale(.97 + .13 * phase);
        words('漫游星河', 0, 0, 20, white, serif: true);
        canvas.restore();
        break;
      case LyricScene.chat:
        for (final right in [false, true]) {
          final x = right ? 93.0 - 7 * phase : 66.0 + 2 * phase;
          final y = right ? 63.0 - 5 * phase : 31.0 - 2 * phase;
          final ink = right ? white : const Color(0xff284353);
          final fill = right ? const Color(0xff265f69) : white;
          final side = right ? 1.0 : -1.0;
          final shift = Offset(x + 45 * side, y);
          canvas.drawCircle(
            shift,
            9.5,
            paint
              ..color = right
                  ? const Color(0xff397885)
                  : const Color(0xffefb884),
          );
          canvas.drawCircle(
            shift.translate(-2, -2),
            4,
            paint..color = white.withValues(alpha: .52),
          );
          canvas.drawRRect(
            RRect.fromRectAndCorners(
              Rect.fromCenter(center: Offset(x, y), width: 63, height: 24),
              topLeft: Radius.circular(right ? 12 : 4),
              topRight: Radius.circular(right ? 4 : 12),
              bottomLeft: const Radius.circular(12),
              bottomRight: const Radius.circular(12),
            ),
            paint..color = fill,
          );
          words(right ? '我在这里' : '你听见吗', x, y, 10.5, ink);
        }
        break;
    }
  }

  @override
  bool shouldRepaint(_SceneTypography oldDelegate) =>
      oldDelegate.mode != mode || oldDelegate.phase != phase;
}
