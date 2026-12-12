import 'package:cupertino_ui/cupertino_ui.dart';

import '../features/social.dart';
import '../library/local_music_library.dart';
import '../studio/controller.dart';
import '../studio/track.dart';
import 'design.dart';
import 'search_control.dart';
import 'cover_shelf.dart';
import 'feature_layout.dart';
import 'glass_popover.dart';
import 'nav_follower.dart';
import 'sidebar_chrome.dart';
import 'smooth_scroll.dart';
import 'water_scene.dart';
import 'social_profile.dart';
import 'social_widgets.dart';

Future<void> createPlaylist(
  BuildContext context,
  StudioController studio,
  Rect anchor,
) async {
  var draft = '';
  final name = await glassPopover<String>(
    context,
    anchor,
    title: '新建私密歌单',
    builder: (context) => StatefulBuilder(
      builder: (context, update) => Column(
        children: [
          GlassInput(
            placeholder: '歌单名称',
            decoration: fieldDecoration(context),
            onChanged: (value) => update(() => draft = value),
            onSubmitted: (value) {
              if (value.trim().isNotEmpty) Navigator.pop(context, value.trim());
            },
          ),
          const SizedBox(height: 10),
          ActionPill(
            '创建',
            primary: true,
            onTap: draft.trim().isEmpty
                ? null
                : () => Navigator.pop(context, draft.trim()),
          ),
        ],
      ),
    ),
  );
  if (name == null) return;
  try {
    await SocialApi(studio.backend.runFeature).createList(name);
    studio.refreshLibrary();
    studio.notifyUser('已创建歌单');
  } catch (error) {
    studio.notifyUser(socialError(error));
  }
}

String _localPid(SocialPlaylist list) =>
    list.id.substring('local:playlist:'.length);

String _localError(Object error) =>
    error is FormatException ? error.message : '操作失败，请重试';

Future<LocalPlaylist?> createLocalPlaylist(
  BuildContext context,
  StudioController studio,
  Rect anchor,
) async {
  var draft = '';
  final name = await glassPopover<String>(
    context,
    anchor,
    title: '新建本地歌单',
    builder: (context) => StatefulBuilder(
      builder: (context, update) => Column(
        children: [
          GlassInput(
            placeholder: '歌单名称',
            decoration: fieldDecoration(context),
            onChanged: (value) => update(() => draft = value),
            onSubmitted: (value) {
              if (value.trim().isNotEmpty) Navigator.pop(context, value.trim());
            },
          ),
          const SizedBox(height: 10),
          ActionPill(
            '创建',
            primary: true,
            onTap: draft.trim().isEmpty
                ? null
                : () => Navigator.pop(context, draft.trim()),
          ),
        ],
      ),
    ),
  );
  if (name == null) return null;
  final library = studio.localLibrary;
  if (library == null) {
    studio.notifyUser('本机曲库未就绪');
    return null;
  }
  try {
    final created = await library.createPlaylist(name);
    studio.localLibraryChanged();
    studio.notifyUser('已创建本地歌单');
    return created;
  } catch (error) {
    studio.notifyUser(_localError(error));
    return null;
  }
}

Future<void> renameLocalPlaylist(
  BuildContext context,
  StudioController studio,
  SocialPlaylist list,
  Rect anchor,
) async {
  var draft = list.name;
  final name = await glassPopover<String>(
    context,
    anchor,
    title: '重命名「${list.name}」',
    builder: (context) => StatefulBuilder(
      builder: (context, update) => Column(
        children: [
          GlassInput(
            placeholder: '新歌单名称',
            decoration: fieldDecoration(context),
            onChanged: (value) => update(() => draft = value),
            onSubmitted: (value) {
              if (value.trim().isNotEmpty) Navigator.pop(context, value.trim());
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
  if (name == null) return;
  final library = studio.localLibrary;
  if (library == null) return;
  if (await library.renamePlaylist(_localPid(list), name)) {
    studio.localLibraryChanged();
    studio.notifyUser('已重命名歌单');
  } else {
    studio.notifyUser('歌单已不存在');
  }
}

Future<bool> deleteLocalPlaylist(
  BuildContext context,
  StudioController studio,
  SocialPlaylist list,
) async {
  if (!await confirmFeature(
    context,
    '删除本地歌单「${list.name}」',
    detail: '仅删除此本地歌单分组，不会删除硬盘上的原始音频文件。',
    submit: '删除',
  )) {
    return false;
  }
  final library = studio.localLibrary;
  if (library == null) return false;
  if (await library.deletePlaylist(_localPid(list))) {
    studio.localLibraryChanged();
    studio.notifyUser('已删除本地歌单');
    return true;
  }
  studio.notifyUser('歌单已不存在');
  return false;
}

Future<bool> deletePlaylist(
  BuildContext context,
  StudioController studio,
  SocialPlaylist list,
  String uid,
) async {
  if (!list.deletableBy(uid) ||
      !await confirmFeature(context, '删除「${list.name}」')) {
    return false;
  }
  try {
    await SocialApi(studio.backend.runFeature).deleteList(list, uid);
    studio.refreshLibrary();
    studio.notifyUser('已删除歌单');
    return true;
  } catch (error) {
    studio.notifyUser(socialError(error));
    return false;
  }
}

Future<bool> unsubscribePlaylist(
  BuildContext context,
  StudioController studio,
  SocialPlaylist list,
) async {
  if (list.isLocal ||
      !await confirmFeature(
        context,
        '取消收藏「${list.name}」',
        submit: '取消收藏',
      )) {
    return false;
  }
  try {
    await SocialApi(studio.backend.runFeature).subscribeList(list, false);
    studio.refreshLibrary();
    studio.notifyUser('已取消收藏歌单');
    return true;
  } catch (error) {
    studio.notifyUser(socialError(error));
    return false;
  }
}

Future<bool> subscribePlaylist(
  BuildContext context,
  StudioController studio,
  SocialPlaylist list,
) async {
  if (list.isLocal) return false;
  try {
    await SocialApi(studio.backend.runFeature).subscribeList(list, true);
    studio.refreshLibrary();
    studio.notifyUser('已收藏歌单');
    return true;
  } catch (error) {
    studio.notifyUser(socialError(error));
    return false;
  }
}

Future<void> addToPlaylist(
  BuildContext context,
  StudioController studio,
  StudioTrack song,
  Rect anchor,
) async {
  if (song.isLocal) {
    final library = studio.localLibrary;
    if (library == null) {
      studio.notifyUser('本机曲库未就绪');
      return;
    }
    final lists = await library.playlists();
    if (!context.mounted) return;
    final chosen = await glassPopover<Object>(
      context,
      anchor,
      title: '添加到本地歌单',
      builder: (context) => Column(
        children: [
          for (final list in lists)
            MenuLine(
              list.name,
              CupertinoIcons.music_note_list,
              () => Navigator.pop(context, list),
            ),
          MenuLine(
            '新建本地歌单',
            CupertinoIcons.plus_circle,
            () => Navigator.pop(context, 'create'),
          ),
        ],
      ),
    );
    if (chosen == null || !context.mounted) return;
    LocalPlaylist? target;
    if (chosen == 'create') {
      target = await createLocalPlaylist(context, studio, anchor);
    } else if (chosen is LocalPlaylist) {
      target = chosen;
    }
    if (target == null) return;
    if (await library.addToPlaylist(target.pid, song.id)) {
      studio.localLibraryChanged();
      studio.notifyUser('已添加到「${target.name}」');
    } else {
      studio.notifyUser('未能添加到歌单');
    }
    return;
  }
  try {
    final library = await studio.library, uid = library.viewer?.id;
    if (!context.mounted) return;
    if (uid == null) {
      studio.notifyUser('请先登录网易云');
      return;
    }
    final own = library.lists.where((list) => list.writableBy(uid));
    final list = await glassPopover<SocialPlaylist>(
      context,
      anchor,
      title: '添加到歌单',
      builder: (context) => Column(
        children: [
          for (final list in own)
            MenuLine(
              list.name,
              CupertinoIcons.music_note_list,
              () => Navigator.pop(context, list),
            ),
          if (own.isEmpty) const SocialNotice('暂无可添加的歌单'),
        ],
      ),
    );
    if (list == null) return;
    await SocialApi(studio.backend.runFeature).addSong(list, uid, song);
    studio.refreshLibrary();
    studio.notifyUser('已添加到「${list.name}」');
  } catch (error) {
    studio.notifyUser(socialError(error));
  }
}

Future<void> managePlaylists(
  BuildContext context,
  StudioController studio,
  Rect anchor,
) async {
  late final AccountPlaylists library;
  try {
    library = await studio.library;
  } catch (error) {
    studio.notifyUser(socialError(error));
    return;
  }
  final uid = library.viewer?.id;
  if (!context.mounted || uid == null) return;
  final own = library.lists.where((list) => list.deletableBy(uid)).toList();
  final collected = library.lists
      .where((list) => !list.isLocal && !list.writableBy(uid))
      .toList();
  final manageable = [...own, ...collected];
  final selected = <String>{};
  final choices = await glassPopover<List<SocialPlaylist>>(
    context,
    anchor,
    title: '管理歌单',
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        final chosenOwn = own
            .where((list) => selected.contains(list.id))
            .toList();
        final chosenCollected = collected
            .where((list) => selected.contains(list.id))
            .toList();
        final actionLabel = chosenCollected.isEmpty
            ? '删除所选歌单（${selected.length}）'
            : chosenOwn.isEmpty
            ? '取消收藏所选歌单（${selected.length}）'
            : '移除所选歌单（${selected.length}）';
        return Column(
          children: [
            if (manageable.isEmpty) const SocialNotice('没有可删除或取消收藏的歌单'),
            for (final list in manageable)
              MenuLine(
                list.name,
                list.writableBy(uid)
                    ? CupertinoIcons.music_note_list
                    : CupertinoIcons.heart,
                () => update(() {
                  if (!selected.remove(list.id)) selected.add(list.id);
                }),
                trailing: list.writableBy(uid) ? null : '已收藏',
                selected: selected.contains(list.id),
              ),
            if (manageable.isNotEmpty)
              MenuLine(
                actionLabel,
                chosenOwn.isEmpty
                    ? CupertinoIcons.heart_slash
                    : CupertinoIcons.trash,
                selected.isEmpty
                    ? null
                    : () => Navigator.pop(
                        context,
                        manageable
                            .where((list) => selected.contains(list.id))
                            .toList(),
                      ),
                destructive: true,
              ),
          ],
        );
      },
    ),
  );
  if (choices == null || choices.isEmpty || !context.mounted) return;
  final ownChosen = choices.where((list) => list.deletableBy(uid)).toList();
  final collectedChosen = choices
      .where((list) => !list.isLocal && !list.writableBy(uid))
      .toList();
  final prompt = collectedChosen.isEmpty
      ? '永久删除 ${ownChosen.length} 张歌单：${ownChosen.map((list) => '「${list.name}」').join('、')}'
      : ownChosen.isEmpty
      ? '取消收藏 ${collectedChosen.length} 张歌单：${collectedChosen.map((list) => '「${list.name}」').join('、')}'
      : '删除 ${ownChosen.length} 张自建歌单并取消收藏 ${collectedChosen.length} 张收藏歌单';
  if (!await confirmFeature(
        context,
        prompt,
        submit: ownChosen.isEmpty ? '取消收藏' : '确定',
      )) {
    return;
  }
  try {
    final api = SocialApi(studio.backend.runFeature);
    if ((await api.me())?.id != uid) {
      studio.notifyUser('账号已切换，请重新选择');
      return;
    }
    if (ownChosen.isNotEmpty) await api.deleteLists(ownChosen, uid);
    for (final list in collectedChosen) {
      await api.subscribeList(list, false);
    }
    studio.refreshLibrary();
    studio.notifyUser(
      collectedChosen.isEmpty
          ? '已删除 ${ownChosen.length} 张歌单'
          : ownChosen.isEmpty
          ? '已取消收藏 ${collectedChosen.length} 张歌单'
          : '已删除 ${ownChosen.length} 张并取消收藏 ${collectedChosen.length} 张歌单',
    );
  } catch (error) {
    studio.notifyUser(socialError(error));
  }
}

class PlaylistSidebar extends StatefulWidget {
  const PlaylistSidebar({
    super.key,
    required this.studio,
    this.onOpen,
    this.active,
    this.scene,
  });
  final StudioController studio;
  final ValueChanged<SocialPlaylist>? onOpen;
  final String? active;
  final WaterSceneLink? scene;
  @override
  State<PlaylistSidebar> createState() => _PlaylistSidebarState();
}

class _PlaylistSidebarState extends State<PlaylistSidebar> {
  StudioController get studio => widget.studio;
  final _localScroll = SmoothScrollController();
  String filter = '';
  PlaylistOrder order = PlaylistOrder.original;
  int _localRevision = -1;
  Future<List<LocalPlaylist>> _localLists = Future.value(const []);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _localScroll.reduceMotion = quiet(context);
  }

  @override
  void dispose() {
    _localScroll.dispose();
    super.dispose();
  }

  void _openLocal(SocialPlaylist list) {
    if (widget.onOpen != null) {
      widget.onOpen!(list);
      return;
    }
    openSocial(context, SocialPlaylistPage(studio: studio, playlist: list));
  }

  Widget _localCover(Color accent) => Container(
    width: 32,
    height: 32,
    decoration: BoxDecoration(
      color: accent.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(9),
    ),
    child: Icon(CupertinoIcons.music_note_list, size: 15, color: accent),
  );

  Future<void> _localMenu(Offset point, SocialPlaylist list) async {
    final action = await glassPopover<String>(
      context,
      point & Size.zero,
      title: list.name,
      builder: (context) => Column(
        children: [
          MenuLine(
            '打开歌单',
            CupertinoIcons.music_note_list,
            () => Navigator.pop(context, 'open'),
          ),
          MenuLine(
            '重命名歌单',
            CupertinoIcons.pencil,
            () => Navigator.pop(context, 'rename'),
          ),
          MenuLine(
            '删除歌单',
            CupertinoIcons.trash,
            () => Navigator.pop(context, 'delete'),
            destructive: true,
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'open') {
      _openLocal(list);
    } else if (action == 'rename') {
      await renameLocalPlaylist(context, studio, list, point & Size.zero);
    } else if (action == 'delete') {
      await deleteLocalPlaylist(context, studio, list);
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: studio.libraryRevision,
    builder: (context, revision, _) => FutureBuilder(
      future: studio.library,
      builder: (context, result) {
        final library = result.data,
            uid = library?.viewer?.id,
            colors = palette(context);
        final lists = order.apply(library?.lists ?? const [], filter);
        if (revision != _localRevision) {
          _localRevision = revision;
          _localLists =
              studio.localLibrary?.playlists() ?? Future.value(const []);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 12, right: 6),
              child: Row(
                children: [
                  Expanded(
                    child: uid != null
                        ? SearchControl(
                            key: ValueKey(uid),
                            id: 'sidebar-search',
                            compact: true,
                            collapsedLabel: '我的歌单',
                            hint: '筛选歌单',
                            onChanged: (value) => setState(
                              () => filter = value.toLowerCase().trim(),
                            ),
                          )
                        : Text(
                            '我的歌单',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type(
                              12,
                              weight: FontWeight.w600,
                              color: colors.muted,
                            ),
                          ),
                  ),
                  if (uid != null) ...[
                    const SizedBox(width: 2),
                    Builder(
                      builder: (button) => RoundTool(
                        label: '歌单列表选项',
                        icon: CupertinoIcons.ellipsis,
                        size: 28,
                        iconSize: 15,
                        onTap: () async {
                          final anchor = anchorRect(button);
                          final next = await glassPopover<int>(
                            context,
                            anchor,
                            title: '歌单列表',
                            width: 224,
                            compact: true,
                            builder: (context) => Column(
                              children: [
                                for (final value in PlaylistOrder.values)
                                  MenuLine(
                                    value.label,
                                    CupertinoIcons.sort_down,
                                    () => Navigator.pop(context, value.index),
                                    selected: order == value,
                                    compact: true,
                                  ),
                                MenuLine(
                                  '管理歌单',
                                  CupertinoIcons.checkmark_alt_circle,
                                  () => Navigator.pop(context, -1),
                                  compact: true,
                                ),
                              ],
                            ),
                          );
                          if (!context.mounted || next == null) return;
                          if (next == -1) {
                            await managePlaylists(context, studio, anchor);
                          } else {
                            setState(() => order = PlaylistOrder.values[next]);
                          }
                        },
                      ),
                    ),
                  ],
                  if (uid != null || studio.localLibrary != null) ...[
                    const SizedBox(width: 2),
                    Builder(
                      builder: (button) => RoundTool(
                        label: '新建歌单',
                        icon: CupertinoIcons.plus,
                        size: 28,
                        iconSize: 15,
                        onTap: () async {
                          final anchor = anchorRect(button);
                          if (studio.localLibrary == null) {
                            await createPlaylist(context, studio, anchor);
                            return;
                          }
                          if (uid == null) {
                            await createLocalPlaylist(context, studio, anchor);
                            return;
                          }
                          final kind = await glassPopover<String>(
                            context,
                            anchor,
                            title: '新建歌单',
                            width: 224,
                            compact: true,
                            builder: (context) => Column(
                              children: [
                                MenuLine(
                                  '新建云端歌单',
                                  CupertinoIcons.cloud,
                                  () => Navigator.pop(context, 'cloud'),
                                  compact: true,
                                ),
                                MenuLine(
                                  '新建本地歌单',
                                  CupertinoIcons.folder_badge_plus,
                                  () => Navigator.pop(context, 'local'),
                                  compact: true,
                                ),
                              ],
                            ),
                          );
                          if (!context.mounted) return;
                          if (kind == 'cloud') {
                            await createPlaylist(context, studio, anchor);
                          } else if (kind == 'local') {
                            await createLocalPlaylist(context, studio, anchor);
                          }
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (studio.localLibrary != null)
              FutureBuilder<List<LocalPlaylist>>(
                future: _localLists,
                builder: (context, local) {
                  final visible = (local.data ?? const <LocalPlaylist>[])
                      .where(
                        (item) =>
                            filter.isEmpty ||
                            item.name.toLowerCase().contains(filter),
                      )
                      .toList(growable: false);
                  if (visible.isEmpty) return const SizedBox.shrink();
                  return ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * .26,
                    ),
                    child: ScrollEdgeFade(
                      controller: _localScroll,
                      topExtent: 14,
                      bottomExtent: 16,
                      child: SingleChildScrollView(
                        controller: _localScroll,
                        physics: const BouncingScrollPhysics(
                          parent: AlwaysScrollableScrollPhysics(),
                        ),
                        child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(13, 6, 8, 2),
                            child: Text(
                              '本地歌单',
                              style: type(
                                11.5,
                                weight: FontWeight.w600,
                                color: colors.muted,
                              ),
                            ),
                          ),
                          for (final item in visible)
                            GestureDetector(
                              key: ValueKey('sidebar-hit-${item.id}'),
                              onSecondaryTapUp: (details) => _localMenu(
                                details.globalPosition,
                                SocialPlaylist.local(
                                  item.id,
                                  item.name,
                                  item.digests.length,
                                ),
                              ),
                              onLongPressStart: (details) => _localMenu(
                                details.globalPosition,
                                SocialPlaylist.local(
                                  item.id,
                                  item.name,
                                  item.digests.length,
                                ),
                              ),
                              child: CoverLink(
                                key: ValueKey('sidebar-${item.id}'),
                                title: item.name,
                                selected: widget.active == item.id,
                                onOpen: () => _openLocal(
                                  SocialPlaylist.local(
                                    item.id,
                                    item.name,
                                    item.digests.length,
                                  ),
                                ),
                                cover: _localCover(colors.accent),
                                layout: (art) => Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                  ),
                                  child: Row(
                                    children: [
                                      art,
                                      const SizedBox(width: 9),
                                      Expanded(
                                        child: Text(
                                          item.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: type(13, color: colors.ink),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          Container(
                            height: 1,
                            margin: const EdgeInsets.fromLTRB(13, 6, 13, 4),
                            color: colors.rule,
                          ),
                        ],
                      ),
                    ),
                  ),
                  );
                },
              ),
            Expanded(
              child: softSwap(
                context,
                expand: true,
                child: result.hasError
                    ? SocialNotice(
                        socialError(result.error),
                        onAction: studio.refreshLibrary,
                      )
                    : library == null
                    ? const SidebarPlaylistsSkeleton()
                    : uid == null
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(13, 12, 8, 0),
                        child: Text(
                          '登录后查看歌单',
                          style: type(13, color: colors.muted),
                        ),
                      )
                    : lists.isEmpty
                    ? Center(
                        child: Text(
                          filter.isEmpty ? '暂无歌单' : '没有匹配的歌单',
                          style: type(13, color: colors.muted),
                        ),
                      )
                    : _PlaylistRows(
                        key: ValueKey(uid),
                        scene: widget.scene,
                        count: lists.length,
                        selection: lists.indexWhere(
                          (list) => list.id == widget.active,
                        ),
                        itemBuilder: (context, index) {
                          final list = lists[index];
                          void open() {
                            if (widget.onOpen != null) {
                              widget.onOpen!(list);
                              return;
                            }
                            openSocial(
                              context,
                              SocialPlaylistPage(
                                studio: studio,
                                playlist: list,
                              ),
                            );
                          }

                          Future<void> menu(Offset point) async {
                            final action = await glassPopover<String>(
                              context,
                              point & Size.zero,
                              title: list.name,
                              builder: (context) => Column(
                                children: [
                                  MenuLine(
                                    '打开歌单',
                                    CupertinoIcons.music_note_list,
                                    () => Navigator.pop(context, 'open'),
                                  ),
                                  if (list.deletableBy(uid))
                                    MenuLine(
                                      '删除歌单',
                                      CupertinoIcons.trash,
                                      () => Navigator.pop(context, 'delete'),
                                      destructive: true,
                                    ),
                                  if (!list.isLocal && !list.writableBy(uid))
                                    MenuLine(
                                      '取消收藏歌单',
                                      CupertinoIcons.heart_slash,
                                      () =>
                                          Navigator.pop(context, 'unsubscribe'),
                                      key: const ValueKey(
                                        'sidebar-unsubscribe',
                                      ),
                                      destructive: true,
                                    ),
                                ],
                              ),
                            );
                            if (!context.mounted) return;
                            if (action == 'open') {
                              open();
                            } else if (action == 'delete') {
                              await deletePlaylist(context, studio, list, uid);
                            } else if (action == 'unsubscribe') {
                              await unsubscribePlaylist(context, studio, list);
                            }
                          }

                          return GestureDetector(
                            key: ValueKey(list.id),
                            onSecondaryTapUp: (details) =>
                                menu(details.globalPosition),
                            onLongPressStart: (details) =>
                                menu(details.globalPosition),
                            child: CoverLink(
                              key: ValueKey('sidebar-list-${list.id}'),
                              title: list.name,
                              selected: widget.active == list.id,
                              onOpen: open,
                              cover: SocialImage(
                                list.cover,
                                size: 32,
                                radius: 9,
                                person: false,
                              ),
                              layout: (art) => Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                ),
                                child: Row(
                                  children: [
                                    art,
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Text(
                                        list.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: type(13, color: colors.ink),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _PlaylistRows extends StatefulWidget {
  const _PlaylistRows({
    super.key,
    required this.count,
    this.scene,
    required this.selection,
    required this.itemBuilder,
  });
  final int count, selection;
  final WaterSceneLink? scene;
  final IndexedWidgetBuilder itemBuilder;
  @override
  State<_PlaylistRows> createState() => _PlaylistRowsState();
}

class _PlaylistRowsState extends State<_PlaylistRows>
    with SingleTickerProviderStateMixin {
  final scroll = SmoothScrollController();
  late final position = NavFollower(
    this,
    widget.selection.clamp(0, widget.count - 1).toDouble(),
  );
  late final motion = Listenable.merge([scroll, position]);
  @override
  void didUpdateWidget(_PlaylistRows oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selection >= 0 && widget.selection != oldWidget.selection) {
      final next = widget.selection.toDouble();
      if (oldWidget.selection < 0 || quiet(context)) {
        position.jumpTo(next);
      } else {
        position.aim(next, tracking: true);
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = quiet(context);
    scroll.reduceMotion = reduced;
    if (reduced && widget.selection >= 0) {
      position.jumpTo(widget.selection.toDouble());
    }
  }

  @override
  void dispose() {
    scroll.dispose();
    position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pitch = (MediaQuery.textScalerOf(context).scale(14) + 27).clamp(
      44.0,
      80.0,
    );
    return ScrollEdgeFade(
      controller: scroll,
      topExtent: 18,
      bottomExtent: 22,
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedBuilder(
              animation: motion,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: widget.selection < 0 ? 0 : 1,
                  duration: motionTime(context, 150),
                  child: RailSelection(
                    scene: widget.selection >= 0 ? widget.scene : null,
                    movement: motion,
                  ),
                ),
              ),
              builder: (context, child) => Positioned(
                key: const ValueKey('playlist-indicator'),
                top:
                    5 +
                    pitch * position.value -
                    (scroll.hasClients ? scroll.offset : 0),
                height: pitch - 4,
                left: 2,
                right: 2,
                child: child!,
              ),
            ),
            ListView.builder(
              controller: scroll,
              primary: false,
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
              itemExtent: pitch,
              itemCount: widget.count,
              itemBuilder: widget.itemBuilder,
            ),
          ],
        ),
      ),
    );
  }
}
