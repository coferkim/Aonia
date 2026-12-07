import 'package:cupertino_ui/cupertino_ui.dart';

import '../features/social.dart';
import '../studio/controller.dart';
import '../studio/track.dart';
import 'design.dart';
import 'feature_layout.dart';
import 'record_widgets.dart';
import 'recent_plays.dart';
import 'social_widgets.dart';

class ListeningArchive extends StatefulWidget {
  const ListeningArchive({
    super.key,
    required this.studio,
    required this.owner,
  });
  final StudioController studio;
  final String owner;
  @override
  State<ListeningArchive> createState() => _ListeningArchiveState();
}

class _ListeningArchiveState extends State<ListeningArchive> {
  late final api = SocialApi(widget.studio.backend.runFeature);
  late final int account;
  int mode = 0;
  @override
  void initState() {
    super.initState();
    account = widget.studio.accountRevision;
  }

  @override
  Widget build(BuildContext context) => FeatureFrame(
    name: '听歌档案',
    player: widget.studio,
    child: ValueListenableBuilder(
      valueListenable: widget.studio.libraryRevision,
      builder: (context, _, _) => account != widget.studio.accountRevision
          ? const Center(child: SocialNotice('账号已切换，请返回主页'))
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                  child: ModeSelector(
                    const ['听歌足迹', '唱片墙'],
                    mode,
                    (value) => setState(() => mode = value),
                  ),
                ),
                Expanded(
                  child: softSwap(
                    context,
                    expand: true,
                    child: switch (mode) {
                      0 => ListenableBuilder(
                        listenable: widget.studio,
                        builder: (context, _) => RecentPlays(
                          key: ValueKey(widget.owner),
                          studio: widget.studio,
                          uid: widget.owner,
                          dates: true,
                          bottom: detailClearance(
                            widget.studio.current != null,
                          ),
                        ),
                      ),
                      _ => _ArchiveSection<List<HeardAlbum>>(
                        key: const ValueKey('record-wall'),
                        load: api.records,
                        loading: const CoverGridSkeleton(
                          rows: 3,
                          caption: true,
                          scrollable: true,
                          padding: EdgeInsets.fromLTRB(20, 8, 20, 24),
                        ),
                        builder: (rows) => rows.isEmpty
                            ? const SocialNotice(
                                '暂无最近听过的专辑',
                                icon: CupertinoIcons.music_albums,
                              )
                            : LayoutBuilder(
                                builder: (context, box) {
                                  final columns = ((box.maxWidth - 26) / 156)
                                      .floor()
                                      .clamp(2, 5);
                                  final width =
                                      (box.maxWidth - 40 - (columns - 1) * 12) /
                                      columns;
                                  final caption =
                                      MediaQuery.textScalerOf(context)
                                          .scale(34) +
                                      22;
                                  return ListenableBuilder(
                                    listenable: widget.studio,
                                    builder: (context, _) => GridView.builder(
                                      padding: EdgeInsets.fromLTRB(
                                        20,
                                        8,
                                        20,
                                        detailClearance(
                                          widget.studio.current != null,
                                        ),
                                      ),
                                      gridDelegate:
                                          SliverGridDelegateWithFixedCrossAxisCount(
                                            crossAxisCount: columns,
                                            crossAxisSpacing: 12,
                                            mainAxisSpacing: 12,
                                            mainAxisExtent: width + caption,
                                          ),
                                      itemCount: rows.length,
                                      itemBuilder: (context, index) {
                                        final album = rows[index];
                                        return SpringTap(
                                          label: '打开专辑 ${album.name}',
                                          hint: false,
                                          onTap: () => openSocial(
                                            context,
                                            FeatureFrame(
                                              name: album.name,
                                              player: widget.studio,
                                              child: _ArchiveSection<List<StudioTrack>>(
                                                load: () =>
                                                    api.albumSongs(album.id),
                                                loading: const TrackListSkeleton(
                                                  count: 8,
                                                  scrollable: true,
                                                  padding: EdgeInsets.all(16),
                                                ),
                                                builder: (songs) => songs.isEmpty
                                                    ? const SocialNotice(
                                                        '专辑中暂无歌曲',
                                                      )
                                                    : ListenableBuilder(
                                                        listenable: widget.studio,
                                                        builder: (context, _) =>
                                                            ListView.builder(
                                                              padding:
                                                                  EdgeInsets.fromLTRB(
                                                                    16,
                                                                    16,
                                                                    16,
                                                                    detailClearance(
                                                                      widget
                                                                              .studio
                                                                              .current !=
                                                                          null,
                                                                    ),
                                                                  ),
                                                              itemCount:
                                                                  songs.length,
                                                              itemBuilder:
                                                                  (
                                                                    context,
                                                                    index,
                                                                  ) => TrackRow(
                                                                    track:
                                                                        songs[index],
                                                                    order: index,
                                                                    studio: widget
                                                                        .studio,
                                                                    playlist:
                                                                        songs,
                                                                    onlineArt:
                                                                        true,
                                                                  ),
                                                            ),
                                                      ),
                                              ),
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              SocialImage(
                                                album.cover,
                                                size: width,
                                                person: false,
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                album.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: type(
                                                  15,
                                                  weight: FontWeight.w700,
                                                ),
                                              ),
                                              Text(
                                                album.artist,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: type(
                                                  12,
                                                  color: palette(context).muted,
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                  );
                                },
                              ),
                      ),
                    },
                  ),
                ),
              ],
            ),
    ),
  );
}

class _ArchiveSection<T> extends StatefulWidget {
  const _ArchiveSection({
    super.key,
    required this.load,
    required this.builder,
    required this.loading,
  });
  final Future<T> Function() load;
  final Widget Function(T value) builder;
  final Widget loading;
  @override
  State<_ArchiveSection<T>> createState() => _ArchiveSectionState<T>();
}

class _ArchiveSectionState<T> extends State<_ArchiveSection<T>> {
  late Future<T> future = widget.load();
  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: future,
    builder: (context, result) => softSwap(
      context,
      expand: true,
      child: result.connectionState != ConnectionState.done
          ? widget.loading
          : result.hasError
          ? Center(
              child: SocialNotice(
                socialError(result.error),
                onAction: () => setState(() => future = widget.load()),
              ),
            )
          : KeyedSubtree(
              key: const ValueKey('archive-data'),
              child: widget.builder(result.data as T),
            ),
    ),
  );
}
