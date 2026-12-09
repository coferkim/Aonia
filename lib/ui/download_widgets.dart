import 'package:cupertino_ui/cupertino_ui.dart';

import '../studio/controller.dart';
import '../studio/song_download.dart';
import '../studio/stream_options.dart';
import 'design.dart';
import 'frosted.dart';
import 'glass_popover.dart';

Future<String?> pickDownloadQuality(
  BuildContext context,
  StudioController studio,
  Rect anchor, {
  int? count,
}) {
  final preferred = studio.preferredDownloadQuality;
  final title = count != null && count > 1
      ? '选择下载音质 · 共 $count 首'
      : '选择下载音质';
  return glassPopover<String>(
    context,
    anchor,
    title: title,
    width: 248,
    maxHeight: 420,
    compact: true,
    builder: (context) => Column(
      children: [
        for (final entry in downloadQualities.entries)
          MenuLine(
            entry.value,
            CupertinoIcons.arrow_down_circle,
            () => Navigator.pop(context, entry.key),
            key: ValueKey('download-quality-${entry.key}'),
            selected: preferred == entry.key,
            trailing: qualityEntitlements[entry.key],
            compact: true,
          ),
      ],
    ),
  );
}

class DownloadProgressBanner extends StatelessWidget {
  const DownloadProgressBanner({super.key, required this.studio});
  final StudioController studio;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return ValueListenableBuilder<SongDownloadProgress?>(
      valueListenable: studio.downloadProgress,
      builder: (context, progress, _) {
        return reveal(
          context,
          progress == null
              ? null
              : Padding(
                  key: const ValueKey('download-progress-banner'),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 360),
                      child: FrostedSurface(
                        radius: BorderRadius.circular(20),
                        strength: .88,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    switch (progress.phase) {
                                      DownloadPhase.completed =>
                                        CupertinoIcons.checkmark_circle_fill,
                                      DownloadPhase.failed ||
                                      DownloadPhase.cancelled =>
                                        CupertinoIcons
                                            .exclamationmark_circle_fill,
                                      _ => CupertinoIcons.arrow_down_circle_fill,
                                    },
                                    size: 17,
                                    color: switch (progress.phase) {
                                      DownloadPhase.failed => colors.error,
                                      DownloadPhase.cancelled => colors.muted,
                                      _ => colors.accent,
                                    },
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      progress.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: type(
                                        13.5,
                                        weight: FontWeight.w600,
                                        color: colors.ink,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.accentWash,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      _qualityBadge(progress),
                                      style: mono(10.5, color: colors.accent),
                                    ),
                                  ),
                                  if (progress.batchIndex != null &&
                                      progress.batchTotal != null &&
                                      progress.batchTotal! > 1) ...[
                                    const SizedBox(width: 5),
                                    Text(
                                      '${progress.batchIndex}/${progress.batchTotal}',
                                      style: mono(11, color: colors.muted),
                                    ),
                                  ],
                                  if (progress.fraction case final f?) ...[
                                    const SizedBox(width: 6),
                                    Text(
                                      '${(f * 100).round()}%',
                                      key: const ValueKey(
                                        'download-progress-percent',
                                      ),
                                      style: mono(
                                        11.5,
                                        color: colors.ink,
                                      ),
                                    ),
                                  ],
                                  if (progress.active) ...[
                                    const SizedBox(width: 2),
                                    RoundTool(
                                      key: const ValueKey('download-cancel'),
                                      label: '取消下载',
                                      icon: CupertinoIcons.xmark,
                                      size: 26,
                                      iconSize: 13,
                                      color: colors.muted,
                                      onTap: studio.cancelActiveDownload,
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 8),
                              _ProgressTrack(
                                fraction: progress.fraction,
                                color: switch (progress.phase) {
                                  DownloadPhase.failed => colors.error,
                                  DownloadPhase.cancelled => colors.muted,
                                  _ => colors.accent,
                                },
                                trackColor: colors.rule.withValues(alpha: .42),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                _detailLabel(progress),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: mono(11, color: colors.muted),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }

  String _qualityBadge(SongDownloadProgress progress) {
    final label = qualityLabel(progress.quality);
    final ext = progress.format?.toUpperCase();
    return ext != null && ext.isNotEmpty ? '$label · $ext' : label;
  }

  String _detailLabel(SongDownloadProgress progress) {
    if (progress.detail case final text? when text.isNotEmpty) return text;
    if (progress.phase == DownloadPhase.preparing) {
      return '正在准备下载…';
    }
    final total = progress.totalBytes;
    if (total != null && total > 0) {
      return '${formatDownloadBytes(progress.receivedBytes)} / ${formatDownloadBytes(total)}';
    }
    if (progress.receivedBytes > 0) {
      return '已下载 ${formatDownloadBytes(progress.receivedBytes)}';
    }
    return '正在连接下载服务器…';
  }
}

class _ProgressTrack extends StatefulWidget {
  const _ProgressTrack({
    required this.fraction,
    required this.color,
    required this.trackColor,
  });
  final double? fraction;
  final Color color;
  final Color trackColor;

  @override
  State<_ProgressTrack> createState() => _ProgressTrackState();
}

class _ProgressTrackState extends State<_ProgressTrack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void initState() {
    super.initState();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(_ProgressTrack oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  void _syncAnimation() {
    if (widget.fraction == null) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      if (_controller.isAnimating) _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(2.5),
      child: SizedBox(
        height: 4.5,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: widget.trackColor),
            if (widget.fraction case final f?)
              Align(
                alignment: Alignment.centerLeft,
                child: AnimatedFractionallySizedBox(
                  duration: quiet(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 90),
                  widthFactor: f.clamp(0.0, 1.0),
                  heightFactor: 1,
                  child: ColoredBox(color: widget.color),
                ),
              )
            else if (quiet(context))
              Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: 0.35,
                  heightFactor: 1,
                  child: ColoredBox(color: widget.color.withValues(alpha: .7)),
                ),
              )
            else
              AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  final t = _controller.value;
                  return Align(
                    alignment: Alignment(-1.4 + 2.8 * t, 0),
                    child: FractionallySizedBox(
                      widthFactor: 0.32,
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: widget.color,
                          borderRadius: BorderRadius.circular(2.5),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
