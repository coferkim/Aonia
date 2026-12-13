import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../features/social.dart';
import '../studio/controller.dart';
import '../studio/track.dart';
import 'cloud_pages.dart';
import 'cover_shelf.dart';
import 'artist_page.dart';
import 'design.dart';
import 'feature_account.dart';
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
  });
  final RoomDestination destination;
  final StudioController studio;
  final ValueChanged<SocialPlaylist> onPlaylist;
  final bool showHeading;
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
                            dest == RoomDestination.recent ? 56 : 12,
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
                    RoomDestination.cloud => tracks(
                      api.cloudTracks,
                      '音乐云盘里还没有歌曲',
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
            : (available * 0.74).clamp(210.0, 286.0);
        final maxSpread = math.max(0.0, (available - cardWidth * 0.96) / 2);
        final targetSpread = math.min(cardWidth * 0.78, maxSpread);
        final restSpread = targetSpread * 0.42;
        const baseTiltRad =
            0.125; // ~7.2 deg: bottom tilts inward toward center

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
                    final opacity = (0.72 + 0.21 * t + 0.07 * lift).clamp(
                      0.0,
                      1.0,
                    );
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
    this.onPlay,
    this.onRefresh,
  });

  final StudioTrack song;
  final StudioController studio;
  final double width;
  final bool isCenter, hovered, playing;
  final String tag;
  final VoidCallback? onPlay, onRefresh;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final artSize = (width - 34).clamp(140.0, 258.0);
    return AnimatedContainer(
      duration: motionTime(context, 220),
      curve: cleanEase,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface.withValues(
          alpha: isCenter ? .88 : (hovered ? .86 : .78),
        ),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(
          color: colors.line.withValues(
            alpha: hovered ? .78 : (isCenter ? .58 : .46),
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: colors.ink.withValues(
              alpha: isCenter
                  ? (hovered ? .11 : .075)
                  : (hovered ? .095 : .055),
            ),
            blurRadius: hovered ? 28 : (isCenter ? 22 : 16),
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  song.title,
                  maxLines: isCenter ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: type(isCenter ? 21 : 19, weight: FontWeight.w700),
                ),
                if (isCenter)
                  ArtistByline(song, studio, size: 14)
                else
                  Text(
                    song.credit,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type(13.5, color: colors.muted),
                  ),
                const SizedBox(height: 8),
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
                        child: Icon(
                          CupertinoIcons.play_fill,
                          size: 14,
                          color: colors.ink.withValues(
                            alpha: hovered ? .9 : .65,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
