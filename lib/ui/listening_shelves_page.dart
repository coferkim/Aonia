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
                          padding: EdgeInsets.fromLTRB(side, 12, side, bottom),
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
  void refresh() => setState(() {
    preview = true;
    batch = widget.api.privateFm();
  });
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
                  18,
                  side,
                  dockClearance(studio.current != null),
                ),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 302),
                      child: LayoutBuilder(
                        builder: (context, box) {
                          final colors = palette(context);
                          final live =
                              !preview &&
                              studio.privateFm &&
                              studio.current != null;
                          final song = live ? studio.current! : tracks.first;
                          return TiltSurface(
                            key: const ValueKey('fm-card'),
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: colors.surface.withValues(alpha: .84),
                                borderRadius: BorderRadius.circular(30),
                                border: Border.all(
                                  color: colors.line.withValues(alpha: .55),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: colors.ink.withValues(alpha: .06),
                                    blurRadius: 20,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  softSwap(
                                    context,
                                    child: RecordArt(
                                      song,
                                      key: ValueKey(song.id),
                                      backend: studio.backend,
                                      online: true,
                                      size: (box.maxWidth - 34).clamp(0, 268),
                                      radius: 22,
                                    ),
                                  ),
                                  const SizedBox(height: 15),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          song.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: type(
                                            21,
                                            weight: FontWeight.w700,
                                          ),
                                        ),
                                        ArtistByline(song, studio, size: 14),
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            Icon(
                                              CupertinoIcons.heart_fill,
                                              color: colors.accent,
                                              size: 14,
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              '私人 FM',
                                              style: type(
                                                13,
                                                color: colors.muted,
                                              ),
                                            ),
                                            const Spacer(),
                                            RoundTool(
                                              label: live && studio.playing
                                                  ? '暂停'
                                                  : '播放',
                                              key: const ValueKey('fm-play'),
                                              icon: live && studio.playing
                                                  ? CupertinoIcons.pause_fill
                                                  : CupertinoIcons.play_fill,
                                              fill: palette(context).ink,
                                              color: palette(context).surface,
                                              size: 36,
                                              iconSize: 17,
                                              onTap: () async {
                                                if (live) {
                                                  await studio.toggle(
                                                    song,
                                                    studio.queue,
                                                    fm: true,
                                                  );
                                                } else {
                                                  await studio.play(
                                                    song,
                                                    tracks,
                                                    fm: true,
                                                  );
                                                }
                                                if (mounted &&
                                                    studio.privateFm &&
                                                    studio.current?.id ==
                                                        song.id) {
                                                  setState(
                                                    () => preview = false,
                                                  );
                                                }
                                              },
                                            ),
                                            const SizedBox(width: 6),
                                            RoundTool(
                                              label: '换一批',
                                              key: const ValueKey('fm-refresh'),
                                              icon: CupertinoIcons.refresh,
                                              size: 36,
                                              iconSize: 17,
                                              onTap:
                                                  snapshot.connectionState ==
                                                      ConnectionState.done
                                                  ? refresh
                                                  : null,
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
      );
    },
  );
}
