import 'dart:async';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_selector/file_selector.dart';

import '../features/service.dart';
import '../library/local_music_library.dart';
import '../library/native_audio.dart';
import '../studio/cloud_upload.dart';
import '../studio/controller.dart';
import '../studio/track.dart';
import 'design.dart';
import 'feature_layout.dart';
import 'frosted.dart';
import 'glass_popover.dart';
import 'playlist_tools.dart';
import 'record_widgets.dart';
import 'search_control.dart';
import 'social_widgets.dart' show TrackListEntrance, TrackSelection;
import 'sort_menu.dart';

/// 本机曲库页：文件导入、目录扫描、按专辑/歌手分组与离线播放。
class LocalMusicPage extends StatefulWidget {
  const LocalMusicPage({
    super.key,
    required this.studio,
    this.embedded = true,
    this.showHeading = true,
    this.initialTab = 0,
    this.pickAudio = selectAudioFiles,
  });

  final StudioController studio;
  final bool embedded;
  final bool showHeading;
  final int initialTab;
  final Future<List<AudioImport>> Function() pickAudio;

  @override
  State<LocalMusicPage> createState() => _LocalMusicPageState();
}

enum _LibraryWork { picking, scanning, importing, enriching, uploading, batching }

enum _LocalSongOrder {
  original('默认顺序'),
  title('歌曲名称'),
  artist('歌手'),
  duration('时长');

  const _LocalSongOrder(this.label);
  final String label;
}

class _LocalMusicPageState extends State<LocalMusicPage> {
  final _entrance = TrackListEntrance();
  static const _tabLabels = ['全部', '按专辑', '按歌手', '文件夹', '我喜欢'];

  final _search = TextEditingController();
  late int _tab = widget.initialTab.clamp(0, _tabLabels.length - 1);
  String _query = '', _message = '', _fileName = '';
  _LibraryWork? _work;
  bool get _scanning => _work == _LibraryWork.scanning;
  bool get _busy =>
      _scanning ||
      _work == _LibraryWork.importing ||
      _work == _LibraryWork.enriching ||
      _work == _LibraryWork.uploading ||
      _work == _LibraryWork.batching;
  bool _cancelRequested = false;
  bool _autoEnriched = false;
  bool _editing = false;
  bool _descending = false;
  _LocalSongOrder _order = _LocalSongOrder.original;
  double _progress = 0;
  final _expanded = <String>{};
  final _selected = <String>{};

  Future<({List<LocalTrack> tracks, List<LocalFolder> folders})>? _data;
  List<LocalTrack>? _convertedFrom;
  List<StudioTrack>? _converted;

  LocalMusicLibrary? get _library => widget.studio.localLibrary;

  @override
  void initState() {
    super.initState();
    widget.studio.libraryRevision.addListener(_reload);
    _data = _load();
  }

  @override
  void dispose() {
    widget.studio.libraryRevision.removeListener(_reload);
    _search.dispose();
    super.dispose();
  }

  Future<({List<LocalTrack> tracks, List<LocalFolder> folders})> _load() async {
    final source = _library;
    if (source == null) {
      return (tracks: const <LocalTrack>[], folders: const <LocalFolder>[]);
    }
    final tracks = await source.tracks();
    final folders = await source.folders();
    if (!_autoEnriched &&
        mounted &&
        tracks.any((track) => track.needsMetadataEnrichment)) {
      _autoEnriched = true;
      unawaited(widget.studio.enrichMissingLocalTracks());
    }
    return (tracks: tracks, folders: folders);
  }

  void _reload() => setState(() {
    _data = _load();
  });

  Future<void> _deleteTrack(StudioTrack song) async {
    final confirmed = await confirmFeature(
      context,
      '从本地音乐删除《${song.title}》',
      detail: '仅从本地曲库和本地歌单中移除，不会删除硬盘上的原音频文件。',
      submit: '删除',
    );
    if (!confirmed || !mounted) return;
    await widget.studio.deleteLocalTrack(song);
  }

  List<StudioTrack> _tracksOf(List<LocalTrack> all) {
    if (identical(_convertedFrom, all)) return _converted!;
    _convertedFrom = all;
    return _converted = [
      for (final track in all) ?StudioTrack.fromCloud(track.song),
    ];
  }

  void _cancelScan() {
    if (!_scanning || _cancelRequested) return;
    setState(() {
      _cancelRequested = true;
      _message = '正在停止扫描…';
    });
  }

  Future<void> _scan() async {
    final source = _library;
    if (source == null || _work != null) return;
    setState(() => _work = _LibraryWork.picking);
    try {
      final path = await getDirectoryPath(confirmButtonText: '扫描此文件夹');
      if (path == null || !mounted) return;
      setState(() {
        _work = _LibraryWork.scanning;
        _message = '正在查找音频文件…';
      });
      var last = DateTime.now();
      final result = await source.scanDirectory(
        Directory(path),
        keepGoing: () => mounted && !_cancelRequested,
        onProgress: (done, total, name) {
          if (!mounted ||
              _cancelRequested ||
              DateTime.now().difference(last).inMilliseconds < 90) {
            return;
          }
          last = DateTime.now();
          setState(() {
            if (total == 0) {
              _message = '正在查找音频文件…已发现 $done 个';
              _progress = 0;
            } else {
              _message = '正在扫描 $done / $total';
              _progress = (done / total).clamp(0.0, 1.0);
            }
            _fileName = name;
          });
        },
      );
      if (!mounted) return;
      _message = _cancelRequested
          ? '已停止扫描：已入库 ${result.added} 首'
          : '扫描完成：新增 ${result.added} 首'
                '${result.skipped == 0 ? '' : '，跳过 ${result.skipped} 个重复或不可读文件'}';
      widget.studio.localLibraryChanged();
      if (result.added > 0) {
        unawaited(widget.studio.enrichMissingLocalTracks());
      }
    } catch (error) {
      if (mounted) _message = '扫描失败：$error';
    } finally {
      _endWork();
    }
  }

  Future<void> _importFiles() async {
    final source = _library;
    if (source == null || _work != null) return;
    setState(() => _work = _LibraryWork.picking);
    try {
      final files = await widget.pickAudio();
      if (!mounted || files.isEmpty) return;
      setState(() => _work = _LibraryWork.importing);
      final result = await source.importAudioFiles(
        files,
        onProgress: (done, total, name) {
          if (!mounted) return;
          setState(() {
            _message = '正在导入 ${done + 1} / $total';
            _progress = done / total;
            _fileName = name;
          });
        },
      );
      if (!mounted) return;
      _message = [
        '已导入 ${result.added} 首',
        if (result.duplicates > 0) '${result.duplicates} 首已在曲库',
        if (result.failed > 0) '${result.failed} 首导入失败',
      ].join('，');
      widget.studio.localLibraryChanged();
      if (result.added > 0) {
        unawaited(widget.studio.enrichMissingLocalTracks());
      }
    } catch (error) {
      if (mounted) _message = '导入失败：$error';
    } finally {
      _endWork();
    }
  }

  Future<void> _enrichAll() async {
    if (_library == null || _work != null) return;
    setState(() {
      _work = _LibraryWork.enriching;
      _message = '正在匹配封面、作者与歌词…';
      _progress = 0;
      _fileName = '';
    });
    try {
      final matched = await widget.studio.enrichMissingLocalTracks(force: true);
      if (!mounted) return;
      _message = matched > 0 ? '已为 $matched 首歌曲补全封面、作者与歌词' : '未找到更多可匹配的歌曲信息';
    } catch (error) {
      if (mounted) _message = '匹配失败：$error';
    } finally {
      _endWork();
    }
  }

  void _endWork() {
    if (!mounted) return;
    setState(() {
      _work = null;
      _cancelRequested = false;
      _progress = 0;
      _fileName = '';
    });
  }

  void _toggleSelected(String id) {
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  List<StudioTrack> _orderedTracks(List<StudioTrack> songs) {
    final ordered = [...songs];
    if (_order == _LocalSongOrder.original) {
      return _descending ? ordered.reversed.toList() : ordered;
    }
    final index = {
      for (final (position, song) in songs.indexed) song.id: position,
    };
    ordered.sort((left, right) {
      final diff = switch (_order) {
        _LocalSongOrder.original => 0,
        _LocalSongOrder.title => left.title.toLowerCase().compareTo(
          right.title.toLowerCase(),
        ),
        _LocalSongOrder.artist => left.credit.toLowerCase().compareTo(
          right.credit.toLowerCase(),
        ),
        _LocalSongOrder.duration => left.duration.compareTo(right.duration),
      };
      if (diff != 0) return _descending ? -diff : diff;
      return index[left.id]!.compareTo(index[right.id]!);
    });
    return ordered;
  }

  Future<void> _sortTracks(BuildContext button) async {
    final choice = await chooseSort(
      context,
      anchorRect(button),
      title: '曲目排序',
      field: _order,
      descending: _descending,
      labels: {for (final item in _LocalSongOrder.values) item: item.label},
    );
    if (choice == null || !mounted) return;
    setState(() {
      _order = choice.$1;
      _descending = choice.$2;
    });
  }

  Future<void> _openMore(
    Rect anchor,
    List<StudioTrack> visible,
    bool canPlay,
  ) async {
    final action = await glassPopover<String>(
      context,
      anchor,
      title: '本地音乐',
      width: 236,
      compact: true,
      builder: (context) => Column(
        children: [
          if (_library != null)
            MenuLine(
              '导入音频文件',
              CupertinoIcons.arrow_down_doc,
              () => Navigator.pop(context, 'import'),
              key: const ValueKey('local-menu-import'),
              compact: true,
            ),
          if (_library != null)
            MenuLine(
              _scanning ? '停止扫描文件夹' : '扫描文件夹',
              _scanning
                  ? CupertinoIcons.stop_circle
                  : CupertinoIcons.folder_badge_plus,
              () => Navigator.pop(context, 'scan'),
              key: const ValueKey('local-menu-scan'),
              compact: true,
            ),
          if (_library != null && canPlay)
            MenuLine(
              '补全封面与歌词',
              CupertinoIcons.sparkles,
              () => Navigator.pop(context, 'enrich'),
              key: const ValueKey('local-menu-enrich'),
              compact: true,
            ),
          if (canPlay)
            MenuLine(
              '随机播放',
              CupertinoIcons.shuffle,
              () => Navigator.pop(context, 'shuffle'),
              key: const ValueKey('local-menu-shuffle'),
              compact: true,
            ),
          if (canPlay)
            MenuLine(
              _editing ? '结束批量管理' : '批量管理',
              CupertinoIcons.checkmark_circle,
              () => Navigator.pop(context, 'batch'),
              key: const ValueKey('local-menu-batch'),
              selected: _editing,
              compact: true,
            ),
        ],
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'import':
        await _importFiles();
      case 'scan':
        if (_scanning && !_cancelRequested) {
          _cancelScan();
        } else {
          await _scan();
        }
      case 'enrich':
        await _enrichAll();
      case 'shuffle':
        if (visible.isNotEmpty) {
          widget.studio.setMode(QueueMode.shuffle);
          await widget.studio.play(visible.first, visible);
        }
      case 'batch':
        setState(() {
          _editing = !_editing;
          _selected.clear();
        });
    }
  }

  Future<void> _batchPlayNext(List<StudioTrack> chosen) async {
    if (chosen.isEmpty || _work != null) return;
    if (widget.studio.together.room != null) {
      widget.studio.notifyUser('一起听房间暂不支持将本地音乐添加到下一首');
      return;
    }
    for (final song in chosen.reversed) {
      await widget.studio.playNext(song);
    }
    if (!mounted) return;
    setState(() {
      _editing = false;
      _selected.clear();
      _message = '已将 ${chosen.length} 首歌曲添加到下一首播放';
    });
  }

  Future<void> _batchToggleFavorite(List<StudioTrack> chosen) async {
    if (chosen.isEmpty || _work != null) return;
    final studio = widget.studio;
    final allLiked = chosen.every(studio.liked);
    setState(() {
      _work = _LibraryWork.batching;
      _message = allLiked ? '正在取消喜欢…' : '正在批量喜欢…';
    });
    try {
      var changed = 0;
      for (final song in chosen) {
        if (allLiked && studio.liked(song) ||
            !allLiked && !studio.liked(song)) {
          await studio.toggleFavorite(song);
          changed++;
        }
      }
      if (!mounted) return;
      _editing = false;
      _selected.clear();
      _message = allLiked ? '已取消喜欢 $changed 首歌曲' : '已喜欢 $changed 首歌曲';
    } finally {
      _endWork();
    }
  }

  Future<void> _batchAddToLocalPlaylist(
    Rect anchor,
    List<StudioTrack> chosen,
  ) async {
    final library = _library;
    if (library == null || chosen.isEmpty || _work != null) return;
    final playlists = await library.playlists();
    if (!mounted) return;
    final targetPid = await glassPopover<String>(
      context,
      anchor,
      title: '添加到本地歌单（${chosen.length} 首）',
      width: 248,
      compact: true,
      builder: (context) => Column(
        children: [
          for (final pl in playlists)
            MenuLine(
              pl.name,
              CupertinoIcons.music_note_list,
              () => Navigator.pop(context, pl.pid),
              compact: true,
            ),
          MenuLine(
            '新建本地歌单…',
            CupertinoIcons.plus_circle,
            () => Navigator.pop(context, '__new__'),
            compact: true,
          ),
        ],
      ),
    );
    if (!mounted || targetPid == null) return;
    String? pid = targetPid;
    if (pid == '__new__') {
      final created = await createLocalPlaylist(context, widget.studio, anchor);
      if (!mounted || created == null) return;
      pid = created.pid;
    }
    setState(() {
      _work = _LibraryWork.batching;
      _message = '正在添加到本地歌单…';
    });
    try {
      var added = 0;
      for (final song in chosen) {
        if (await library.addToPlaylist(pid, song.id)) added++;
      }
      if (!mounted) return;
      widget.studio.localLibraryChanged();
      _editing = false;
      _selected.clear();
      _message = added > 0 ? '已添加 $added 首到本地歌单' : '所选歌曲已在目标歌单中';
    } finally {
      _endWork();
    }
  }

  Future<void> _batchEnrich(List<StudioTrack> chosen) async {
    if (_library == null || chosen.isEmpty || _work != null) return;
    setState(() {
      _work = _LibraryWork.enriching;
      _message = '正在为 ${chosen.length} 首歌曲补全封面与歌词…';
      _progress = 0;
      _fileName = '';
    });
    try {
      final matched = await widget.studio.enrichLocalTracks(
        chosen,
        force: true,
      );
      if (!mounted) return;
      _editing = false;
      _selected.clear();
      _message = matched > 0
          ? '已为 $matched / ${chosen.length} 首歌曲补全封面、作者与歌词'
          : '未找到更多可匹配的歌曲信息';
    } catch (error) {
      if (mounted) _message = '匹配失败：$error';
    } finally {
      _endWork();
    }
  }

  Future<void> _batchUploadToCloud(List<StudioTrack> chosen) async {
    if (_library == null || chosen.isEmpty || _work != null) return;
    setState(() {
      _work = _LibraryWork.uploading;
      _message = '正在上传 ${chosen.length} 首歌曲到音乐云盘…';
      _progress = 0;
      _fileName = '';
    });
    try {
      final summary = await uploadLocalTracksToCloud(
        widget.studio,
        chosen,
        onProgress: (done, total, name) {
          if (!mounted) return;
          setState(() {
            _progress = total > 0 ? done / total : 0;
            _fileName = name;
            _message = done < total
                ? '正在上传到音乐云盘（${done + 1}/$total）…'
                : '正在同步音乐云盘…';
          });
        },
      );
      if (!mounted) return;
      final message = summary.describe();
      widget.studio.notifyUser(message);
      _editing = false;
      _selected.clear();
      _message = message;
    } catch (error) {
      if (!mounted) return;
      final message = error is FeatureFailure
          ? error.message
          : '上传到云盘失败，请稍后重试';
      widget.studio.notifyUser(message);
      _message = message;
    } finally {
      _endWork();
    }
  }

  Future<void> _batchDelete(List<StudioTrack> chosen) async {
    if (chosen.isEmpty || _work != null) return;
    final confirmed = await confirmFeature(
      context,
      '从本地音乐删除 ${chosen.length} 首歌曲',
      detail: '仅从本地曲库和本地歌单中移除，不会删除硬盘上的原音频文件。',
      submit: '删除',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _work = _LibraryWork.batching;
      _message = '正在移除所选歌曲…';
    });
    try {
      final removed = await widget.studio.deleteLocalTracks(chosen);
      if (!mounted) return;
      _editing = false;
      _selected.clear();
      _message = '已从本地音乐移除 $removed 首歌曲';
    } finally {
      _endWork();
    }
  }

  Future<LocalFolder?> _promptCreateFolder(Rect anchor) async {
    final library = _library;
    if (library == null) return null;
    var draft = '';
    final name = await glassPopover<String>(
      context,
      anchor,
      title: '新建文件夹',
      builder: (context) => StatefulBuilder(
        builder: (context, update) => Column(
          children: [
            GlassInput(
              key: const ValueKey('local-folder-name-input'),
              placeholder: '文件夹名称',
              decoration: fieldDecoration(context),
              onChanged: (value) => update(() => draft = value),
              onSubmitted: (value) {
                if (value.trim().isNotEmpty) {
                  Navigator.pop(context, value.trim());
                }
              },
            ),
            const SizedBox(height: 10),
            ActionPill(
              '创建',
              key: const ValueKey('local-folder-name-submit'),
              primary: true,
              onTap: draft.trim().isEmpty
                  ? null
                  : () => Navigator.pop(context, draft.trim()),
            ),
          ],
        ),
      ),
    );
    if (!mounted || name == null || name.trim().isEmpty) return null;
    final created = await library.createFolder(name);
    if (!mounted) return created;
    widget.studio.localLibraryChanged();
    setState(() {
      _expanded.add('folder:custom:${created.fid}');
      _message = '已新建文件夹「${created.name}」';
    });
    return created;
  }

  Future<void> _renameFolder(Rect anchor, _LocalFolderGroup folder) async {
    final library = _library;
    final fid = folder.fid;
    if (library == null || fid == null) return;
    final controller = TextEditingController(text: folder.name);
    var draft = folder.name;
    try {
      final nextName = await glassPopover<String>(
        context,
        anchor,
        title: '重命名文件夹',
        builder: (context) => StatefulBuilder(
          builder: (context, update) => Column(
            children: [
              GlassInput(
                controller: controller,
                placeholder: '文件夹名称',
                decoration: fieldDecoration(context),
                onChanged: (value) => update(() => draft = value),
                onSubmitted: (value) {
                  if (value.trim().isNotEmpty) {
                    Navigator.pop(context, value.trim());
                  }
                },
              ),
              const SizedBox(height: 10),
              ActionPill(
                '保存',
                primary: true,
                onTap: draft.trim().isEmpty
                    ? null
                    : () => Navigator.pop(context, draft.trim()),
              ),
            ],
          ),
        ),
      );
      if (!mounted || nextName == null || nextName.trim().isEmpty) return;
      if (await library.renameFolder(fid, nextName)) {
        widget.studio.localLibraryChanged();
        if (mounted) setState(() => _message = '已重命名为「${nextName.trim()}」');
      }
    } finally {
      controller.dispose();
    }
  }

  Future<void> _deleteFolder(_LocalFolderGroup folder) async {
    final library = _library;
    final fid = folder.fid;
    if (library == null || fid == null) return;
    final confirmed = await confirmFeature(
      context,
      '删除文件夹「${folder.name}」',
      detail: '仅删除此分组文件夹，不会删除歌曲或硬盘上的原音频文件。',
      submit: '删除',
    );
    if (!confirmed || !mounted) return;
    if (await library.deleteFolder(fid)) {
      widget.studio.localLibraryChanged();
      if (mounted) setState(() => _message = '已删除文件夹「${folder.name}」');
    }
  }

  Future<void> _batchAddToFolder(Rect anchor, List<StudioTrack> chosen) async {
    final library = _library;
    if (library == null || chosen.isEmpty || _work != null) return;
    final folders = await library.folders();
    if (!mounted) return;
    final targetFid = await glassPopover<String>(
      context,
      anchor,
      title: '添加到文件夹（${chosen.length} 首）',
      width: 248,
      compact: true,
      builder: (context) => Column(
        children: [
          for (final folder in folders)
            MenuLine(
              folder.name,
              CupertinoIcons.folder,
              () => Navigator.pop(context, folder.fid),
              compact: true,
            ),
          MenuLine(
            '新建文件夹…',
            CupertinoIcons.folder_badge_plus,
            () => Navigator.pop(context, '__new__'),
            compact: true,
          ),
        ],
      ),
    );
    if (!mounted || targetFid == null) return;
    String? fid = targetFid;
    if (fid == '__new__') {
      final created = await _promptCreateFolder(anchor);
      if (!mounted || created == null) return;
      fid = created.fid;
    }
    setState(() {
      _work = _LibraryWork.batching;
      _message = '正在添加到文件夹…';
    });
    try {
      final added = await library.addTracksToFolder(
        fid,
        chosen.map((song) => song.id),
      );
      if (!mounted) return;
      widget.studio.localLibraryChanged();
      _editing = false;
      _selected.clear();
      _message = added > 0 ? '已添加 $added 首到文件夹' : '所选歌曲已在目标文件夹中';
    } finally {
      _endWork();
    }
  }

  Future<void> _uploadFolderToCloud(_LocalFolderGroup folder) async {
    if (_library == null || folder.songs.isEmpty || _work != null) return;
    final confirmed = await confirmFeature(
      context,
      '上传文件夹「${folder.name}」到云盘',
      detail: '将依次上传该文件夹内的 ${folder.songs.length} 首歌曲到当前账号的音乐云盘。',
      submit: '上传全部',
    );
    if (!confirmed || !mounted) return;
    await _batchUploadToCloud(folder.songs);
  }

  Future<void> _openFolderMenu(Rect anchor, _LocalFolderGroup folder) async {
    final action = await glassPopover<String>(
      context,
      anchor,
      title: folder.name,
      width: 236,
      compact: true,
      builder: (context) => Column(
        children: [
          if (folder.songs.isNotEmpty)
            MenuLine(
              '上传整个文件夹到云盘（${folder.songs.length} 首）',
              CupertinoIcons.cloud_upload,
              () => Navigator.pop(context, 'upload'),
              compact: true,
            ),
          if (folder.songs.isNotEmpty)
            MenuLine(
              '播放文件夹',
              CupertinoIcons.play_fill,
              () => Navigator.pop(context, 'play'),
              compact: true,
            ),
          if (folder.songs.isNotEmpty)
            MenuLine(
              '批量选中文件夹内歌曲',
              CupertinoIcons.checkmark_circle,
              () => Navigator.pop(context, 'select'),
              compact: true,
            ),
          if (folder.isCustom)
            MenuLine(
              '重命名文件夹',
              CupertinoIcons.pencil,
              () => Navigator.pop(context, 'rename'),
              compact: true,
            ),
          if (folder.isCustom)
            MenuLine(
              '删除文件夹',
              CupertinoIcons.trash,
              () => Navigator.pop(context, 'delete'),
              compact: true,
            ),
        ],
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'upload':
        await _uploadFolderToCloud(folder);
      case 'play':
        if (folder.songs.isNotEmpty) {
          await widget.studio.play(folder.songs.first, folder.songs);
        }
      case 'select':
        setState(() {
          _editing = true;
          _expanded.add(folder.key);
          _selected.addAll(folder.songs.map((song) => song.id));
        });
      case 'rename':
        await _renameFolder(anchor, folder);
      case 'delete':
        await _deleteFolder(folder);
    }
  }

  Future<void> _removeFromFolder(String fid, StudioTrack song) async {
    final library = _library;
    if (library == null) return;
    if (await library.removeFromFolder(fid, song.id)) {
      widget.studio.localLibraryChanged();
      if (mounted) setState(() => _message = '已将《${song.title}》移出文件夹');
    }
  }

  Widget _selectableRow(
    BuildContext context,
    StudioTrack song,
    int order,
    List<StudioTrack> playlist, {
    String? customFolderId,
  }) {
    final row = TrackRow(
      track: song,
      order: order,
      studio: widget.studio,
      playlist: playlist,
      numbered: true,
      removal: customFolderId != null
          ? (
              label: '移出此文件夹',
              run: () => _removeFromFolder(customFolderId, song),
            )
          : (label: '从本地音乐删除', run: () => _deleteTrack(song)),
    );
    return TrackSelection(
      key: ValueKey(
        customFolderId == null ? song.id : '$customFolderId:${song.id}',
      ),
      selectionKey: ValueKey('local-select-${song.id}'),
      title: song.title,
      editing: _editing,
      checked: _selected.contains(song.id),
      onSelect: _busy ? null : () => _toggleSelected(song.id),
      child: row,
    );
  }

  static String _directoryLabel(String dirPath) {
    final cleaned = dirPath.replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');
    if (cleaned.isEmpty) return '根目录';
    final slash = cleaned.lastIndexOf('/');
    return slash >= 0 ? cleaned.substring(slash + 1) : cleaned;
  }

  List<_LocalFolderGroup> _foldersOf(
    List<LocalTrack> allLocal,
    List<StudioTrack> visible,
    List<LocalFolder> customFolders,
  ) {
    final byId = {for (final song in visible) song.id: song};
    final localById = {for (final track in allLocal) track.id: track};
    final groups = <_LocalFolderGroup>[];

    for (final folder in customFolders) {
      final songs = <StudioTrack>[
        for (final digest in folder.digests) ?byId['local:$digest'],
      ];
      if (_query.isNotEmpty &&
          songs.isEmpty &&
          !folder.name.toLowerCase().contains(_query)) {
        continue;
      }
      groups.add(
        _LocalFolderGroup(
          key: 'folder:custom:${folder.fid}',
          fid: folder.fid,
          name: folder.name,
          subtitle: '自定义文件夹 · ${songs.length} 首',
          isCustom: true,
          songs: songs,
        ),
      );
    }

    final diskGroups = <String, List<StudioTrack>>{};
    final imported = <StudioTrack>[];
    for (final song in visible) {
      final local = localById[song.id];
      final source = local?.source.trim() ?? '';
      if (source.isEmpty) {
        imported.add(song);
      } else {
        final dirPath = File(source).parent.path;
        (diskGroups[dirPath] ??= <StudioTrack>[]).add(song);
      }
    }

    final sortedDirs = diskGroups.keys.toList()
      ..sort(
        (a, b) => _directoryLabel(
          a,
        ).toLowerCase().compareTo(_directoryLabel(b).toLowerCase()),
      );
    for (final dirPath in sortedDirs) {
      final songs = diskGroups[dirPath]!;
      final label = _directoryLabel(dirPath);
      groups.add(
        _LocalFolderGroup(
          key: 'folder:dir:$dirPath',
          name: label,
          subtitle: '${songs.length} 首 · $dirPath',
          isCustom: false,
          songs: songs,
        ),
      );
    }
    if (imported.isNotEmpty) {
      groups.add(
        _LocalFolderGroup(
          key: 'folder:imported',
          name: '已导入音频',
          subtitle: '${imported.length} 首 · 应用托管曲库',
          isCustom: false,
          songs: imported,
        ),
      );
    }
    return groups;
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
      final artist = clean(song.artist, '未知歌手');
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

  Widget _buildContent(BuildContext context) {
    final studio = widget.studio;
    final side = pageInset(MediaQuery.sizeOf(context).width);
    return ListenableBuilder(
      listenable: studio,
      builder: (context, _) => FutureBuilder<
        ({List<LocalTrack> tracks, List<LocalFolder> folders})
      >(
        future: _data,
        builder: (context, result) {
          final allLocal = result.data?.tracks ?? const <LocalTrack>[];
          final customFolders = result.data?.folders ?? const <LocalFolder>[];
          final allTracks = _tracksOf(allLocal);
          final foldersTab = _tab == 3;
          final favoritesOnly = _tab == 4;
          final scoped = _orderedTracks(
            favoritesOnly
                ? allTracks.where(studio.liked).toList(growable: false)
                : allTracks,
          );
          final visible = _query.isEmpty
              ? scoped
              : scoped
                    .where(
                      (song) => '${song.title}\n${song.artist}\n${song.album}'
                          .toLowerCase()
                          .contains(_query),
                    )
                    .toList(growable: false);
          final chosen = [
            for (final song in visible)
              if (_selected.contains(song.id)) song,
          ];
          final albumCount = allTracks
              .map((s) => s.album.trim())
              .where((s) => s.isNotEmpty)
              .toSet()
              .length;
          final artistCount = allTracks
              .map((s) => s.artist.trim())
              .where((s) => s.isNotEmpty)
              .toSet()
              .length;
          final List<({String title, String artist, List<StudioTrack> songs})>
          albums = _tab == 1 ? _albums(visible) : const [];
          final List<
            ({
              String artist,
              int count,
              List<({String title, List<StudioTrack> songs})> albums,
            })
          >
          artists = _tab == 2 ? _artists(visible) : const [];
          final List<_LocalFolderGroup> folderGroups = foldersTab
              ? _foldersOf(allLocal, visible, customFolders)
              : const [];
          final bottom = widget.embedded
              ? dockClearance(studio.current != null)
              : detailClearance(studio.current != null);

          return CustomScrollView(
            physics: studioScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(side, 8, side, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.embedded && widget.showHeading)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Semantics(
                            header: true,
                            child: Text(
                              '本地音乐',
                              style: type(28, weight: FontWeight.w700),
                            ),
                          ),
                        ),
                      _HeroCard(
                        studio: studio,
                        favoritesOnly: favoritesOnly,
                        previewTrack:
                            visible.firstOrNull ?? allTracks.firstOrNull,
                        trackCount: scoped.length,
                        albumCount: albumCount,
                        artistCount: artistCount,
                        scanning: _scanning,
                        canPlay: visible.isNotEmpty,
                        canManage: _library != null || visible.isNotEmpty,
                        orderLabel: _order.label,
                        descending: _descending,
                        onPlayAll: () => studio.play(visible.first, visible),
                        onMore: (anchor) =>
                            _openMore(anchor, visible, visible.isNotEmpty),
                        onStopScan: _scanning && !_cancelRequested
                            ? _cancelScan
                            : null,
                        onSort: _sortTracks,
                      ),
                      const SizedBox(height: 14),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: ModeSelector(
                          _tabLabels,
                          _tab,
                          (next) => setState(() {
                            _tab = next;
                            _selected.clear();
                          }),
                        ),
                      ),
                      const SizedBox(height: 10),
                      LayoutBuilder(
                        builder: (context, bounds) {
                          final colors = palette(context);
                          return Row(
                            children: [
                              Expanded(
                                child: SearchControl(
                                  id: 'local-search',
                                  hint: '搜索本地歌曲、歌手或专辑',
                                  controller: _search,
                                  onChanged: (value) => setState(
                                    () => _query = value.trim().toLowerCase(),
                                  ),
                                ),
                              ),
                              if (visible.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                RoundTool(
                                  key: const ValueKey('local-batch-toggle'),
                                  label: _editing ? '结束批量管理' : '批量管理',
                                  icon: _editing
                                      ? CupertinoIcons.checkmark_circle_fill
                                      : CupertinoIcons.checkmark_circle,
                                  color: _editing
                                      ? colors.accent
                                      : colors.muted,
                                  onTap: _busy
                                      ? null
                                      : () => setState(() {
                                          _editing = !_editing;
                                          _selected.clear();
                                        }),
                                ),
                              ],
                              if (bounds.maxWidth >= 540) ...[
                                const SizedBox(width: 6),
                                Builder(
                                  builder: (button) => RoundTool(
                                    key: const ValueKey('local-sort'),
                                    label:
                                        '排序：${_order.label}，${_descending ? '倒序' : '正序'}',
                                    icon: _descending
                                        ? CupertinoIcons.sort_down
                                        : CupertinoIcons.sort_up,
                                    color: colors.muted,
                                    onTap: () => _sortTracks(button),
                                  ),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                      reveal(
                        context,
                        !_editing
                            ? null
                            : Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    RoundTool(
                                      key: const ValueKey(
                                        'local-batch-select-all',
                                      ),
                                      label: '选择所有可见歌曲',
                                      icon: CupertinoIcons.checkmark_circle,
                                      onTap: _busy
                                          ? null
                                          : () => setState(() {
                                              final ids = visible.map(
                                                (song) => song.id,
                                              );
                                              if (ids.every(
                                                _selected.contains,
                                              )) {
                                                _selected.removeAll(ids);
                                              } else {
                                                _selected.addAll(ids);
                                              }
                                            }),
                                    ),
                                    Text(
                                      '已选 ${chosen.length}',
                                      style: mono(13),
                                    ),
                                    RoundTool(
                                      key: const ValueKey(
                                        'local-batch-play-next',
                                      ),
                                      label: '批量添加到下一首',
                                      icon: CupertinoIcons.text_insert,
                                      onTap: _busy || chosen.isEmpty
                                          ? null
                                          : () => _batchPlayNext(chosen),
                                    ),
                                    RoundTool(
                                      key: const ValueKey('local-batch-like'),
                                      label: '批量喜欢',
                                      icon:
                                          chosen.isNotEmpty &&
                                              chosen.every(studio.liked)
                                          ? CupertinoIcons.heart_fill
                                          : CupertinoIcons.heart,
                                      color:
                                          chosen.isNotEmpty &&
                                              chosen.every(studio.liked)
                                          ? palette(context).accent
                                          : null,
                                      onTap: _busy || chosen.isEmpty
                                          ? null
                                          : () => _batchToggleFavorite(chosen),
                                    ),
                                    if (_library != null)
                                      Builder(
                                        builder: (button) => RoundTool(
                                          key: const ValueKey(
                                            'local-batch-folder',
                                          ),
                                          label: '批量添加到文件夹',
                                          icon: CupertinoIcons.folder_fill,
                                          onTap: _busy || chosen.isEmpty
                                              ? null
                                              : () => _batchAddToFolder(
                                                  anchorRect(button),
                                                  chosen,
                                                ),
                                        ),
                                      ),
                                    if (_library != null)
                                      Builder(
                                        builder: (button) => RoundTool(
                                          key: const ValueKey(
                                            'local-batch-playlist',
                                          ),
                                          label: '批量添加到本地歌单',
                                          icon:
                                              CupertinoIcons.folder_badge_plus,
                                          onTap: _busy || chosen.isEmpty
                                              ? null
                                              : () => _batchAddToLocalPlaylist(
                                                  anchorRect(button),
                                                  chosen,
                                                ),
                                        ),
                                      ),
                                    if (_library != null)
                                      RoundTool(
                                        key: const ValueKey(
                                          'local-batch-enrich',
                                        ),
                                        label: '批量补全信息',
                                        icon: CupertinoIcons.sparkles,
                                        onTap: _busy || chosen.isEmpty
                                            ? null
                                            : () => _batchEnrich(chosen),
                                      ),
                                    if (_library != null)
                                      RoundTool(
                                        key: const ValueKey(
                                          'local-batch-cloud-upload',
                                        ),
                                        label: '批量上传到云盘',
                                        icon: CupertinoIcons.cloud_upload,
                                        onTap: _busy || chosen.isEmpty
                                            ? null
                                            : () => _batchUploadToCloud(chosen),
                                      ),
                                    RoundTool(
                                      key: const ValueKey('local-batch-delete'),
                                      label: '批量删除所选歌曲',
                                      icon: CupertinoIcons.trash,
                                      color: palette(context).error,
                                      onTap: _busy || chosen.isEmpty
                                          ? null
                                          : () => _batchDelete(chosen),
                                    ),
                                    RoundTool(
                                      key: const ValueKey('local-batch-close'),
                                      label: '结束批量管理',
                                      icon: CupertinoIcons.xmark,
                                      onTap: _busy
                                          ? null
                                          : () => setState(() {
                                              _editing = false;
                                              _selected.clear();
                                            }),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                      reveal(
                        context,
                        !foldersTab || _library == null
                            ? null
                            : Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    ActionPill(
                                      '扫描文件夹',
                                      key: const ValueKey('local-folder-scan'),
                                      icon: CupertinoIcons.folder_badge_plus,
                                      onTap: _work != null ? null : _scan,
                                    ),
                                    Builder(
                                      builder: (button) => ActionPill(
                                        '新建文件夹',
                                        key: const ValueKey(
                                          'local-folder-create',
                                        ),
                                        icon: CupertinoIcons.plus_circle,
                                        onTap: _work != null
                                            ? null
                                            : () => _promptCreateFolder(
                                                anchorRect(button),
                                              ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                      reveal(
                        context,
                        !_busy && _message.isEmpty
                            ? null
                            : Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: _LibraryStatusBanner(
                                  busy: _busy,
                                  message: _message,
                                  fraction: _progress,
                                  fileName: _fileName,
                                  onDismiss: _busy
                                      ? null
                                      : () => setState(() => _message = ''),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(side, 10, side, bottom),
                sliver: result.hasError
                    ? SliverToBoxAdapter(
                        child: EmptyShelf(
                          icon: CupertinoIcons.exclamationmark_triangle,
                          text: '本机曲库读取失败：${result.error}',
                          action: '重试',
                          onTap: _reload,
                        ),
                      )
                    : result.connectionState != ConnectionState.done
                    ? const SliverToBoxAdapter(
                        child: TrackListSkeleton(count: 8, numbered: true),
                      )
                    : foldersTab
                    ? folderGroups.isEmpty
                        ? SliverToBoxAdapter(
                            child: EmptyShelf(
                              icon: CupertinoIcons.folder,
                              text: _query.isNotEmpty
                                  ? '没有匹配的文件夹'
                                  : '扫描磁盘文件夹或新建本地文件夹，即可整目录一键上传到云盘',
                              action: _query.isNotEmpty || _library == null
                                  ? null
                                  : '扫描文件夹',
                              onTap: _query.isNotEmpty || _library == null
                                  ? null
                                  : _scan,
                            ),
                          )
                        : SliverList.builder(
                            itemCount: folderGroups.length,
                            itemBuilder: (context, index) {
                              final folder = folderGroups[index];
                              final open = _expanded.contains(folder.key);
                              final colors = palette(context);
                              return _LocalGroupCard(
                                key: ValueKey(folder.key),
                                studio: studio,
                                title: folder.name,
                                subtitle: folder.subtitle,
                                coverTrack: folder.songs.firstOrNull,
                                circularCover: false,
                                emptyIcon: CupertinoIcons.folder_fill,
                                open: open,
                                playLabel: '播放文件夹',
                                onToggle: () => setState(() {
                                  if (!_expanded.remove(folder.key)) {
                                    _expanded.add(folder.key);
                                  }
                                }),
                                onPlay: folder.songs.isEmpty
                                    ? null
                                    : () => studio.play(
                                        folder.songs.first,
                                        folder.songs,
                                      ),
                                trailingActions: [
                                  if (_library != null &&
                                      folder.songs.isNotEmpty)
                                    RoundTool(
                                      key: ValueKey(
                                        'local-folder-upload-${folder.key}',
                                      ),
                                      label: '上传整个文件夹到云盘',
                                      icon: CupertinoIcons.cloud_upload,
                                      fill: colors.accent.withValues(
                                        alpha: colors.dark ? .22 : .13,
                                      ),
                                      color: colors.accent,
                                      size: 34,
                                      iconSize: 16,
                                      onTap: _busy
                                          ? null
                                          : () => _uploadFolderToCloud(folder),
                                    ),
                                  Builder(
                                    builder: (button) => RoundTool(
                                      key: ValueKey(
                                        'local-folder-more-${folder.key}',
                                      ),
                                      label: '更多文件夹操作',
                                      icon: CupertinoIcons.ellipsis,
                                      color: colors.muted,
                                      size: 32,
                                      iconSize: 15,
                                      onTap: _busy
                                          ? null
                                          : () => _openFolderMenu(
                                              anchorRect(button),
                                              folder,
                                            ),
                                    ),
                                  ),
                                ],
                                children: folder.songs.isEmpty
                                    ? [
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 14,
                                          ),
                                          child: Center(
                                            child: Text(
                                              '暂无歌曲，可在「全部」中批量管理并添加到此文件夹',
                                              style: type(
                                                12.5,
                                                color: colors.muted,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ]
                                    : [
                                        for (final (i, song)
                                            in folder.songs.indexed)
                                          _selectableRow(
                                            context,
                                            song,
                                            i,
                                            folder.songs,
                                            customFolderId: folder.fid,
                                          ),
                                      ],
                              );
                            },
                          )
                    : scoped.isEmpty
                    ? SliverToBoxAdapter(
                        child: EmptyShelf(
                          icon: favoritesOnly
                              ? CupertinoIcons.heart
                              : CupertinoIcons.music_albums,
                          text: favoritesOnly
                              ? '还没有喜欢的本地歌曲，点击歌曲右侧红心即可收藏'
                              : _library == null
                              ? '本机曲库暂不可用'
                              : '导入音频文件或扫描音乐文件夹',
                          action:
                              favoritesOnly || _library == null || _work != null
                              ? null
                              : '选择音频文件',
                          onTap:
                              favoritesOnly || _library == null || _work != null
                              ? null
                              : _importFiles,
                        ),
                      )
                    : visible.isEmpty
                    ? const SliverToBoxAdapter(
                        child: EmptyShelf(
                          icon: CupertinoIcons.search,
                          text: '没有匹配的本地歌曲',
                        ),
                      )
                    : _tab == 1
                    ? SliverList.builder(
                        itemCount: albums.length,
                        itemBuilder: (context, index) {
                          final (title: title, artist: artist, songs: songs) =
                              albums[index];
                          final groupKey = 'album:$title';
                          final open = _expanded.contains(groupKey);
                          return _LocalGroupCard(
                            key: ValueKey('local-album-$title'),
                            studio: studio,
                            title: title,
                            subtitle: artist.isEmpty
                                ? '${songs.length} 首'
                                : '$artist · ${songs.length} 首',
                            coverTrack: songs.first,
                            circularCover: false,
                            open: open,
                            playLabel: '播放专辑',
                            onToggle: () => setState(() {
                              if (!_expanded.remove(groupKey)) {
                                _expanded.add(groupKey);
                              }
                            }),
                            onPlay: () => studio.play(songs.first, songs),
                            children: [
                              for (final (i, song) in songs.indexed)
                                _selectableRow(context, song, i, songs),
                            ],
                          );
                        },
                      )
                    : _tab == 2
                    ? SliverList.builder(
                        itemCount: artists.length,
                        itemBuilder: (context, index) {
                          final (artist: name, count: total, albums: discs) =
                              artists[index];
                          final artistKey = 'artist:$name';
                          final open = _expanded.contains(artistKey);
                          final allArtistSongs = [
                            for (final disc in discs) ...disc.songs,
                          ];
                          return _LocalGroupCard(
                            key: ValueKey('local-artist-$name'),
                            studio: studio,
                            title: name,
                            subtitle: '$total 首 · ${discs.length} 张专辑',
                            coverTrack: allArtistSongs.first,
                            circularCover: true,
                            open: open,
                            playLabel: '播放歌手全部歌曲',
                            onToggle: () => setState(() {
                              if (!_expanded.remove(artistKey)) {
                                _expanded.add(artistKey);
                              }
                            }),
                            onPlay: () => studio.play(
                              allArtistSongs.first,
                              allArtistSongs,
                            ),
                            children: [
                              for (final disc in discs)
                                _NestedAlbumGroup(
                                  key: ValueKey(
                                    'local-artist-$name-${disc.title}',
                                  ),
                                  studio: studio,
                                  title: disc.title,
                                  songs: disc.songs,
                                  open: _expanded.contains(
                                    'artist:$name|album:${disc.title}',
                                  ),
                                  onToggle: () => setState(() {
                                    final key =
                                        'artist:$name|album:${disc.title}';
                                    if (!_expanded.remove(key)) {
                                      _expanded.add(key);
                                    }
                                  }),
                                  onPlay: () =>
                                      studio.play(disc.songs.first, disc.songs),
                                  rowBuilder: (i, song) => _selectableRow(
                                    context,
                                    song,
                                    i,
                                    disc.songs,
                                  ),
                                ),
                            ],
                          );
                        },
                      )
                    : _entrance.sliver(
                        itemCount: visible.length,
                        itemBuilder: (context, index) => _selectableRow(
                          context,
                          visible[index],
                          index,
                          visible,
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = _buildContent(context);
    if (widget.embedded) return content;
    return FeatureFrame(
      name: '本地音乐',
      player: widget.studio,
      showHeading: widget.showHeading,
      child: content,
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.studio,
    required this.favoritesOnly,
    required this.previewTrack,
    required this.trackCount,
    required this.albumCount,
    required this.artistCount,
    required this.scanning,
    required this.canPlay,
    required this.canManage,
    required this.orderLabel,
    required this.descending,
    required this.onPlayAll,
    required this.onMore,
    required this.onSort,
    this.onStopScan,
  });

  final StudioController studio;
  final bool favoritesOnly, scanning, canPlay, canManage, descending;
  final StudioTrack? previewTrack;
  final int trackCount, albumCount, artistCount;
  final String orderLabel;
  final VoidCallback onPlayAll;
  final void Function(Rect anchor) onMore;
  final Future<void> Function(BuildContext button) onSort;
  final VoidCallback? onStopScan;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final summary = favoritesOnly
        ? '$trackCount 首喜欢的本地歌曲'
        : [
            '$trackCount 首歌曲',
            if (albumCount > 0) '$albumCount 张专辑',
            if (artistCount > 0) '$artistCount 位歌手',
          ].join(' · ');
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 540;
        final edge = wide ? 132.0 : 88.0;
        final cover = previewTrack != null
            ? RecordArt(
                previewTrack!,
                backend: studio.backend,
                online: false,
                size: edge,
                radius: 20,
              )
            : Container(
                width: edge,
                height: edge,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      colors.accent.withValues(alpha: colors.dark ? .28 : .18),
                      colors.accent.withValues(alpha: colors.dark ? .10 : .06),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: colors.accent.withValues(alpha: .22),
                  ),
                ),
                child: Icon(
                  favoritesOnly
                      ? CupertinoIcons.heart_fill
                      : CupertinoIcons.folder_fill,
                  color: colors.accent,
                  size: wide ? 40 : 30,
                ),
              );
        final info = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              favoritesOnly ? '本地喜欢' : '本地音乐',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: type(wide ? 26 : 20, weight: FontWeight.w700),
            ),
            const SizedBox(height: 5),
            Text(
              summary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: type(13, color: colors.muted),
            ),
            const SizedBox(height: 7),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                RoundTool(
                  key: const ValueKey('local-play'),
                  label: '播放全部',
                  icon: CupertinoIcons.play_fill,
                  fill: colors.ink,
                  color: colors.paper,
                  size: 39,
                  iconSize: 16,
                  onTap: canPlay ? onPlayAll : null,
                ),
                if (canManage) ...[
                  const SizedBox(width: 8),
                  Builder(
                    builder: (button) => RoundTool(
                      key: const ValueKey('local-more'),
                      label: '本地音乐操作',
                      icon: CupertinoIcons.ellipsis,
                      color: colors.muted,
                      size: 39,
                      onTap: () => onMore(anchorRect(button)),
                    ),
                  ),
                ],
                if (scanning && onStopScan != null) ...[
                  const SizedBox(width: 8),
                  RoundTool(
                    key: const ValueKey('local-stop-scan'),
                    label: '停止扫描',
                    icon: CupertinoIcons.stop_fill,
                    color: colors.accent,
                    size: 39,
                    iconSize: 15,
                    onTap: onStopScan,
                  ),
                ],
                if (!wide) ...[
                  const SizedBox(width: 8),
                  Builder(
                    builder: (button) => RoundTool(
                      key: const ValueKey('local-sort'),
                      label: '排序：$orderLabel，${descending ? '倒序' : '正序'}',
                      icon: descending
                          ? CupertinoIcons.sort_down
                          : CupertinoIcons.sort_up,
                      color: colors.muted,
                      size: 39,
                      onTap: () => onSort(button),
                    ),
                  ),
                ],
              ],
            ),
          ],
        );
        return Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: colors.surface.withValues(alpha: colors.dark ? .31 : .61),
            border: Border.all(color: colors.rule),
            borderRadius: BorderRadius.circular(23),
          ),
          child: Row(
            children: [
              cover,
              SizedBox(width: wide ? 18 : 13),
              Expanded(child: info),
            ],
          ),
        );
      },
    );
  }
}

class _LibraryStatusBanner extends StatelessWidget {
  const _LibraryStatusBanner({
    required this.busy,
    required this.message,
    required this.fraction,
    required this.fileName,
    this.onDismiss,
  });

  final bool busy;
  final String message, fileName;
  final double fraction;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return FrostedSurface(
      radius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (busy) ...[
                  const CupertinoActivityIndicator(radius: 8),
                  const SizedBox(width: 9),
                ] else ...[
                  Icon(
                    CupertinoIcons.checkmark_circle_fill,
                    size: 16,
                    color: colors.accent,
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    message,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type(13, weight: FontWeight.w600),
                  ),
                ),
                if (busy && fraction > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Text(
                      '${(fraction * 100).round()}%',
                      style: mono(12, color: colors.accent),
                    ),
                  )
                else if (onDismiss != null)
                  RoundTool(
                    label: '关闭提示',
                    icon: CupertinoIcons.xmark,
                    size: 28,
                    iconSize: 13,
                    color: colors.muted,
                    onTap: onDismiss,
                  ),
              ],
            ),
            if (busy && fraction > 0) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: SizedBox(
                  height: 4,
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      ColoredBox(
                        color: colors.rule,
                        child: const SizedBox.expand(),
                      ),
                      AnimatedFractionallySizedBox(
                        duration: motionTime(context, 140),
                        curve: cleanEase,
                        widthFactor: fraction.clamp(0.0, 1.0),
                        child: ColoredBox(
                          color: colors.accent,
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (busy && fileName.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Text(
                  fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: mono(11, color: colors.muted),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LocalFolderGroup {
  const _LocalFolderGroup({
    required this.key,
    required this.name,
    required this.subtitle,
    required this.isCustom,
    required this.songs,
    this.fid,
  });

  final String key, name, subtitle;
  final String? fid;
  final bool isCustom;
  final List<StudioTrack> songs;
}

class _LocalGroupCard extends StatelessWidget {
  const _LocalGroupCard({
    super.key,
    required this.studio,
    required this.title,
    required this.subtitle,
    required this.coverTrack,
    required this.circularCover,
    required this.open,
    required this.playLabel,
    required this.onToggle,
    required this.onPlay,
    required this.children,
    this.emptyIcon = CupertinoIcons.music_albums,
    this.trailingActions = const [],
  });

  final StudioController studio;
  final String title, subtitle, playLabel;
  final StudioTrack? coverTrack;
  final bool circularCover, open;
  final VoidCallback onToggle;
  final VoidCallback? onPlay;
  final List<Widget> children;
  final IconData emptyIcon;
  final List<Widget> trailingActions;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final Widget art = coverTrack != null
        ? RecordArt(
            coverTrack!,
            backend: studio.backend,
            online: false,
            size: 46,
            radius: circularCover ? 23 : 11,
          )
        : Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: colors.accent.withValues(alpha: colors.dark ? .20 : .12),
              borderRadius: BorderRadius.circular(circularCover ? 23 : 11),
            ),
            alignment: Alignment.center,
            child: Icon(emptyIcon, size: 22, color: colors.accent),
          );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface.withValues(alpha: colors.dark ? .44 : .76),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colors.rule),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SpringTap(
                label: '${open ? '收起' : '展开'} $title',
                hint: false,
                radius: 20,
                onTap: onToggle,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                  child: Row(
                    children: [
                      circularCover ? ClipOval(child: art) : art,
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: type(15.5, weight: FontWeight.w700),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: type(12, color: colors.muted),
                            ),
                          ],
                        ),
                      ),
                      for (final action in trailingActions) ...[
                        action,
                        const SizedBox(width: 4),
                      ],
                      if (onPlay != null) ...[
                        RoundTool(
                          label: playLabel,
                          icon: CupertinoIcons.play_fill,
                          fill: colors.fill.withValues(alpha: .72),
                          color: colors.ink,
                          size: 34,
                          iconSize: 13,
                          onTap: onPlay,
                        ),
                        const SizedBox(width: 6),
                      ],
                      AnimatedRotation(
                        turns: open ? .25 : 0,
                        duration: motionTime(context, 180),
                        curve: cleanEase,
                        child: Icon(
                          CupertinoIcons.chevron_forward,
                          size: 14,
                          color: colors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              reveal(
                context,
                !open
                    ? null
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(height: 1, color: colors.rule),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: children,
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NestedAlbumGroup extends StatelessWidget {
  const _NestedAlbumGroup({
    super.key,
    required this.studio,
    required this.title,
    required this.songs,
    required this.open,
    required this.onToggle,
    required this.onPlay,
    required this.rowBuilder,
  });

  final StudioController studio;
  final String title;
  final List<StudioTrack> songs;
  final bool open;
  final VoidCallback onToggle, onPlay;
  final Widget Function(int index, StudioTrack song) rowBuilder;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SpringTap(
          label: '${open ? '收起' : '展开'}专辑 $title',
          hint: false,
          radius: 14,
          onTap: onToggle,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 7, 6, 7),
            child: Row(
              children: [
                RecordArt(
                  songs.first,
                  backend: studio.backend,
                  online: false,
                  size: 34,
                  radius: 8,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '$title · ${songs.length} 首',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type(14, weight: FontWeight.w600),
                  ),
                ),
                RoundTool(
                  label: '播放专辑',
                  icon: CupertinoIcons.play_fill,
                  color: colors.muted,
                  size: 30,
                  iconSize: 12,
                  onTap: onPlay,
                ),
                const SizedBox(width: 4),
                AnimatedRotation(
                  turns: open ? .25 : 0,
                  duration: motionTime(context, 180),
                  curve: cleanEase,
                  child: Icon(
                    CupertinoIcons.chevron_forward,
                    size: 12,
                    color: colors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
        reveal(
          context,
          !open
              ? null
              : Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (index, song) in songs.indexed)
                        rowBuilder(index, song),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}
