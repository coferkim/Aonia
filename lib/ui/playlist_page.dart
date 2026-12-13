import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui show Image;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_selector/file_selector.dart';

import '../features/social.dart';
import '../studio/controller.dart';
import '../studio/song_download.dart';
import '../studio/track.dart';
import 'design.dart';
import 'download_widgets.dart';
import 'feature_layout.dart';
import 'glass_popover.dart';
import 'playlist_tools.dart';
import 'playlist_flight.dart';
import 'record_widgets.dart';
import 'search_control.dart';
import 'share_song.dart';
import 'sort_menu.dart';
import 'social_widgets.dart';

enum _SongOrder {
  original('歌单顺序'),
  title('歌曲名称'),
  artist('歌手'),
  duration('时长');

  const _SongOrder(this.label);
  final String label;
}

class SocialPlaylistPage extends StatefulWidget {
  const SocialPlaylistPage({
    super.key,
    required this.studio,
    required this.playlist,
    this.onBack,
    this.heroTag,
    this.preview,
    this.showHeading = true,
  });
  final StudioController studio;
  final SocialPlaylist playlist;
  final Object? heroTag;
  final ui.Image? preview;
  final VoidCallback? onBack;
  final bool showHeading;
  @override
  State<SocialPlaylistPage> createState() => _SocialPlaylistPageState();
}

class _SocialPlaylistPageState extends State<SocialPlaylistPage> {
  late final api = SocialApi(widget.studio.backend.runFeature);
  late Future<PlaylistContents> data = api.openPlaylist(widget.playlist);
  late TrackListEntrance _entrance;
  late final search = TextEditingController();
  final selected = <String>{};
  String query = '', message = '';
  _SongOrder order = _SongOrder.original;
  bool editing = false, busy = false, descending = false;
  bool? _subscribedOverride;

  @override
  void initState() {
    super.initState();
    _entrance = TrackListEntrance.playlist(embedded: widget.onBack != null);
    widget.studio.libraryRevision.addListener(reload);
  }

  @override
  void didUpdateWidget(SocialPlaylistPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playlist.id != widget.playlist.id) {
      _subscribedOverride = null;
      _entrance = TrackListEntrance.playlist(embedded: widget.onBack != null);
      data = api.openPlaylist(widget.playlist);
    }
  }

  @override
  void dispose() {
    widget.studio.libraryRevision.removeListener(reload);
    search.dispose();
    super.dispose();
  }

  void reload() => setState(() {
    data = api.openPlaylist(widget.playlist);
    selected.clear();
    editing = false;
  });
  Future<void> refresh() async {
    reload();
    await data.then<void>((_) {}, onError: (_) {});
  }

  List<StudioTrack> orderedTracks(List<StudioTrack> songs) {
    final result = songs.toList();
    if (order != _SongOrder.original) {
      final indices = {
        for (final (index, song) in result.indexed) song.id: index,
      };
      result.sort((left, right) {
        final diff = switch (order) {
          _SongOrder.title => left.title.toLowerCase().compareTo(
            right.title.toLowerCase(),
          ),
          _SongOrder.artist => left.artist.toLowerCase().compareTo(
            right.artist.toLowerCase(),
          ),
          _SongOrder.duration => left.duration.compareTo(right.duration),
          _ => 0,
        };
        return diff == 0
            ? indices[left.id]!.compareTo(indices[right.id]!)
            : descending
            ? -diff
            : diff;
      });
    }
    return descending && order == _SongOrder.original
        ? result.reversed.toList()
        : result;
  }

  void toggle(String id) => setState(() {
    if (!selected.remove(id)) selected.add(id);
  });

  Future<void> more(
    Rect anchor,
    SocialPlaylist list,
    List<StudioTrack> songs,
    String? uid,
  ) async {
    final canToggleSubscribe =
        !list.isLocal && uid != null && !list.writableBy(uid);
    var isSubscribed =
        _subscribedOverride ?? (list.subscribed || widget.playlist.subscribed);
    if (canToggleSubscribe && _subscribedOverride == null && !isSubscribed) {
      try {
        final lib = await widget.studio.library;
        isSubscribed = lib.lists.any((item) => item.id == list.id);
      } catch (_) {}
    }
    if (!mounted) return;
    final action = await glassPopover<String>(
      context,
      anchor,
      title: '歌单操作',
      width: 224,
      compact: true,
      builder: (context) => Column(
        children: [
          if (!list.isLocal)
            MenuLine(
              '分享歌单',
              CupertinoIcons.share,
              () => Navigator.pop(context, 'share'),
              compact: true,
            ),
          MenuLine(
            '批量编辑',
            CupertinoIcons.checkmark_alt_circle,
            () => Navigator.pop(context, 'edit'),
            compact: true,
          ),
          if (list.isLocal)
            MenuLine(
              '重命名歌单',
              CupertinoIcons.pencil,
              () => Navigator.pop(context, 'rename'),
              compact: true,
            ),
          if (canToggleSubscribe)
            MenuLine(
              isSubscribed ? '取消收藏歌单' : '收藏歌单',
              isSubscribed ? CupertinoIcons.heart_slash : CupertinoIcons.heart,
              () => Navigator.pop(
                context,
                isSubscribed ? 'unsubscribe' : 'subscribe',
              ),
              key: ValueKey(
                isSubscribed ? 'playlist-unsubscribe' : 'playlist-subscribe',
              ),
              destructive: isSubscribed,
              compact: true,
            ),
          if (list.isLocal || list.deletableBy(uid))
            MenuLine(
              '删除此歌单',
              CupertinoIcons.trash,
              () => Navigator.pop(context, 'delete'),
              destructive: true,
              compact: true,
            ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'share' && !list.isLocal) {
      await sharePlaylist(
        context,
        widget.studio,
        list,
        anchor: anchor,
        tracks: songs,
        onPublished: () => unawaited(refresh()),
      );
      return;
    }
    if (action == 'rename' && list.isLocal) {
      await renameLocalPlaylist(context, widget.studio, list, anchor);
      return;
    }
    if (action == 'edit') {
      setState(() {
        editing = true;
        selected.clear();
        message = '';
      });
    }
    if (action == 'subscribe') {
      final added = await subscribePlaylist(context, widget.studio, list);
      if (added && mounted) {
        setState(() => _subscribedOverride = true);
      }
      return;
    }
    if (action == 'unsubscribe') {
      final removed = await unsubscribePlaylist(context, widget.studio, list);
      if (removed && mounted) {
        setState(() => _subscribedOverride = false);
        if (widget.onBack != null) {
          widget.onBack!();
        } else {
          Navigator.maybePop(context);
        }
      }
      return;
    }
    if (action == 'delete') {
      final removed = list.isLocal
          ? await deleteLocalPlaylist(context, widget.studio, list)
          : uid != null &&
                await deletePlaylist(context, widget.studio, list, uid);
      if (removed && mounted) {
        if (widget.onBack != null) {
          widget.onBack!();
        } else {
          Navigator.maybePop(context);
        }
      }
    }
  }

  Future<void> batch(
    bool remove,
    SocialPlaylist list,
    List<StudioTrack> songs,
    String? uid, {
    Rect? anchor,
  }) async {
    final chosen = songs.where((song) => selected.contains(song.id)).toList();
    final accountRevision = widget.studio.accountRevision;
    if (busy || chosen.isEmpty) return;
    String? downloadLevel;
    if (!remove) {
      final box = context.findRenderObject() as RenderBox?;
      final rect =
          anchor ??
          (box == null
              ? const Rect.fromLTWH(200, 200, 1, 1)
              : Rect.fromCenter(
                  center: box.localToGlobal(box.size.center(Offset.zero)),
                  width: 1,
                  height: 1,
                ));
      downloadLevel = await pickDownloadQuality(
        context,
        widget.studio,
        rect,
        count: chosen.length,
      );
      if (!mounted || downloadLevel == null) return;
      widget.studio.preferredDownloadQuality = downloadLevel;
    }
    setState(() {
      busy = true;
      message = '';
    });
    try {
      if (remove) {
        if ((!list.isLocal && (uid == null || !list.writableBy(uid))) ||
            !await confirmFeature(
              context,
              '从「${list.name}」移除 ${chosen.length} 首歌曲',
            ) ||
            !mounted) {
          return;
        }
        if (list.isLocal) {
          final library = widget.studio.localLibrary;
          if (library == null) return;
          final pid = list.id.substring('local:playlist:'.length);
          var removed = 0;
          for (final song in chosen) {
            if (await library.removeFromPlaylist(pid, song.id)) removed++;
          }
          if (!mounted) return;
          message = '已从歌单移除 $removed 首';
          widget.studio.localLibraryChanged();
        } else {
          if (widget.studio.accountRevision != accountRevision) return;
          await api.removeSongs(list, uid!, chosen);
          if (!mounted) return;
          message = '已从歌单移除 ${chosen.length} 首';
          widget.studio.refreshLibrary();
        }
      } else {
        final configured = Platform.isAndroid
            ? null
            : widget.studio.downloadDirectory;
        final folder = Platform.isAndroid
            ? null
            : (configured != null && configured.isNotEmpty
                  ? configured
                  : await getDirectoryPath(confirmButtonText: '保存到此文件夹'));
        if (!mounted || (!Platform.isAndroid && folder == null)) return;
        if (folder != null) {
          await Directory(folder).create(recursive: true);
        }
        final cancelToken = widget.studio.beginDownload();
        final failures = <String>{};
        String? reason;
        var saved = 0;
        var cancelled = false;
        for (var i = 0; i < chosen.length; i++) {
          final song = chosen[i];
          if (!mounted || widget.studio.accountRevision != accountRevision) {
            return;
          }
          if (cancelToken.isCancelled) {
            cancelled = true;
            break;
          }
          try {
            await downloadSong(
              widget.studio,
              song,
              directory: folder == null ? null : Directory(folder),
              level: downloadLevel,
              cancelToken: cancelToken,
              batchIndex: i + 1,
              batchTotal: chosen.length,
              clearOnDismiss: i + 1 == chosen.length,
            );
            saved++;
          } on DownloadCancelled {
            cancelled = true;
            break;
          } catch (error) {
            failures.add(song.id);
            reason ??= socialError(error);
          }
        }
        if (mounted) {
          setState(() {
            selected
              ..clear()
              ..addAll(failures);
            editing = failures.isNotEmpty;
            message = cancelled
                ? '已取消批量下载（已完成 $saved/${chosen.length} 首）'
                : '${Platform.isAndroid ? '已下载' : '已保存'} $saved 首${failures.isEmpty ? '' : '，${failures.length} 首未下载：$reason'}';
          });
        }
      }
    } catch (error) {
      if (mounted) setState(() => message = socialError(error));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> removeTrack(
    SocialPlaylist list,
    StudioTrack song,
    String? uid,
    int revision,
  ) async {
    final studio = widget.studio;
    if (!mounted ||
        busy ||
        (!list.isLocal &&
            (uid == null ||
                studio.accountRevision != revision ||
                !list.writableBy(uid)))) {
      return;
    }
    setState(() => busy = true);
    try {
      if (!await confirmFeature(context, '从「${list.name}」移除《${song.title}》') ||
          !mounted) {
        return;
      }
      if (list.isLocal) {
        final library = studio.localLibrary;
        if (library == null) return;
        if (await library.removeFromPlaylist(
          list.id.substring('local:playlist:'.length),
          song.id,
        )) {
          studio.localLibraryChanged();
          studio.notifyUser('已从「${list.name}」移除《${song.title}》');
        }
        return;
      }
      final viewer = await studio.viewer;
      if (!mounted ||
          studio.accountRevision != revision ||
          viewer?.id != uid ||
          !list.writableBy(viewer?.id)) {
        return;
      }
      await api.removeSongs(list, uid!, [song]);
      if (studio.accountRevision != revision) return;
      studio.refreshLibrary();
      studio.notifyUser('已从「${list.name}」移除《${song.title}》');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<PlaylistContents>(
    key: ValueKey(widget.playlist.id),
    future: data,
    builder: (context, result) {
      final list = result.data?.list ?? widget.playlist,
          songs = result.data?.tracks ?? const <StudioTrack>[];
      final queue = orderedTracks(songs);
      final visible = query.isEmpty
              ? queue
              : queue
                    .where(
                      (song) => '${song.title}\n${song.artist}\n${song.album}'
                          .toLowerCase()
                          .contains(query),
                    )
                    .toList(),
          colors = palette(context),
          studio = widget.studio;
      final side = pageInset(MediaQuery.sizeOf(context).width);
      return FeatureFrame(
        name: '歌单',
        player: widget.onBack == null ? studio : null,
        showHeading: widget.showHeading,
        onBack: widget.onBack,
        child: FutureBuilder<SocialUser?>(
          future: studio.viewer,
          builder: (context, account) {
            final uid = account.data?.id;
            final revision = studio.accountRevision;
            final owner = (list.ownerName ?? '').isNotEmpty
                ? list.ownerName
                : list.owner == uid
                ? account.data?.name
                : null;
            return CustomScrollView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              slivers: [
                GlassRefresh(onRefresh: busy ? () async {} : refresh),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(side, 7, side, 0),
                  sliver: SliverLayoutBuilder(
                    builder: (context, constraints) => SliverList.list(
                      children: [
                        LayoutBuilder(
                          builder: (context, box) {
                            final wide = box.maxWidth >= 540;
                            final edge = wide
                                ? (box.maxWidth * .215).clamp(140.0, 168.0)
                                : (box.maxWidth * .28).clamp(76.0, 108.0);
                            final cover = PlaylistHeaderArt(
                              list: list,
                              fallback: widget.playlist.cover,
                              edge: edge,
                              heroTag: widget.heroTag,
                              preview: widget.preview,
                            );
                            final info = Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  list.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: type(
                                    wide ? 32 : 21,
                                    color: colors.ink,
                                    weight: FontWeight.w700,
                                  ),
                                ),
                                SizedBox(height: wide ? 9 : 5),
                                Text(
                                  [
                                    ?owner,
                                    '${list.count > 0 ? list.count : songs.length} 首',
                                    if (list.isPrivate) '私密歌单',
                                  ].join('  ·  '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: type(13, color: colors.muted),
                                ),
                                SizedBox(height: wide ? 18 : 8),
                                Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (wide)
                                      ActionPill(
                                        '播放全部',
                                        key: const ValueKey('playlist-play'),
                                        icon: CupertinoIcons.play_fill,
                                        primary: true,
                                        onTap: songs.isEmpty
                                            ? null
                                            : () => studio.play(
                                                queue.first,
                                                queue,
                                              ),
                                      )
                                    else
                                      RoundTool(
                                        key: const ValueKey('playlist-play'),
                                        label: '播放歌单',
                                        icon: CupertinoIcons.play_fill,
                                        fill: colors.ink,
                                        color: colors.paper,
                                        size: 39,
                                        iconSize: 16,
                                        onTap: songs.isEmpty
                                            ? null
                                            : () => studio.play(
                                                queue.first,
                                                queue,
                                              ),
                                      ),
                                    const SizedBox(width: 8),
                                    Builder(
                                      builder: (button) => RoundTool(
                                        key: const ValueKey('playlist-more'),
                                        label: '歌单操作',
                                        icon: CupertinoIcons.ellipsis,
                                        color: colors.muted,
                                        size: 39,
                                        onTap: busy
                                            ? null
                                            : () => more(
                                                anchorRect(button),
                                                list,
                                                songs,
                                                uid,
                                              ),
                                      ),
                                    ),
                                    if (!wide) ...[
                                      const SizedBox(width: 8),
                                      Builder(
                                        builder: (button) => RoundTool(
                                          key: const ValueKey('playlist-sort'),
                                          label:
                                              '排序：${order.label}，${descending ? '倒序' : '正序'}',
                                          icon: descending
                                              ? CupertinoIcons.sort_down
                                              : CupertinoIcons.sort_up,
                                          color: colors.muted,
                                          size: 39,
                                          onTap: () => sortTracks(button),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            );
                            return Padding(
                              padding: EdgeInsets.symmetric(
                                vertical: wide ? 10 : 6,
                              ),
                              child: Row(
                                children: [
                                  cover,
                                  SizedBox(width: wide ? 27 : 15),
                                  Expanded(child: info),
                                ],
                              ),
                            );
                          },
                        ),
                        SizedBox(
                          height: constraints.crossAxisExtent >= 540 ? 18 : 12,
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: SearchControl(
                                id: 'playlist-search',
                                hint: '在歌单中搜索',
                                controller: search,
                                onChanged: (value) => setState(
                                  () => query = value.trim().toLowerCase(),
                                ),
                              ),
                            ),
                            if (constraints.crossAxisExtent >= 540) ...[
                              const SizedBox(width: 8),
                              Builder(
                                builder: (button) => RoundTool(
                                  key: const ValueKey('playlist-sort'),
                                  label:
                                      '排序：${order.label}，${descending ? '倒序' : '正序'}',
                                  icon: descending
                                      ? CupertinoIcons.sort_down
                                      : CupertinoIcons.sort_up,
                                  color: colors.muted,
                                  onTap: () => sortTracks(button),
                                ),
                              ),
                            ],
                          ],
                        ),
                        reveal(
                          context,
                          !editing
                              ? null
                              : Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  children: [
                                    RoundTool(
                                      label: '选择所有可见歌曲',
                                      icon: CupertinoIcons.checkmark_circle,
                                      onTap: busy
                                          ? null
                                          : () => setState(() {
                                              final ids = visible.map(
                                                (song) => song.id,
                                              );
                                              if (ids.every(
                                                selected.contains,
                                              )) {
                                                selected.removeAll(ids);
                                              } else {
                                                selected.addAll(ids);
                                              }
                                            }),
                                    ),
                                    Text(
                                      '已选 ${selected.length}',
                                      style: mono(13),
                                    ),
                                    if (!list.isLocal)
                                      Builder(
                                        builder: (button) => RoundTool(
                                          key: const ValueKey('batch-download'),
                                          label: '批量下载',
                                          icon:
                                              CupertinoIcons.arrow_down_circle,
                                          onTap: busy || selected.isEmpty
                                              ? null
                                              : () => batch(
                                                  false,
                                                  list,
                                                  songs,
                                                  uid,
                                                  anchor: anchorRect(button),
                                                ),
                                        ),
                                      ),
                                    if (list.isLocal || list.writableBy(uid))
                                      RoundTool(
                                        key: const ValueKey('batch-remove'),
                                        label: '从歌单移除所选歌曲',
                                        icon: CupertinoIcons.trash,
                                        color: colors.error,
                                        onTap: busy || selected.isEmpty
                                            ? null
                                            : () =>
                                                  batch(true, list, songs, uid),
                                      ),
                                    RoundTool(
                                      label: '结束编辑',
                                      icon: CupertinoIcons.xmark,
                                      onTap: busy
                                          ? null
                                          : () => setState(() {
                                              editing = false;
                                              selected.clear();
                                            }),
                                    ),
                                  ],
                                ),
                        ),
                        reveal(
                          context,
                          message.isEmpty
                              ? null
                              : Text(
                                  message,
                                  style: type(14, color: colors.muted),
                                ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(side, 0, side, 0),
                  sliver: result.hasError
                      ? SliverToBoxAdapter(
                          child: SocialNotice(
                            socialError(result.error),
                            onAction: refresh,
                          ),
                        )
                      : !result.hasData &&
                            result.connectionState != ConnectionState.done
                      ? const SliverToBoxAdapter(
                          child: TrackListSkeleton(count: 8, numbered: true),
                        )
                      : visible.isEmpty
                      ? SliverToBoxAdapter(
                          child: SocialNotice(
                            query.isEmpty ? '歌单里还没有歌曲' : '没有匹配的歌曲',
                          ),
                        )
                      : _entrance.sliver(
                          itemCount: visible.length,
                          itemBuilder: (context, index) {
                            final song = visible[index];
                            final row = ListenableBuilder(
                              listenable: studio,
                              builder: (_, _) => TrackRow(
                                track: song,
                                onlineArt: true,
                                numbered: true,
                                order: index,
                                studio: studio,
                                playlist: queue,
                                removal:
                                    !busy &&
                                        (list.isLocal ||
                                            (uid != null &&
                                                account.connectionState ==
                                                    ConnectionState.done &&
                                                list.writableBy(uid)))
                                    ? (
                                        label: '从此歌单移除',
                                        run: () => removeTrack(
                                          list,
                                          song,
                                          uid,
                                          revision,
                                        ),
                                      )
                                    : null,
                              ),
                            );
                            return TrackSelection(
                              key: ValueKey(song.id),
                              title: song.title,
                              editing: editing,
                              checked: selected.contains(song.id),
                              onSelect: busy ? null : () => toggle(song.id),
                              child: row,
                            );
                          },
                        ),
                ),
                SliverToBoxAdapter(
                  child: ListenableBuilder(
                    listenable: studio,
                    builder: (_, _) => SizedBox(
                      height: widget.onBack == null
                          ? detailClearance(studio.current != null)
                          : dockClearance(studio.current != null),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      );
    },
  );

  Future<void> sortTracks(BuildContext button) async {
    final choice = await chooseSort(
      context,
      anchorRect(button),
      title: '曲目排序',
      field: order,
      descending: descending,
      labels: {for (final item in _SongOrder.values) item: item.label},
    );
    if (choice == null || !mounted) return;
    setState(() {
      order = choice.$1;
      descending = choice.$2;
    });
  }
}
