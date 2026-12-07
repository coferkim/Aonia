import 'dart:async';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../features/mv.dart';
import '../features/service.dart';
import '../studio/controller.dart';
import '../studio/track.dart';
import 'design.dart';
import 'liquid_surface.dart';
import 'social_widgets.dart';

const mvPlayerChannel = MethodChannel('aonia/mv-player');

typedef MvOpenOverride = Future<void> Function(
  BuildContext context,
  StudioController studio,
  StudioTrack track,
);

@visibleForTesting
MvOpenOverride? debugMvOpenOverride;

String _hexColor(Color color) {
  final argb = color.toARGB32();
  final rgb = argb & 0x00ffffff;
  return '#${rgb.toRadixString(16).padLeft(6, '0')}';
}

class _MvBridge {
  static bool _installed = false;
  static int _serial = 0;
  static StudioController? _studio;
  static StudioTrack? _track;
  static SongMv? _loaded;
  static String _accentHex = '#e11d48';
  static bool _dark = true;

  static void ensureInstalled() {
    if (_installed) return;
    _installed = true;
    mvPlayerChannel.setMethodCallHandler((call) async {
      final studio = _studio;
      final track = _track;
      if (studio == null || track == null) return;
      final args = call.arguments is Map ? call.arguments as Map : const {};
      switch (call.method) {
        case 'switchResolution':
          final mvId = '${args['mvId'] ?? ''}';
          final resolution = int.tryParse('${args['resolution']}') ?? 0;
          if (mvId.isEmpty || mvId != track.mvId || resolution <= 0) return;
          final token = _serial;
          try {
            final result = await loadMvStreamUrl(
              studio.backend.runFeature,
              mvId,
              resolution,
              fallbackUrls: _loaded?.fallbackUrls ?? const {},
            );
            if (token != _serial) return;
            await mvPlayerChannel.invokeMethod('setStream', {
              'mvId': mvId,
              'resolution': result.resolution,
              'url': result.url,
            });
          } catch (error) {
            if (token != _serial) return;
            studio.notifyUser(_errorMessage(error));
          }
        case 'retry':
          final mvId = '${args['mvId'] ?? ''}';
          if (mvId.isNotEmpty && mvId == track.mvId) {
            unawaited(_loadIntoNativeWindow(studio, track, _accentHex, _dark));
          }
        case 'closed':
          _loaded = null;
      }
    });
  }

  static String _errorMessage(Object error) => switch (error) {
    FeatureFailure(:final message) => message,
    PlatformException(:final message) when message != null && message.isNotEmpty =>
      message,
    _ => '暂时无法加载该 MV，请重试',
  };

  static Future<bool> _loadIntoNativeWindow(
    StudioController studio,
    StudioTrack track,
    String accentHex,
    bool dark,
  ) async {
    final mvId = track.mvId;
    if (mvId == null) return false;
    ensureInstalled();
    _studio = studio;
    _track = track;
    _accentHex = accentHex;
    _dark = dark;
    final token = ++_serial;

    if (Platform.isWindows || Platform.isAndroid) {
      try {
        await mvPlayerChannel.invokeMethod('open', {
          'mvId': mvId,
          'title': track.title,
          'artist': track.credit,
          'cover': track.art ?? '',
          'accent': accentHex,
          'dark': dark,
        });
      } on MissingPluginException {
        return false;
      } on PlatformException catch (error) {
        studio.notifyUser(_errorMessage(error));
        return false;
      }
    }

    try {
      final mv = await loadSongMv(
        studio.backend.runFeature,
        mvId,
        fallbackTitle: track.title,
        fallbackArtist: track.credit,
        fallbackCover: track.art,
      );
      if (token != _serial) return true;
      _loaded = mv;
      await mvPlayerChannel.invokeMethod('load', {
        'mvId': mv.id,
        'title': mv.title,
        'artist': mv.artist,
        'cover': mv.cover ?? '',
        'publishTime': mv.publishTime,
        'playCount': mv.playCount,
        'url': mv.streamUrl,
        'resolution': mv.resolution,
        'resolutions': mv.resolutions,
        'accent': accentHex,
        'dark': dark,
      });
      return true;
    } on MissingPluginException {
      return false;
    } catch (error) {
      if (token != _serial) return true;
      final message = _errorMessage(error);
      if (Platform.isWindows || Platform.isAndroid) {
        try {
          await mvPlayerChannel.invokeMethod('setError', {'message': message});
          return true;
        } on MissingPluginException {
          return false;
        } on PlatformException {
          studio.notifyUser(message);
          return true;
        }
      }
      studio.notifyUser(message);
      return true;
    }
  }
}

/// Opens the MV player for [track] when `track.hasMv` is true.
Future<void> openSongMv(
  BuildContext context,
  StudioController studio,
  StudioTrack track,
) async {
  if (!track.hasMv) {
    studio.notifyUser('这首歌暂无可播放的 MV');
    return;
  }
  if (debugMvOpenOverride case final override?) {
    await override(context, studio, track);
    return;
  }

  final colors = palette(context);
  final accentHex = _hexColor(colors.accent);
  final dark = colors.dark;
  if (studio.playing) {
    unawaited(studio.setSystemPlaying(false));
  }

  if (Platform.isWindows || Platform.isAndroid) {
    final handled = await _MvBridge._loadIntoNativeWindow(
      studio,
      track,
      accentHex,
      dark,
    );
    if (handled || !context.mounted) return;
  }

  // Fallback dialog for platforms without the native MV player channel.
  if (!context.mounted) return;
  await showCupertinoDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (context) => _MvFallbackDialog(studio: studio, track: track),
  );
}

/// Compact clickable MV badge displayed beside supported song titles.
class MvBadge extends StatelessWidget {
  const MvBadge({
    super.key,
    required this.track,
    required this.onTap,
    this.compact = false,
  });

  final StudioTrack track;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return SpringTap(
      label: '观看 ${track.title} 的 MV',
      radius: 6,
      onTap: onTap,
      child: Container(
        height: compact ? 16 : 18,
        padding: EdgeInsets.symmetric(horizontal: compact ? 4.5 : 5.5),
        decoration: BoxDecoration(
          color: colors.accent.withValues(alpha: colors.dark ? .18 : .11),
          borderRadius: BorderRadius.circular(5.5),
          border: Border.all(
            color: colors.accent.withValues(alpha: colors.dark ? .48 : .42),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              CupertinoIcons.play_fill,
              size: compact ? 7.5 : 8.5,
              color: colors.lyricInk,
            ),
            const SizedBox(width: 2),
            Text(
              'MV',
              style: type(
                compact ? 9 : 9.5,
                color: colors.lyricInk,
                weight: FontWeight.w700,
                height: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MvFallbackDialog extends StatefulWidget {
  const _MvFallbackDialog({required this.studio, required this.track});
  final StudioController studio;
  final StudioTrack track;

  @override
  State<_MvFallbackDialog> createState() => _MvFallbackDialogState();
}

class _MvFallbackDialogState extends State<_MvFallbackDialog> {
  late Future<SongMv> _future = _load();

  Future<SongMv> _load() => loadSongMv(
    widget.studio.backend.runFeature,
    widget.track.mvId!,
    fallbackTitle: widget.track.title,
    fallbackArtist: widget.track.credit,
    fallbackCover: widget.track.art,
  );

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: LiquidSurface(
            radius: 24,
            panel: true,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: FutureBuilder<SongMv>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CupertinoActivityIndicator(radius: 13),
                        const SizedBox(height: 12),
                        Text(
                          '正在获取 ${widget.track.title} 的 MV...',
                          style: type(14, color: colors.muted),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    );
                  }
                  if (snapshot.hasError) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          socialError(snapshot.error),
                          style: type(14, color: colors.muted),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            CupertinoButton(
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              onPressed: () => Navigator.pop(context),
                              child: const Text('关闭'),
                            ),
                            CupertinoButton.filled(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              onPressed: () => setState(() => _future = _load()),
                              child: const Text('重试'),
                            ),
                          ],
                        ),
                      ],
                    );
                  }
                  final mv = snapshot.requireData;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (mv.cover != null) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: AspectRatio(
                            aspectRatio: 16 / 9,
                            child: Image.network(
                              mv.cover!,
                              headers: cloudImageHeaders,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const SizedBox.shrink(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      Text(
                        mv.title,
                        style: type(17, weight: FontWeight.w700),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          mv.artist,
                          '${mv.resolution}P',
                          if (mv.publishTime.isNotEmpty) mv.publishTime,
                        ].join(' · '),
                        style: type(13, color: colors.muted),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          CupertinoButton(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            onPressed: () async {
                              await Clipboard.setData(
                                ClipboardData(text: mv.streamUrl),
                              );
                              widget.studio.notifyUser('已复制 MV 视频地址');
                              if (context.mounted) Navigator.pop(context);
                            },
                            child: const Text('复制视频地址'),
                          ),
                          CupertinoButton.filled(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            onPressed: () => Navigator.pop(context),
                            child: const Text('完成'),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
