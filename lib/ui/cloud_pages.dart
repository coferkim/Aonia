import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind, lerpDouble;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../features/social.dart';
import '../studio/controller.dart';
import '../studio/track.dart';
import 'album_backdrop.dart';
import 'design.dart';
import 'cover_shelf.dart';
import 'playlist_flight.dart';
import 'feature_account.dart';
import 'record_sleeve.dart';
import 'record_widgets.dart';
import 'social_profile.dart';
import 'social_widgets.dart';
import 'feature_layout.dart';
import 'tilt_surface.dart';

part 'recommendation_layout.dart';

class RecommendationPage extends StatefulWidget {
  const RecommendationPage({
    super.key,
    required this.studio,
    this.onOpenFm,
    this.showHeading = true,
    this.revealSignal = 0,
  });
  final StudioController studio;
  final bool showHeading;
  final VoidCallback? onOpenFm;
  final int revealSignal;
  @override
  State<RecommendationPage> createState() => _RecommendationPageState();
}

class _RecommendationPageState extends State<RecommendationPage> {
  late final api = SocialApi(widget.studio.backend.runFeature);
  late Future<bool> account;
  late Future<({List<SocialPlaylist> items, bool daily})> playlists;
  late Future<({List<StudioTrack> items, bool daily})> songs;
  bool startingFm = false, refreshingDailySongs = false;
  Future<void> startFm() async {
    if (startingFm) return;
    setState(() => startingFm = true);
    final studio = widget.studio;
    try {
      if (await studio.viewer == null) {
        if (!mounted) return;
        await openSocial(
          context,
          QrAccountPage(
            call: studio.backend.runFeature,
            onAccountChanged: studio.refreshAccount,
          ),
        );
        if (!mounted || await studio.viewer == null) return;
        if (mounted) setState(request);
      }
      if (!mounted) return;
      if (studio.privateFm && studio.current != null) {
        await studio.toggle(studio.current!, studio.queue, fm: true);
      } else {
        final batch = await api.privateFm();
        if (!mounted) return;
        if (batch.isEmpty) {
          studio.notifyUser('暂时没有 FM 推荐');
          return;
        }
        await studio.play(batch.first, batch, fm: true);
      }
    } catch (error) {
      studio.notifyUser(socialError(error));
    } finally {
      if (mounted) setState(() => startingFm = false);
    }
  }

  @override
  void initState() {
    super.initState();
    request();
  }

  Future<({List<T> items, bool daily})> shelf<T>(
    Future<List<T>> Function(bool) read,
  ) async {
    if (await account) {
      try {
        final items = await read(true);
        if (items.isNotEmpty) return (items: items, daily: true);
      } catch (_) {}
    }
    return (items: await read(false), daily: false);
  }

  void request() {
    account = api.me().then((value) => value != null, onError: (_) => false);
    // Start with the full personalized shelf used by the former "更多歌单"
    // page, then append any daily resources that are not already present. The
    // personalized response stays first, so the home ordering remains stable.
    playlists = () async {
      Future<SocialPage<SocialPlaylist>?> read(bool daily) async {
        try {
          return await api.recommendations(daily: daily);
        } catch (_) {
          return null;
        }
      }

      final pages = await Future.wait([read(false), read(true)]);
      final items = <SocialPlaylist>[];
      final seen = <String>{};
      for (final page in pages) {
        for (final list in page?.items ?? const <SocialPlaylist>[]) {
          if (seen.add(list.id)) items.add(list);
        }
      }
      return (items: items, daily: false);
    }();
    songs = shelf((daily) => api.recommendedSongs(daily: daily));
  }

  Future<void> refresh() async {
    setState(request);
    await Future.wait<void>([
      playlists.then<void>((_) {}, onError: (_) {}),
      songs.then<void>((_) {}, onError: (_) {}),
    ]);
  }

  Future<void> refreshDailySongs() async {
    if (refreshingDailySongs) return;
    final previous = songs;
    final next = () async {
      try {
        final refreshed = await api.recommendedSongs(daily: true, afresh: true);
        if (refreshed.isNotEmpty) return (items: refreshed, daily: true);
        return await previous;
      } catch (error) {
        widget.studio.notifyUser(socialError(error));
        return await previous;
      }
    }();
    setState(() {
      refreshingDailySongs = true;
      songs = next;
    });
    try {
      await next;
    } finally {
      if (mounted) setState(() => refreshingDailySongs = false);
    }
  }

  Widget pending(AsyncSnapshot<Object?> result, Widget skeleton) =>
      result.hasError
      ? SocialNotice(socialError(result.error), onAction: refresh)
      : skeleton;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) => _buildScroll(context, bounds.maxWidth),
  );

  Widget _buildScroll(BuildContext context, double width) {
    final viewport = MediaQuery.sizeOf(context).width;
    final side = pageInset(viewport);
    final split =
        width - 2 * side >= 710 &&
        MediaQuery.textScalerOf(context).scale(16) <= 21;
    final studio = widget.studio;
    Widget inset(Widget child) => SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: side),
      sliver: child,
    );
    return CustomScrollView(
      physics: studioScrollPhysics(pullToRefresh: true),
      slivers: [
        GlassRefresh(onRefresh: refresh),
        inset(
          SliverList.list(
            children: [
              if (widget.showHeading) ...[
                const SizedBox(height: 6),
                Semantics(
                  header: true,
                  child: Text('推荐', style: type(28, weight: FontWeight.w700)),
                ),
              ],
              // Reserve the top edge of the scroll viewport for the FM lift.
              SizedBox(height: widget.showHeading ? 12 : 14),
              FutureBuilder(
                future: songs,
                builder: (context, result) => _PersonalMixCard(
                  studio: studio,
                  artwork: result.data?.items ?? const [],
                  busy: startingFm,
                  revealSignal: widget.revealSignal,
                  onOpen: widget.onOpenFm ?? startFm,
                  onPlay: startFm,
                ),
              ),
              const SizedBox(height: 22),
            ],
          ),
        ),
        inset(
          FutureBuilder(
            future: songs,
            builder: (context, result) {
              final data = result.data;
              final items = data?.items ?? const <StudioTrack>[];
              final daily = data?.daily == true;
              final title = daily ? '每日推荐' : '推荐新歌';
              final preview = daily
                  ? (split ? 12 : 8)
                  : (viewport < 600 ? 4 : 6);
              final hasMore = items.length > preview;
              return SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _RecommendationHeading(
                        title,
                        trailing: items.isNotEmpty
                            ? Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 4,
                                children: [
                                  _PlayCollection(studio: studio, songs: items),
                                  if (daily)
                                    _RefreshDaily(
                                      key: const ValueKey(
                                        'refresh-daily-songs',
                                      ),
                                      busy: refreshingDailySongs,
                                      onRefresh: refreshDailySongs,
                                    ),
                                  if (hasMore)
                                    _ShelfAction(
                                      '查看全部',
                                      onTap: () => openSocial(
                                        context,
                                        _DailySongsPage(
                                          studio: studio,
                                          title: title,
                                          daily: daily,
                                          initial: items,
                                          onRefreshed: (updated) {
                                            if (mounted) {
                                              setState(() {
                                                songs = Future.value((
                                                  items: updated,
                                                  daily: true,
                                                ));
                                              });
                                            }
                                          },
                                        ),
                                      ),
                                    ),
                                ],
                              )
                            : null,
                      ),
                    ),
                  ),
                  if (items.isEmpty)
                    SliverToBoxAdapter(
                      child: data == null
                          ? pending(
                              result,
                              TrackListSkeleton(
                                count: preview,
                                compact: true,
                                split: split,
                              ),
                            )
                          : const SocialNotice('暂无推荐歌曲'),
                    )
                  else
                    _RecommendedTracks(
                      studio: studio,
                      songs: items,
                      count: items.length.clamp(0, preview),
                      split: split && items.length > 1,
                    ),
                ],
              );
            },
          ),
        ),
        inset(
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 10),
              child: _RecommendationHeading('推荐歌单'),
            ),
          ),
        ),
        inset(
          FutureBuilder(
            future: playlists,
            builder: (context, result) {
              final items = result.data?.items;
              if (items == null || items.isEmpty) {
                return SliverToBoxAdapter(
                  child: items == null
                      ? pending(result, const CoverGridSkeleton(rows: 2))
                      : const SocialNotice('暂无推荐歌单'),
                );
              }
              return CoverGrid(
                count: items.length,
                item: (_, index) {
                  final list = items[index];
                  final tag = ('recommend', index, list.id);
                  return Builder(
                    builder: (tile) => ShelfTile(
                      key: ValueKey('recommended-list-${list.id}'),
                      name: list.name,
                      image: list.cover,
                      trackCount: list.count,
                      wrapArtwork: (_, art) =>
                          PlaylistRouteArt(tag: tag, child: art),
                      onOpen: () => _openShelfPlaylist(tile, studio, list, tag),
                    ),
                  );
                },
              );
            },
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(height: dockClearance(studio.current != null)),
        ),
      ],
    );
  }
}

class _DailySongsPage extends StatefulWidget {
  const _DailySongsPage({
    required this.studio,
    required this.title,
    required this.daily,
    required this.initial,
    required this.onRefreshed,
  });
  final StudioController studio;
  final String title;
  final bool daily;
  final List<StudioTrack> initial;
  final ValueChanged<List<StudioTrack>> onRefreshed;

  @override
  State<_DailySongsPage> createState() => _DailySongsPageState();
}

class _DailySongsPageState extends State<_DailySongsPage> {
  final _entrance = TrackListEntrance();
  late final _api = SocialApi(widget.studio.backend.runFeature);
  late List<StudioTrack> _items = widget.initial;
  bool _refreshing = false;

  Future<void> _refresh() async {
    if (_refreshing || !widget.daily) return;
    setState(() => _refreshing = true);
    try {
      final next = await _api.recommendedSongs(daily: true, afresh: true);
      if (!mounted) return;
      if (next.isNotEmpty) {
        setState(() => _items = next);
        widget.onRefreshed(next);
      }
    } catch (error) {
      widget.studio.notifyUser(socialError(error));
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) => FeatureFrame(
    name: widget.title,
    player: widget.studio,
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _PlayCollection(studio: widget.studio, songs: _items),
        if (widget.daily)
          _RefreshDaily(
            key: const ValueKey('refresh-daily-songs-full'),
            busy: _refreshing,
            onRefresh: _refresh,
          ),
      ],
    ),
    child: ListenableBuilder(
      listenable: widget.studio,
      builder: (_, _) => CustomScrollView(
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              16,
              8,
              16,
              detailClearance(widget.studio.current != null),
            ),
            sliver: _entrance.sliver(
              itemCount: _items.length,
              itemBuilder: (_, index) =>
                  _recommendationRow(widget.studio, _items, index),
            ),
          ),
        ],
      ),
    ),
  );
}

class CloudDiscoveryPage extends StatelessWidget {
  const CloudDiscoveryPage({super.key, required this.studio});
  final StudioController studio;
  @override
  Widget build(BuildContext context) =>
      _PlaylistShelf(studio: studio, charts: false);
}

class CloudChartsPage extends StatelessWidget {
  const CloudChartsPage({super.key, required this.studio, this.onOpen});
  final StudioController studio;
  final ValueChanged<SocialPlaylist>? onOpen;
  @override
  Widget build(BuildContext context) =>
      _PlaylistShelf(studio: studio, charts: true, onOpen: onOpen);
}

Future<void> _openShelfPlaylist(
  BuildContext tile,
  StudioController studio,
  SocialPlaylist list,
  Object tag,
) async {
  final preview = PlaylistRouteArt.capture(tile);
  try {
    final route = featureRoute(
      tile,
      SocialPlaylistPage(
        studio: studio,
        playlist: list,
        heroTag: tag,
        preview: preview,
      ),
    );
    await Navigator.of(tile).push(route);
    // The push future resolves at the beginning of the reverse animation.
    if (route is TransitionRoute<void>) await route.completed;
  } finally {
    preview?.dispose();
  }
}

class _PlaylistShelf extends StatelessWidget {
  const _PlaylistShelf({
    required this.studio,
    required this.charts,
    this.onOpen,
  });
  final StudioController studio;
  final bool charts;
  final ValueChanged<SocialPlaylist>? onOpen;

  static final _chartsCache = Expando<List<SocialPlaylist>>('charts-cache');

  @override
  Widget build(BuildContext context) {
    final api = SocialApi(studio.backend.runFeature);
    return ListenableBuilder(
      listenable: studio,
      builder: (context, _) => CoverShelf<SocialPlaylist>(
        bottom: onOpen == null
            ? detailClearance(studio.current != null)
            : dockClearance(studio.current != null),
        initialItems: charts ? _chartsCache[studio.backend] : null,
        onLoaded: charts
            ? (items) {
                if (items.isNotEmpty) _chartsCache[studio.backend] = items;
              }
            : null,
        read: () => charts ? api.charts() : api.recommendations(),
        empty: charts ? '暂无排行榜' : '暂无推荐歌单',
        tile: (list, index) => Builder(
          builder: (tile) => ShelfTile(
            key: ValueKey('online-playlist-${list.id}'),
            name: list.name,
            image: list.cover,
            trackCount: list.count,
            wrapArtwork: onOpen != null
                ? (_, art) =>
                      PlaylistAnchor(id: list.id, radius: 18, child: art)
                : (_, art) => PlaylistRouteArt(
                    tag: ('shelf', index, list.id),
                    child: art,
                  ),
            onOpen: onOpen != null
                ? () => onOpen!(list)
                : () => _openShelfPlaylist(tile, studio, list, (
                    'shelf',
                    index,
                    list.id,
                  )),
          ),
        ),
      ),
    );
  }
}

class CloudLikesPage extends StatefulWidget {
  const CloudLikesPage({super.key, required this.studio});
  final StudioController studio;
  @override
  State<CloudLikesPage> createState() => _CloudLikesPageState();
}

class _CloudLikesPageState extends State<CloudLikesPage> {
  final _entrance = TrackListEntrance();
  List<StudioTrack> songs = [];
  Object? error;
  bool busy = true, guest = false;
  int generation = 0;
  Future<void> load() async {
    final serial = ++generation;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final api = SocialApi(widget.studio.backend.runFeature),
          viewer = await api.me();
      if (!mounted || serial != generation) return;
      final incoming = viewer == null
          ? <StudioTrack>[]
          : await widget.studio.favoriteTracks(viewer.id);
      if (!mounted || serial != generation) return;
      guest = viewer == null;
      songs = incoming;
    } catch (failure) {
      if (mounted && serial == generation) error = failure;
    } finally {
      if (mounted && serial == generation) setState(() => busy = false);
    }
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.studio,
      builder: (context, _) {
        final visible = songs.where(widget.studio.liked).toList();
        // Keep the scroll view and its controls mounted during a refresh.
        // The initial load still needs a placeholder when no rows exist.
        final loading = busy && songs.isEmpty;
        final phase = loading
            ? 'loading'
            : error != null
            ? 'error'
            : guest
            ? 'guest'
            : visible.isEmpty
            ? 'empty'
            : 'songs';
        return softSwap(
          context,
          expand: true,
          child: CustomScrollView(
            key: ValueKey(phase),
            primary: false,
            physics: studioScrollPhysics(pullToRefresh: true),
            slivers: [
              GlassRefresh(onRefresh: load),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  12,
                  20,
                  dockClearance(widget.studio.current != null),
                ),
                sliver: loading || guest || error != null || visible.isEmpty
                    ? SliverToBoxAdapter(
                        child: loading
                            ? const TrackListSkeleton(count: 8)
                            : error != null
                            ? SocialNotice(socialError(error), onAction: load)
                            : guest
                            ? SocialNotice(
                                '登录后查看网易云喜欢',
                                label: '扫码登录',
                                onAction: () async {
                                  await openSocial(
                                    context,
                                    QrAccountPage(
                                      onAccountChanged:
                                          widget.studio.refreshAccount,
                                      call: widget.studio.backend.runFeature,
                                    ),
                                  );
                                  if (mounted) await load();
                                },
                              )
                            : const SocialNotice('还没有喜欢的歌曲'),
                      )
                    : _entrance.sliver(
                        itemCount: visible.length,
                        itemBuilder: (context, index) => softSwap(
                          context,
                          child: TrackRow(
                            key: ValueKey(visible[index].id),
                            track: visible[index],
                            order: index,
                            studio: widget.studio,
                            playlist: visible,
                            onlineArt: true,
                          ),
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
