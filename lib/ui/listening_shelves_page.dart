import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../features/service.dart';
import '../features/social.dart';
import '../library/local_music_library.dart';
import '../library/native_audio.dart' show selectAudioFiles;
import '../studio/cloud_upload.dart';
import '../studio/controller.dart';
import '../studio/track.dart';
import 'cloud_pages.dart';
import 'cover_shelf.dart';
import 'artist_page.dart';
import 'design.dart';
import 'feature_account.dart';
import 'glass_popover.dart';
import 'record_widgets.dart';
import 'recent_plays.dart';
import 'room_destination.dart';
import 'social_widgets.dart';
import 'tilt_surface.dart';

class ListeningShelvesPage extends StatefulWidget {
  const ListeningShelvesPage({
    super.key,
    required this.destination,
    required this.studio,
    required this.onPlaylist,
    this.showHeading = true,
    this.pickAudio = selectAudioFiles,
  });
  final RoomDestination destination;
  final StudioController studio;
  final ValueChanged<SocialPlaylist> onPlaylist;
  final bool showHeading;
  final Future<List<AudioImport>> Function() pickAudio;
  @override
  State<ListeningShelvesPage> createState() => _ListeningShelvesPageState();
}

class _ListeningShelvesPageState extends State<ListeningShelvesPage> {
  late final api = SocialApi(widget.studio.backend.runFeature);
  PodcastStation? station;
  final _entrance = TrackListEntrance();

  @override
  Widget build(BuildContext context) {
    final dest = widget.destination,
        studio = widget.studio,
        currentStation = station;
    final side = pageInset(MediaQuery.sizeOf(context).width);
    final bottom = dockClearance(studio.current != null);
    Widget tracks(
      Future<SocialPage<StudioTrack>> Function(int offset) read,
      String empty, [
      String? id,
    ]) => SocialFeed<StudioTrack>(
      key: ValueKey(id ?? dest),
      trackEntrance: _entrance,
      bottom: bottom,
      load: (offset, _) => read(offset),
      identity: (track) => track.id,
      empty: empty,
      loading: const TrackListSkeleton(count: 8),
      loadingMore: const TrackListSkeleton(count: 2),
      row: (track, tracks) => TrackRow(
        track: track,
        order: tracks.indexOf(track),
        studio: studio,
        playlist: tracks,
        onlineArt: true,
      ),
    );
    Widget body() => switch (dest) {
      RoomDestination.charts => CloudChartsPage(
        studio: studio,
        onOpen: widget.onPlaylist,
      ),
      RoomDestination.podcasts =>
        currentStation != null
            ? tracks(
                (offset) => api.episodes(currentStation, offset),
                '这个播客暂无节目',
                currentStation.id,
              )
            : CoverShelf<PodcastStation>(
                key: const ValueKey('podcast-stations'),
                bottom: bottom,
                read: api.podcastStations,
                empty: '暂无推荐播客',
                tile: (station, _) => ShelfTile(
                  key: ValueKey('podcast-${station.id}'),
                  name: station.name,
                  image: station.cover,
                  caption: station.host,
                  onOpen: () => setState(() => this.station = station),
                ),
              ),
      _ => ValueListenableBuilder(
        valueListenable: studio.libraryRevision,
        builder: (context, revision, _) => FutureBuilder<SocialUser?>(
          key: ValueKey(revision),
          future: studio.viewer,
          builder: (context, result) => softSwap(
            context,
            expand: true,
            child: result.connectionState != ConnectionState.done
                ? (dest == RoomDestination.fm
                      ? const FmCardSkeleton()
                      : TrackListSkeleton(
                          count: 8,
                          scrollable: true,
                          statistic: dest == RoomDestination.recent,
                          padding: EdgeInsets.fromLTRB(
                            side,
                            dest == RoomDestination.recent ||
                                    dest == RoomDestination.cloud
                                ? 56
                                : 12,
                            side,
                            bottom,
                          ),
                        ))
                : result.hasError
                ? Center(
                    child: SocialNotice(
                      socialError(result.error),
                      onAction: studio.refreshAccount,
                    ),
                  )
                : result.data == null
                ? Center(
                    child: SocialNotice(
                      '登录后查看${dest == RoomDestination.fm ? "私人 FM" : dest.label}',
                      icon: dest.item.$1,
                      label: '扫码登录',
                      onAction: () => openSocial(
                        context,
                        QrAccountPage(
                          call: studio.backend.runFeature,
                          onAccountChanged: studio.refreshAccount,
                        ),
                      ),
                    ),
                  )
                : switch (dest) {
                    RoomDestination.fm => ListenableBuilder(
                      listenable: studio,
                      builder: (_, _) => _PrivateFm(studio: studio, api: api),
                    ),
                    RoomDestination.recent => RecentPlays(
                      key: ValueKey(result.data!.id),
                      studio: studio,
                      uid: result.data!.id,
                      bottom: bottom,
                    ),
                    RoomDestination.cloud => _CloudDiskShelf(
                      studio: studio,
                      api: api,
                      bottom: bottom,
                      trackEntrance: _entrance,
                      pickAudio: widget.pickAudio,
                    ),
                    _ => throw StateError('Not a listening shelf: $dest'),
                  },
          ),
        ),
      ),
    };
    return Column(
      children: [
        if (widget.showHeading || currentStation != null)
          Padding(
            padding: EdgeInsets.fromLTRB(side, 12, side, 7),
            child: Row(
              children: [
                if (currentStation != null) ...[
                  RoundTool(
                    label: '返回播客',
                    icon: CupertinoIcons.chevron_back,
                    size: 36,
                    onTap: () => setState(() => station = null),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: softSwap(
                    context,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      currentStation?.name ?? dest.label,
                      key: ValueKey(currentStation?.id ?? dest),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type(30, weight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(child: softSwap(context, expand: true, child: body())),
      ],
    );
  }
}

class _CloudDiskShelf extends StatefulWidget {
  const _CloudDiskShelf({
    required this.studio,
    required this.api,
    required this.bottom,
    required this.trackEntrance,
    required this.pickAudio,
  });

  final StudioController studio;
  final SocialApi api;
  final double bottom;
  final TrackListEntrance trackEntrance;
  final Future<List<AudioImport>> Function() pickAudio;

  @override
  State<_CloudDiskShelf> createState() => _CloudDiskShelfState();
}

class _CloudDiskShelfState extends State<_CloudDiskShelf> {
  bool _uploading = false;
  double _progress = 0;
  String _status = '';
  String _fileName = '';
  int _revision = 0;

  Future<void> _importFiles() async {
    if (_uploading) return;
    setState(() {
      _uploading = true;
      _progress = 0;
      _fileName = '';
      _status = '选择要导入到云盘的音频文件…';
    });
    try {
      final picked = await widget.pickAudio();
      if (!mounted) return;
      if (picked.isEmpty) {
        setState(() {
          _uploading = false;
          _status = '';
        });
        return;
      }
      setState(() {
        _status = '正在上传到音乐云盘（0/${picked.length}）…';
      });
      final summary = await importAudioFilesToCloud(
        widget.studio,
        picked,
        refreshLibrary: false,
        onProgress: (done, total, name) {
          if (!mounted) return;
          setState(() {
            _progress = total > 0 ? done / total : 0;
            _fileName = name;
            _status = done < total
                ? '正在上传到音乐云盘（${done + 1}/$total）…'
                : '正在同步音乐云盘…';
          });
        },
      );
      if (!mounted) return;
      final message = summary.describe();
      widget.studio.notifyUser(message);
      setState(() {
        _uploading = false;
        _progress = 1;
        _fileName = '';
        _status = message;
        if (summary.uploaded > 0) _revision++;
      });
    } catch (error) {
      if (!mounted) return;
      final message = error is FeatureFailure
          ? error.message
          : '导入到云盘失败，请稍后重试';
      widget.studio.notifyUser(message);
      setState(() {
        _uploading = false;
        _fileName = '';
        _status = message;
      });
    }
  }

  Future<void> _importFromLocal(BuildContext button) async {
    final library = widget.studio.localLibrary;
    if (library == null || _uploading) return;
    final anchor = anchorRect(button);
    final locals = await library.tracks();
    if (!mounted) return;
    final tracks = [
      for (final item in locals) ?StudioTrack.fromCloud(item.song),
    ];
    if (tracks.isEmpty) {
      widget.studio.notifyUser('本地音乐里还没有可上传的歌曲');
      return;
    }
    final chosen = await glassPopover<List<StudioTrack>>(
      context,
      anchor,
      title: '从本地音乐上传到云盘',
      width: 300,
      maxHeight: 420,
      compact: true,
      builder: (panel) => _LocalCloudPicker(tracks: tracks),
    );
    if (!mounted || chosen == null || chosen.isEmpty) return;
    setState(() {
      _uploading = true;
      _progress = 0;
      _fileName = '';
      _status = '正在上传到音乐云盘（0/${chosen.length}）…';
    });
    try {
      final summary = await uploadLocalTracksToCloud(
        widget.studio,
        chosen,
        refreshLibrary: false,
        onProgress: (done, total, name) {
          if (!mounted) return;
          setState(() {
            _progress = total > 0 ? done / total : 0;
            _fileName = name;
            _status = done < total
                ? '正在上传到音乐云盘（${done + 1}/$total）…'
                : '正在同步音乐云盘…';
          });
        },
      );
      if (!mounted) return;
      final message = summary.describe();
      widget.studio.notifyUser(message);
      setState(() {
        _uploading = false;
        _progress = 1;
        _fileName = '';
        _status = message;
        if (summary.uploaded > 0) _revision++;
      });
    } catch (error) {
      if (!mounted) return;
      final message = error is FeatureFailure
          ? error.message
          : '上传到云盘失败，请稍后重试';
      widget.studio.notifyUser(message);
      setState(() {
        _uploading = false;
        _fileName = '';
        _status = message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final studio = widget.studio;
    final hasLocal = studio.localLibrary != null;
    final showBanner = _uploading || _status.isNotEmpty;
    return SocialFeed<StudioTrack>(
      key: ValueKey(('cloud', _revision)),
      trackEntrance: widget.trackEntrance,
      bottom: widget.bottom,
      load: (offset, _) => widget.api.cloudTracks(offset),
      identity: (track) => track.id,
      empty: '音乐云盘里还没有歌曲',
      emptyActionLabel: '导入歌曲到云盘',
      onEmptyAction: _uploading ? null : _importFiles,
      loading: const TrackListSkeleton(count: 8),
      loadingMore: const TrackListSkeleton(count: 2),
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            runSpacing: 6,
            children: [
              _CloudHeaderAction(
                key: const ValueKey('cloud-import-files'),
                label: '导入歌曲',
                icon: CupertinoIcons.cloud_upload,
                color: colors.lyricInk,
                onTap: _uploading ? null : _importFiles,
              ),
              if (hasLocal)
                Builder(
                  builder: (button) => _CloudHeaderAction(
                    key: const ValueKey('cloud-import-local'),
                    label: '从本地曲库导入',
                    icon: CupertinoIcons.folder,
                    color: colors.muted,
                    onTap: _uploading ? null : () => _importFromLocal(button),
                  ),
                ),
            ],
          ),
          if (showBanner)
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 8),
              child: Container(
                key: const ValueKey('cloud-upload-banner'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: colors.fill,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: colors.rule),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        if (_uploading)
                          const Padding(
                            padding: EdgeInsets.only(right: 8),
                            child: CupertinoActivityIndicator(radius: 8),
                          ),
                        Expanded(
                          child: Text(
                            _fileName.isEmpty
                                ? _status
                                : '$_status · $_fileName',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type(13, color: colors.ink),
                          ),
                        ),
                        if (!_uploading)
                          SpringTap(
                            label: '关闭提示',
                            hint: false,
                            radius: 10,
                            onTap: () => setState(() => _status = ''),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                CupertinoIcons.xmark,
                                size: 14,
                                color: colors.muted,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (_uploading && _progress > 0) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          height: 4,
                          color: colors.ink.withValues(alpha: .10),
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: _progress.clamp(0.0, 1.0),
                            child: ColoredBox(color: colors.accent),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
      row: (track, tracks) => TrackRow(
        track: track,
        order: tracks.indexOf(track),
        studio: studio,
        playlist: tracks,
        onlineArt: true,
      ),
    );
  }
}

class _CloudHeaderAction extends StatelessWidget {
  const _CloudHeaderAction({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = onTap == null
        ? palette(context).muted.withValues(alpha: .6)
        : color;
    return SpringTap(
      label: label,
      onTap: onTap,
      radius: 13,
      hint: false,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: foreground),
              const SizedBox(width: 6),
              Text(
                label,
                style: type(13, weight: FontWeight.w600, color: foreground),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LocalCloudPicker extends StatefulWidget {
  const _LocalCloudPicker({required this.tracks});
  final List<StudioTrack> tracks;

  @override
  State<_LocalCloudPicker> createState() => _LocalCloudPickerState();
}

class _LocalCloudPickerState extends State<_LocalCloudPicker> {
  final _selected = <String>{};

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final chosen = [
      for (final song in widget.tracks)
        if (_selected.contains(song.id)) song,
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final song in widget.tracks)
          MenuLine(
            song.title,
            _selected.contains(song.id)
                ? CupertinoIcons.checkmark_circle_fill
                : CupertinoIcons.circle,
            () => setState(() {
              if (!_selected.remove(song.id)) _selected.add(song.id);
            }),
            selected: _selected.contains(song.id),
            trailing: song.artist.isEmpty ? null : song.artist,
            compact: true,
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                '已选 ${chosen.length} 首',
                style: type(12, color: colors.muted),
              ),
            ),
            ActionPill(
              '上传到云盘',
              key: const ValueKey('cloud-picker-confirm'),
              primary: true,
              onTap: chosen.isEmpty ? null : () => Navigator.pop(context, chosen),
            ),
          ],
        ),
      ],
    );
  }
}

class _PrivateFm extends StatefulWidget {
  const _PrivateFm({required this.studio, required this.api});
  final StudioController studio;
  final SocialApi api;
  @override
  State<_PrivateFm> createState() => _PrivateFmState();
}

class _PrivateFmState extends State<_PrivateFm> {
  late Future<List<StudioTrack>> batch = widget.api.privateFm();
  bool preview = false;
  int batchGeneration = 0;

  void refresh() => setState(() {
    preview = true;
    batchGeneration++;
    batch = widget.api.privateFm();
  });

  List<StudioTrack> _resolvePool(List<StudioTrack> tracks, bool live) {
    final pool = <StudioTrack>[];
    final seen = <String>{};
    void addAll(Iterable<StudioTrack> items) {
      for (final item in items) {
        if (seen.add(item.id)) pool.add(item);
      }
    }

    if (live && widget.studio.queue.isNotEmpty) {
      addAll(widget.studio.queue);
    }
    addAll(tracks);
    return pool;
  }

  (
    StudioTrack left,
    StudioTrack center,
    StudioTrack right,
    List<StudioTrack> pool,
  )
  _pickThree(List<StudioTrack> tracks, bool live) {
    final pool = _resolvePool(tracks, live);
    final current = live ? widget.studio.current : null;
    var index = current == null
        ? 0
        : pool.indexWhere((track) => track.id == current.id);
    if (index < 0) {
      if (current != null) {
        pool.insert(0, current);
      }
      index = 0;
    }
    final center = current ?? pool[index];
    final left = pool.length >= 3
        ? pool[(index - 1 + pool.length) % pool.length]
        : pool.length == 2
        ? pool[(index + 1) % 2]
        : center;
    final right = pool.length >= 3
        ? pool[(index + 1) % pool.length]
        : pool.length == 2
        ? pool[(index + 1) % 2]
        : center;
    return (left, center, right, pool);
  }

  Future<void> _playTrack(
    StudioTrack song,
    List<StudioTrack> pool, {
    required bool toggleIfCurrent,
  }) async {
    final studio = widget.studio;
    final isLiveCurrent =
        !preview && studio.privateFm && studio.current?.id == song.id;
    if (toggleIfCurrent && isLiveCurrent) {
      await studio.toggle(song, studio.queue, fm: true);
    } else {
      await studio.play(song, pool, fm: true);
    }
    if (mounted && studio.privateFm && studio.current?.id == song.id) {
      setState(() => preview = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<StudioTrack>>(
    future: batch,
    builder: (context, snapshot) {
      final tracks = snapshot.data, studio = widget.studio;
      final side = pageInset(MediaQuery.sizeOf(context).width);
      return softSwap(
        context,
        expand: true,
        child: snapshot.hasError
            ? Center(
                child: SocialNotice(
                  socialError(snapshot.error),
                  onAction: refresh,
                ),
              )
            : tracks == null
            ? const FmCardSkeleton()
            : tracks.isEmpty
            ? Center(child: SocialNotice('暂时没有 FM 推荐', onAction: refresh))
            : ListView(
                key: const ValueKey('fm-batch'),
                padding: EdgeInsets.fromLTRB(
                  side,
                  20,
                  side,
                  dockClearance(studio.current != null),
                ),
                children: [
                  Builder(
                    builder: (context) {
                      final live =
                          !preview &&
                          studio.privateFm &&
                          studio.current != null;
                      final (left, center, right, pool) = _pickThree(
                        tracks,
                        live,
                      );
                      return _FmCardFan(
                        studio: studio,
                        left: left,
                        center: center,
                        right: right,
                        live: live,
                        batchGeneration: batchGeneration,
                        onPlayCenter: () =>
                            _playTrack(center, pool, toggleIfCurrent: true),
                        onPlaySide: (song) =>
                            _playTrack(song, pool, toggleIfCurrent: false),
                        onRefresh:
                            snapshot.connectionState == ConnectionState.done
                            ? refresh
                            : null,
                      );
                    },
                  ),
                ],
              ),
      );
    },
  );
}

class _FmCardFan extends StatefulWidget {
  const _FmCardFan({
    required this.studio,
    required this.left,
    required this.center,
    required this.right,
    required this.live,
    required this.batchGeneration,
    required this.onPlayCenter,
    required this.onPlaySide,
    required this.onRefresh,
  });

  final StudioController studio;
  final StudioTrack left, center, right;
  final bool live;
  final int batchGeneration;
  final VoidCallback onPlayCenter;
  final ValueChanged<StudioTrack> onPlaySide;
  final VoidCallback? onRefresh;

  @override
  State<_FmCardFan> createState() => _FmCardFanState();
}

class _FmCardFanState extends State<_FmCardFan>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  );
  late final Animation<double> _spread = CurvedAnimation(
    parent: _entrance,
    curve: Curves.easeOutCubic,
  );
  bool _started = false;
  int? _hoveredSlot;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _playEntrance();
    } else if (quiet(context) && _entrance.value < 1) {
      _entrance.value = 1;
    }
  }

  @override
  void didUpdateWidget(_FmCardFan oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.batchGeneration != widget.batchGeneration) {
      _playEntrance();
    }
  }

  void _playEntrance() {
    if (quiet(context)) {
      _entrance.value = 1;
    } else {
      _entrance.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final available = box.maxWidth;
        final wide = available >= 520;
        final cardWidth = wide
            ? math.min(292.0, available - 24.0).clamp(210.0, 292.0)
            : (available * 0.72).clamp(210.0, 282.0);
        final maxSpread = math.max(0.0, (available - cardWidth * 0.96) / 2);
        final targetSpread = math.min(
          cardWidth * (wide ? 0.78 : 0.34),
          maxSpread,
        );
        final restSpread = targetSpread * 0.42;
        final baseTiltRad = wide ? 0.125 : 0.075;

        return AnimatedBuilder(
          animation: _spread,
          builder: (context, _) {
            final t = _spread.value;
            Widget sideSlot({
              required int slot,
              required StudioTrack song,
              required String cardKey,
              required String transformKey,
              required String tag,
            }) {
              final hovered = _hoveredSlot == slot;
              final sign = slot.toDouble(); // -1 for left, +1 for right
              // The fan sets the pointer region. Hover feedback is painted
              // inside it, so lifting a card cannot remove it from under a
              // stationary pointer and restart the enter / exit animation.
              final spread = restSpread + (targetSpread - restSpread) * t;
              final angle = sign * (0.03 + (baseTiltRad - 0.03) * t);
              final scale = 0.86 + 0.04 * t;
              return Transform(
                key: ValueKey(transformKey),
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..translateByDouble(sign * spread, 8.0 + 10.0 * t, 0, 1)
                  ..rotateZ(angle)
                  ..scaleByDouble(scale, scale, 1, 1),
                child: TweenAnimationBuilder<double>(
                  key: ValueKey('fm-slot-$slot'),
                  tween: Tween(end: hovered ? 1.0 : 0.0),
                  duration: motionTime(context, 220),
                  curve: cleanEase,
                  builder: (context, lift, child) {
                    final motion = quiet(context) ? 0.0 : lift;
                    final zoom = 1 + .05 * motion;
                    final opacity = hovered
                        ? 1.0
                        : (0.92 + 0.08 * t).clamp(0.0, 1.0);
                    return Transform(
                      transformHitTests: false,
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..translateByDouble(
                          sign * 10 * motion,
                          -8 * motion,
                          0,
                          1,
                        )
                        ..scaleByDouble(zoom, zoom, 1, 1),
                      child: Opacity(opacity: opacity, child: child),
                    );
                  },
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    onEnter: (_) => setState(() => _hoveredSlot = slot),
                    onExit: (_) {
                      if (_hoveredSlot == slot) {
                        setState(() => _hoveredSlot = null);
                      }
                    },
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => widget.onPlaySide(song),
                      child: SizedBox(
                        width: cardWidth,
                        child: TiltSurface(
                          key: ValueKey(cardKey),
                          angle: .11,
                          child: _FmTrackCard(
                            song: song,
                            studio: widget.studio,
                            width: cardWidth,
                            isCenter: false,
                            hovered: hovered,
                            playing: false,
                            showDetails: wide,
                            tag: tag,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }

            final centerHovered = _hoveredSlot == 0;
            final centerSlot = MouseRegion(
              key: const ValueKey('fm-slot-0'),
              onEnter: (_) => setState(() => _hoveredSlot = 0),
              onExit: (_) {
                if (_hoveredSlot == 0) setState(() => _hoveredSlot = null);
              },
              child: SizedBox(
                width: cardWidth,
                child: TiltSurface(
                  key: const ValueKey('fm-card'),
                  angle: .11,
                  child: _FmTrackCard(
                    song: widget.center,
                    studio: widget.studio,
                    width: cardWidth,
                    isCenter: true,
                    hovered: centerHovered,
                    playing: widget.live && widget.studio.playing,
                    tag: '私人 FM',
                    onPlay: widget.onPlayCenter,
                    onRefresh: widget.onRefresh,
                  ),
                ),
              ),
            );

            return SizedBox(
              width: available,
              child: Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 38),
                child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    sideSlot(
                      slot: -1,
                      song: widget.left,
                      cardKey: 'fm-card-left',
                      transformKey: 'fm-fan-left',
                      tag: '心动候选',
                    ),
                    sideSlot(
                      slot: 1,
                      song: widget.right,
                      cardKey: 'fm-card-right',
                      transformKey: 'fm-fan-right',
                      tag: '下一首心动',
                    ),
                    centerSlot,
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _FmTrackCard extends StatelessWidget {
  const _FmTrackCard({
    required this.song,
    required this.studio,
    required this.width,
    required this.isCenter,
    required this.hovered,
    required this.playing,
    required this.tag,
    this.showDetails = true,
    this.onPlay,
    this.onRefresh,
  });

  final StudioTrack song;
  final StudioController studio;
  final double width;
  final bool isCenter, hovered, playing, showDetails;
  final String tag;
  final VoidCallback? onPlay, onRefresh;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final artSize = (width - 34).clamp(140.0, 258.0);
    // Keep the front and fanned FM cards completely opaque so back cards never
    // bleed through text or artwork when stacked on narrow mobile screens.
    final cardColor = isCenter
        ? colors.surface
        : Color.lerp(
            colors.surface,
            colors.paper,
            hovered ? .08 : (colors.dark ? .26 : .18),
          )!;
    return AnimatedContainer(
      duration: motionTime(context, 220),
      curve: cleanEase,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(
          color: colors.line.withValues(
            alpha: hovered ? .82 : (isCenter ? .68 : .52),
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: colors.ink.withValues(
              alpha: isCenter
                  ? (hovered ? .12 : .085)
                  : (hovered ? .095 : .055),
            ),
            blurRadius: hovered ? 28 : (isCenter ? 24 : 16),
            offset: Offset(0, hovered ? 10 : 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          softSwap(
            context,
            child: RecordArt(
              song,
              key: ValueKey('${isCenter ? "c" : "s"}-${song.id}'),
              backend: studio.backend,
              online: true,
              size: artSize,
              radius: 22,
            ),
          ),
          const SizedBox(height: 15),
          Visibility(
            visible: showDetails,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    song.title,
                    maxLines: isCenter ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: type(
                      isCenter ? 20 : 18,
                      weight: FontWeight.w700,
                      height: 1.24,
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (isCenter)
                    ArtistByline(song, studio, size: 14)
                  else
                    Text(
                      song.credit,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type(13.5, color: colors.muted),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(
                        CupertinoIcons.heart_fill,
                        color: colors.accent.withValues(
                          alpha: isCenter ? 1 : .78,
                        ),
                        size: 14,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          tag,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type(13, color: colors.muted),
                        ),
                      ),
                      if (isCenter) ...[
                        RoundTool(
                          label: playing ? '暂停' : '播放',
                          key: const ValueKey('fm-play'),
                          icon: playing
                              ? CupertinoIcons.pause_fill
                              : CupertinoIcons.play_fill,
                          fill: colors.ink,
                          color: colors.surface,
                          size: 36,
                          iconSize: 17,
                          onTap: onPlay,
                        ),
                        const SizedBox(width: 6),
                        RoundTool(
                          label: '换一批',
                          key: const ValueKey('fm-refresh'),
                          icon: CupertinoIcons.refresh,
                          size: 36,
                          iconSize: 17,
                          onTap: onRefresh,
                        ),
                      ] else
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: colors.ink.withValues(
                              alpha: hovered ? .12 : .06,
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: Transform.translate(
                            offset: opticalIconOffset(
                              CupertinoIcons.play_fill,
                              14,
                            ),
                            child: Icon(
                              CupertinoIcons.play_fill,
                              size: 14,
                              color: colors.ink.withValues(
                                alpha: hovered ? .9 : .65,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
