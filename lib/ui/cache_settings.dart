import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../features/service.dart';
import '../studio/media_cache.dart';
import 'design.dart';
import 'feature_layout.dart';
import 'glass_popover.dart';
import 'social_widgets.dart';

class CacheSettings extends StatefulWidget {
  const CacheSettings(this.cache, {super.key});
  final MediaCache cache;

  @override
  State<CacheSettings> createState() => _CacheSettingsState();
}

class _CacheSettingsState extends State<CacheSettings> {
  late Future<int> usage;
  late StreamSubscription<void> _changes;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    _watchCache();
  }

  @override
  void didUpdateWidget(CacheSettings oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cache != widget.cache) {
      unawaited(_changes.cancel());
      _watchCache();
    }
  }

  void _watchCache() {
    usage = widget.cache.size();
    _changes = widget.cache.changes.listen((_) {
      if (!mounted) return;
      final nextUsage = widget.cache.size();
      setState(() {
        usage = nextUsage;
      });
    });
  }

  @override
  void dispose() {
    unawaited(_changes.cancel());
    super.dispose();
  }

  Future<void> update(Future<void> Function() work) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await work();
    } catch (failure) {
      if (mounted) {
        error = failure is FeatureFailure ? failure.message : '未能更新歌曲缓存';
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          usage = widget.cache.size();
        });
      }
    }
  }

  String limitLabel(int value) => value >= 1024 * MediaCache.mib
      ? '${value ~/ (1024 * MediaCache.mib)} GB'
      : '${value ~/ MediaCache.mib} MB';

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FutureBuilder<int>(
        future: usage,
        builder: (context, result) {
          final bytes = result.data;
          return StudioRow(
            leading: Icon(
              CupertinoIcons.archivebox,
              color: palette(context).muted,
            ),
            title: '已占用空间',
            detail: bytes == null
                ? (result.hasError ? '无法读取' : '正在读取…')
                : bytes >= 1024 * MediaCache.mib
                ? '${(bytes / (1024 * MediaCache.mib)).toStringAsFixed(2)} GB'
                : '${(bytes / MediaCache.mib).toStringAsFixed(bytes == 0 ? 0 : 1)} MB',
          );
        },
      ),
      Builder(
        builder: (button) => StudioRow(
          key: const ValueKey('cache-limit'),
          title: '缓存大小上限',
          detail: limitLabel(widget.cache.limit),
          leading: Icon(
            CupertinoIcons.slider_horizontal_3,
            color: palette(context).muted,
          ),
          onTap: busy
              ? null
              : () async {
                  final bytes = await glassPopover<int>(
                    button,
                    anchorRect(button),
                    title: '缓存大小上限',
                    builder: (context) => Column(
                      children: [
                        for (final value in MediaCache.limits)
                          MenuLine(
                            limitLabel(value),
                            CupertinoIcons.archivebox,
                            () => Navigator.pop(context, value),
                            selected: value == widget.cache.limit,
                          ),
                      ],
                    ),
                  );
                  if (mounted && bytes != null) {
                    await update(() => widget.cache.setLimit(bytes));
                  }
                },
        ),
      ),
      StudioRow(
        key: const ValueKey('cache-clear'),
        title: '清理缓存',
        leading: Icon(CupertinoIcons.trash, color: palette(context).muted),
        onTap: busy
            ? null
            : () async {
                final confirmed = await confirmFeature(
                  context,
                  '清理歌曲缓存',
                  detail: '不会删除手动下载的歌曲或播放记录。',
                  submit: '清理缓存',
                );
                if (mounted && confirmed) {
                  await update(widget.cache.clear);
                }
              },
      ),
      if (error != null) SocialNotice(error!),
    ],
  );
}
