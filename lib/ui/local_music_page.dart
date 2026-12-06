import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_selector/file_selector.dart';

import '../library/local_music_library.dart';
import '../studio/controller.dart';
import '../studio/track.dart';
import 'design.dart';
import 'feature_layout.dart';
import 'record_widgets.dart';
import 'search_control.dart';

/// 本机曲库页：导入、搜索、红心收藏与播放，不依赖网易云登录。
class LocalMusicPage extends StatefulWidget {
  const LocalMusicPage({
    super.key,
    required this.studio,
    this.favorites = false,
    this.showHeading = true,
  });
  final StudioController studio;
  final bool favorites, showHeading;
  @override
  State<LocalMusicPage> createState() => _LocalMusicPageState();
}

class _LocalMusicPageState extends State<LocalMusicPage> {
  final search = TextEditingController();
  String query = '', message = '';
  late bool favoritesOnly = widget.favorites;
  bool busy = false;
  _GroupMode mode = _GroupMode.none;
  double scanFraction = 0;
  String scanName = '';
  final _expanded = <String>{};
  var _favoriteSnapshot = <String>{};
  List<StudioTrack>? _converted;
  List<LocalTrack>? _convertedFrom;

  List<StudioTrack> _tracksOf(List<LocalTrack> all) {
    if (identical(_convertedFrom, all)) return _converted!;
    _convertedFrom = all;
    return _converted = [
      for (final track in all) ?StudioTrack.fromCloud(track.song),
    ];
  }

  Future<List<LocalTrack>>? _data;

  LocalMusicLibrary? get library => widget.studio.localLibrary;

  @override
  void initState() {
    super.initState();
    widget.studio.libraryRevision.addListener(reload);
    widget.studio.addListener(_onFavoritesChanged);
    _favoriteSnapshot = Set.of(widget.studio.localFavoriteIds);
    _data = _load();
  }

  @override
  void dispose() {
    widget.studio.libraryRevision.removeListener(reload);
    widget.studio.removeListener(_onFavoritesChanged);
    search.dispose();
    super.dispose();
  }

  /// 本地喜欢页：红心变化后立刻重新过滤列表（取消喜欢立即消失）。
  void _onFavoritesChanged() {
    if (!favoritesOnly || !mounted) return;
    final ids = widget.studio.localFavoriteIds;
    if (ids.length == _favoriteSnapshot.length &&
        ids.containsAll(_favoriteSnapshot)) {
      return;
    }
    _favoriteSnapshot = Set.of(ids);
    reload();
  }

  Future<List<LocalTrack>> _load() async {
    final source = library;
    if (source == null) return [];
    return source.tracks(favoritesOnly: favoritesOnly);
  }

  void reload() => setState(() {
    _data = _load();
  });

  Future<void> scan() async {
    final source = library;
    if (source == null || busy) return;
    final path = await getDirectoryPath();
    if (path == null || !mounted) return;
    setState(() {
      busy = true;
      message = '正在查找音乐文件…';
    });
    var last = DateTime.now();
    try {
      final result = await source.scanDirectory(
        Directory(path),
        keepGoing: () => mounted,
        onProgress: (done, total, name) {
          if (!mounted ||
              DateTime.now().difference(last).inMilliseconds < 100) {
            return;
          }
          last = DateTime.now();
          setState(() {
            if (total == 0) {
              message = '正在查找音乐文件…已发现 $done 个';
              scanFraction = 0;
            } else {
              message = '正在扫描 $done/$total…';
              scanFraction = done / total;
            }
            scanName = name;
          });
        },
      );
      if (!mounted) return;
      message =
          '扫描完成：新增 ${result.added} 首'
          '${result.skipped == 0 ? '' : '，跳过 ${result.skipped} 个重复或不可读文件'}';
      widget.studio.localLibraryChanged();
      reload();
    } catch (error) {
      if (mounted) message = '扫描失败：$error';
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          scanFraction = 0;
          scanName = '';
        });
      }
    }
  }

  List<({String title, String artist, List<StudioTrack> songs})> _albums(
    List<StudioTrack> visible,
  ) {
    final groups = <String, List<StudioTrack>>{};
    for (final song in visible) {
      final title = song.album.trim().isEmpty ? '未命名专辑' : song.album.trim();
      (groups[title] ??= <StudioTrack>[]).add(song);
    }
    final keys = groups.keys.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return [
      for (final key in keys)
        (
          title: key,
          artist: groups[key]!
              .map((song) => song.artist.trim())
              .firstWhere((artist) => artist.isNotEmpty, orElse: () => ''),
          songs: groups[key]!,
        ),
    ];
  }

  List<
    ({
      String artist,
      int count,
      List<({String title, List<StudioTrack> songs})> albums,
    })
  >
  _artists(List<StudioTrack> visible) {
    String clean(String value, String fallback) {
      final trimmed = value.trim();
      return trimmed.isEmpty ? fallback : trimmed;
    }

    final groups = <String, Map<String, List<StudioTrack>>>{};
    for (final song in visible) {
      final artist = clean(song.artist, '未知作者');
      final album = clean(song.album, '未命名专辑');
      ((groups[artist] ??= {})[album] ??= <StudioTrack>[]).add(song);
    }
    int byName(String a, String b) =>
        a.toLowerCase().compareTo(b.toLowerCase());
    return [
      for (final artist in groups.keys.toList()..sort(byName))
        (
          artist: artist,
          count: groups[artist]!.values.fold(
            0,
            (sum, songs) => sum + songs.length,
          ),
          albums: [
            for (final album in groups[artist]!.keys.toList()..sort(byName))
              (title: album, songs: groups[artist]![album]!),
          ],
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context), studio = widget.studio;
    final side = pageInset(MediaQuery.sizeOf(context).width);
    return FeatureFrame(
      name: '本地音乐',
      player: studio,
      showHeading: widget.showHeading,
      child: FutureBuilder<List<LocalTrack>>(
        future: _data,
        builder: (context, result) {
          final all = result.data ?? const <LocalTrack>[];
          final tracks = _tracksOf(all);
          final visible = query.isEmpty
              ? tracks
              : tracks
                    .where(
                      (song) => '${song.title}\n${song.artist}\n${song.album}'
                          .toLowerCase()
                          .contains(query),
                    )
                    .toList();
          final List<({String title, String artist, List<StudioTrack> songs})>
          albums = mode == _GroupMode.album ? _albums(visible) : const [];
          final List<
            ({
              String artist,
              int count,
              List<({String title, List<StudioTrack> songs})> albums,
            })
          >
          artists = mode == _GroupMode.artist ? _artists(visible) : const [];
          return CustomScrollView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(side, 7, side, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: colors.surface.withValues(
                            alpha: colors.dark ? .31 : .61,
                          ),
                          border: Border.all(color: colors.rule),
                          borderRadius: BorderRadius.circular(23),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 66,
                              height: 66,
                              decoration: BoxDecoration(
                                color: colors.surface,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Icon(
                                favoritesOnly
                                    ? CupertinoIcons.heart_fill
                                    : CupertinoIcons.folder_fill,
                                color: colors.accent,
                                size: 26,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    favoritesOnly ? '我喜欢' : '本地音乐',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: type(22, weight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${all.length} 首',
                                    style: type(13, color: colors.muted),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      RoundTool(
                                        key: const ValueKey('local-play'),
                                        label: '播放全部',
                                        icon: CupertinoIcons.play_fill,
                                        fill: colors.ink,
                                        color: colors.paper,
                                        size: 36,
                                        iconSize: 15,
                                        onTap: visible.isEmpty
                                            ? null
                                            : () => studio.play(
                                                visible.first,
                                                visible,
                                              ),
                                      ),
                                      RoundTool(
                                        key: const ValueKey('local-shuffle'),
                                        label: '随机播放',
                                        icon: CupertinoIcons.shuffle,
                                        color: colors.muted,
                                        size: 36,
                                        iconSize: 15,
                                        onTap: visible.isEmpty
                                            ? null
                                            : () {
                                                studio.setMode(
                                                  QueueMode.shuffle,
                                                );
                                                studio.play(
                                                  visible.first,
                                                  visible,
                                                );
                                              },
                                      ),
                                      if (!widget.favorites) ...[
                                        RoundTool(
                                          key: const ValueKey('local-scan'),
                                          label: '扫描文件夹入库',
                                          icon:
                                              CupertinoIcons.folder_badge_plus,
                                          color: colors.muted,
                                          size: 36,
                                          iconSize: 15,
                                          onTap: busy ? null : scan,
                                        ),
                                        ActionPill(
                                          '我喜欢',
                                          selected: favoritesOnly,
                                          onTap: () => setState(
                                            () =>
                                                favoritesOnly = !favoritesOnly,
                                          ),
                                        ),
                                        ActionPill(
                                          '按专辑',
                                          selected: mode == _GroupMode.album,
                                          onTap: () => setState(
                                            () =>
                                                mode = mode == _GroupMode.album
                                                ? _GroupMode.none
                                                : _GroupMode.album,
                                          ),
                                        ),
                                        ActionPill(
                                          '按作者',
                                          selected: mode == _GroupMode.artist,
                                          onTap: () => setState(
                                            () =>
                                                mode = mode == _GroupMode.artist
                                                ? _GroupMode.none
                                                : _GroupMode.artist,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      SearchControl(
                        id: 'local-search',
                        hint: '在本机曲库中搜索',
                        controller: search,
                        onChanged: (value) =>
                            setState(() => query = value.trim().toLowerCase()),
                      ),
                      reveal(
                        context,
                        message.isEmpty && scanFraction == 0
                            ? null
                            : Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (message.isNotEmpty)
                                      Text(
                                        message,
                                        style: type(14, color: colors.muted),
                                      ),
                                    if (scanFraction > 0) ...[
                                      const SizedBox(height: 6),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(4),
                                        child: Stack(
                                          alignment: Alignment.centerLeft,
                                          children: [
                                            Container(
                                              height: 6,
                                              color: colors.rule,
                                            ),
                                            FractionallySizedBox(
                                              widthFactor: scanFraction,
                                              child: Container(
                                                height: 6,
                                                color: colors.accent,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (scanName.isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 4,
                                          ),
                                          child: Text(
                                            scanName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: type(
                                              12,
                                              color: colors.muted,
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
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(side, 6, side, 0),
                sliver: result.hasError
                    ? SliverToBoxAdapter(
                        child: EmptyShelf(
                          icon: CupertinoIcons.exclamationmark_triangle,
                          text: '本机曲库读取失败：${result.error}',
                          action: '重试',
                          onTap: reload,
                        ),
                      )
                    : result.connectionState != ConnectionState.done
                    ? const SliverToBoxAdapter(
                        child: TrackListSkeleton(count: 8, numbered: true),
                      )
                    : all.isEmpty
                    ? SliverToBoxAdapter(
                        child: EmptyShelf(
                          icon: CupertinoIcons.music_albums,
                          text: favoritesOnly
                              ? '还没有喜欢的本地歌曲，点歌行红心即可收藏'
                              : '还没有导入本地音乐，选择一个文件夹或整盘扫描入库',
                          action: favoritesOnly ? null : '扫描文件夹入库',
                          onTap: favoritesOnly ? null : scan,
                        ),
                      )
                    : visible.isEmpty
                    ? const SliverToBoxAdapter(
                        child: EmptyShelf(
                          icon: CupertinoIcons.search,
                          text: '没有匹配的歌曲',
                        ),
                      )
                    : mode == _GroupMode.album
                    ? SliverList.builder(
                        itemCount: albums.length,
                        itemBuilder: (context, groupIndex) {
                          final (title: title, artist: artist, songs: songs) =
                              albums[groupIndex];
                          final open = _expanded.contains('album:$title');
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              GestureDetector(
                                key: ValueKey('local-album-$title'),
                                behavior: HitTestBehavior.opaque,
                                onTap: () => setState(() {
                                  if (!_expanded.remove('album:$title')) {
                                    _expanded.add('album:$title');
                                  }
                                }),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    6,
                                    14,
                                    6,
                                    4,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        open
                                            ? CupertinoIcons.chevron_down
                                            : CupertinoIcons.chevron_right,
                                        size: 14,
                                        color: colors.muted,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: type(
                                                16,
                                                weight: FontWeight.w700,
                                              ),
                                            ),
                                            Text(
                                              artist.isEmpty
                                                  ? '${songs.length} 首'
                                                  : '$artist · ${songs.length} 首',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: type(
                                                12,
                                                color: colors.muted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      RoundTool(
                                        label: '播放专辑',
                                        icon: CupertinoIcons.play_fill,
                                        color: colors.muted,
                                        size: 32,
                                        iconSize: 14,
                                        onTap: () =>
                                            studio.play(songs.first, songs),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (open)
                                for (final (index, song) in songs.indexed)
                                  KeyedSubtree(
                                    key: ValueKey(song.id),
                                    child: ListenableBuilder(
                                      listenable: studio,
                                      builder: (_, _) => TrackRow(
                                        track: song,
                                        order: index,
                                        studio: studio,
                                        playlist: songs,
                                        numbered: true,
                                      ),
                                    ),
                                  ),
                            ],
                          );
                        },
                      )
                    : mode == _GroupMode.artist
                    ? SliverList.builder(
                        itemCount: artists.length,
                        itemBuilder: (context, groupIndex) {
                          final (artist: name, count: total, albums: discs) =
                              artists[groupIndex];
                          final open = _expanded.contains('artist:$name');
                          final all = [for (final disc in discs) ...disc.songs];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              GestureDetector(
                                key: ValueKey('local-artist-$name'),
                                behavior: HitTestBehavior.opaque,
                                onTap: () => setState(() {
                                  if (!_expanded.remove('artist:$name')) {
                                    _expanded.add('artist:$name');
                                  }
                                }),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    6,
                                    14,
                                    6,
                                    4,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        open
                                            ? CupertinoIcons.chevron_down
                                            : CupertinoIcons.chevron_right,
                                        size: 14,
                                        color: colors.muted,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: type(
                                                16,
                                                weight: FontWeight.w700,
                                              ),
                                            ),
                                            Text(
                                              '$total 首 · ${discs.length} 张专辑',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: type(
                                                12,
                                                color: colors.muted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      RoundTool(
                                        label: '播放作者',
                                        icon: CupertinoIcons.play_fill,
                                        color: colors.muted,
                                        size: 32,
                                        iconSize: 14,
                                        onTap: () =>
                                            studio.play(all.first, all),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (open)
                                for (final disc in discs)
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      GestureDetector(
                                        key: ValueKey(
                                          'local-artist-$name-${disc.title}',
                                        ),
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () => setState(() {
                                          final key =
                                              'artist:$name|album:${disc.title}';
                                          if (!_expanded.remove(key)) {
                                            _expanded.add(key);
                                          }
                                        }),
                                        child: Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            26,
                                            8,
                                            6,
                                            4,
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(
                                                _expanded.contains(
                                                      'artist:$name|album:${disc.title}',
                                                    )
                                                    ? CupertinoIcons
                                                          .chevron_down
                                                    : CupertinoIcons
                                                          .chevron_right,
                                                size: 12,
                                                color: colors.muted,
                                              ),
                                              const SizedBox(width: 6),
                                              Expanded(
                                                child: Text(
                                                  '${disc.title} · ${disc.songs.length} 首',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: type(
                                                    14,
                                                    weight: FontWeight.w600,
                                                    color: colors.muted,
                                                  ),
                                                ),
                                              ),
                                              RoundTool(
                                                label: '播放专辑',
                                                icon: CupertinoIcons.play_fill,
                                                color: colors.muted,
                                                size: 28,
                                                iconSize: 12,
                                                onTap: () => studio.play(
                                                  disc.songs.first,
                                                  disc.songs,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      if (_expanded.contains(
                                        'artist:$name|album:${disc.title}',
                                      ))
                                        for (final (index, song)
                                            in disc.songs.indexed)
                                          KeyedSubtree(
                                            key: ValueKey(song.id),
                                            child: ListenableBuilder(
                                              listenable: studio,
                                              builder: (_, _) => TrackRow(
                                                track: song,
                                                order: index,
                                                studio: studio,
                                                playlist: disc.songs,
                                                numbered: true,
                                              ),
                                            ),
                                          ),
                                    ],
                                  ),
                            ],
                          );
                        },
                      )
                    : SliverList.builder(
                        itemCount: visible.length,
                        itemBuilder: (context, index) {
                          final song = visible[index];
                          return KeyedSubtree(
                            key: ValueKey(song.id),
                            child: ListenableBuilder(
                              listenable: studio,
                              builder: (_, _) => TrackRow(
                                track: song,
                                order: index,
                                studio: studio,
                                playlist: visible,
                                numbered: true,
                              ),
                            ),
                          );
                        },
                      ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          );
        },
      ),
    );
  }
}

enum _GroupMode { none, album, artist }
