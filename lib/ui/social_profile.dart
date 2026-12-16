import 'package:cupertino_ui/cupertino_ui.dart';

import 'dart:typed_data';

import '../features/social.dart';
import '../studio/controller.dart';
import '../studio/profile_covers.dart';
import '../studio/track.dart';
import 'account_manager_page.dart';
import 'ad_rewards.dart';
import 'artist_page.dart';
import 'design.dart';
import 'search_control.dart';
import 'cover_shelf.dart';
import 'feature_account.dart';
import 'feature_layout.dart';
import 'listening_archive.dart';
import 'listening_shelves_page.dart';
import 'local_music_page.dart';
import 'profile_card.dart';
import 'photo_picker.dart';
import 'playlist_page.dart';
import 'room_destination.dart';
import 'social_messages.dart';
import 'social_post.dart';
import 'social_compose.dart';
import 'social_widgets.dart';
import 'playlist_tools.dart';
import 'glass_popover.dart';

export 'playlist_page.dart' show SocialPlaylistPage;

class ProfilePage extends StatefulWidget {
  const ProfilePage({
    super.key,
    required this.studio,
    this.peer,
    this.embedded = false,
    this.showHeading = true,
  });
  final StudioController studio;
  final SocialUser? peer;
  final bool embedded;
  final bool showHeading;
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late final api = SocialApi(widget.studio.backend.runFeature);
  late Future<SocialUser?> future = _load();
  int revision = 0, section = 0, noteRevision = 0;
  Future<Membership?>? membership;
  Future<String?>? pendant, total, background;
  Future<Uint8List?>? deviceCover;
  bool editingCover = false;
  bool followingBusy = false;
  bool? followed;
  Future<T?> optional<T>(Future<T?> request) async {
    try {
      return await request;
    } catch (_) {
      return null;
    }
  }

  Future<SocialUser?> _load() async {
    final generation = revision;
    final target = widget.peer ?? await api.me();
    if (target == null || !mounted || generation != revision) return null;
    final account = await api.profile(target.id);
    if (mounted && generation == revision) {
      followed = account.followed;
      deviceCover = widget.peer == null
          ? optional(widget.studio.profileCovers.read(account.id))
          : null;
      membership = optional(api.membership(account.id));
      final details = optional(api.decoration(account.id));
      pendant = details.then((value) => value?.pendant);
      background = details.then(
        (value) =>
            preferredCover([value?.background, account.cover, target.cover]),
      );
      total = widget.peer == null ? api.listeningTotal() : null;
      total?.ignore();
    }
    return account;
  }

  void reload() {
    setState(() {
      revision++;
      total = null;
      background = null;
      deviceCover = null;
      membership = null;
      pendant = null;
      future = _load();
    });
  }

  Future<void> login({bool signedIn = false}) async {
    await openSocial(
      context,
      QrAccountPage(
        signedIn: signedIn,
        call: widget.studio.backend.runFeature,
        onAccountChanged: widget.studio.refreshAccount,
      ),
    );
    if (mounted) reload();
  }

  Future<void> editCover(BuildContext button, String uid) async {
    if (editingCover || widget.peer != null) return;
    final studio = widget.studio,
        stamp = studio.accountRevision,
        version = revision,
        anchor = anchorRect(button);
    bool active() =>
        mounted &&
        stamp == studio.accountRevision &&
        version == revision &&
        widget.peer == null;
    editingCover = true;
    try {
      final existing = await deviceCover;
      if (!active() || !button.mounted) return;
      final choose = await glassPopover<bool>(
        button,
        anchor,
        title: '本机主页背景',
        builder: (panel) => Column(
          children: [
            MenuLine(
              '选择背景原图',
              CupertinoIcons.photo,
              () => Navigator.pop(panel, true),
            ),
            MenuLine(
              '恢复默认背景',
              CupertinoIcons.cloud,
              existing == null ? null : () => Navigator.pop(panel, false),
              selected: existing == null,
            ),
          ],
        ),
      );
      if (!active() || choose == null) return;
      Uint8List? replacement;
      if (choose) {
        final file = await pickPhoto();
        if (file == null || !active()) return;
        if (await file.length() > ProfileCovers.maxBytes) {
          throw const FormatException('请选择 20 MB 以内的图片');
        }
        replacement = await file.readAsBytes();
      }
      if (!active() || (await studio.viewer)?.id != uid || !active()) return;
      await studio.profileCovers.set(uid, replacement);
      if (active()) {
        setState(() => deviceCover = optional(studio.profileCovers.read(uid)));
      }
    } catch (error) {
      if (active()) {
        studio.notifyUser(
          error is FormatException ? error.message : '未能设置背景，原背景已保留',
        );
      }
    } finally {
      editingCover = false;
    }
  }

  Widget messagePeer() => ActionPill(
    '发私信',
    primary: true,
    key: const ValueKey('message-user'),
    onTap: () => openSocial(
      context,
      ConversationPage(studio: widget.studio, peer: widget.peer!),
    ),
    icon: CupertinoIcons.text_bubble,
  );
  Widget profileBody(SocialUser? user) {
    final side = pageInset(MediaQuery.sizeOf(context).width);
    final bottom = widget.embedded
        ? dockClearance(widget.studio.current != null)
        : detailClearance(widget.studio.current != null);
    if (user == null && widget.peer == null) {
      return SingleChildScrollView(
        key: const ValueKey('profile-guest'),
        padding: EdgeInsets.fromLTRB(side, 12, side, bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.showHeading)
              Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: Text('登录网易云', style: type(30, weight: FontWeight.w700)),
              ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SavedAccountsStrip(
                    studio: widget.studio,
                    onSwitched: () {
                      if (mounted) reload();
                    },
                  ),
                  AccountAuthCard(
                    call: widget.studio.backend.runFeature,
                    onAccountChanged: () {
                      widget.studio.refreshAccount();
                      if (mounted) reload();
                    },
                  ),
                  if (widget.studio.localLibrary != null) ...[
                    const SizedBox(height: 14),
                    ActionPill(
                      '本地音乐',
                      key: const ValueKey('profile-guest-local-music'),
                      icon: CupertinoIcons.folder,
                      onTap: () => openSocial(
                        context,
                        LocalMusicPage(
                          studio: widget.studio,
                          embedded: false,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    }
    return CustomScrollView(
      key: ValueKey('profile-${user?.id ?? 'guest'}'),
      physics: studioScrollPhysics(pullToRefresh: true),
      slivers: [
        GlassRefresh(
          onRefresh: () async {
            reload();
            await future;
          },
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side, 10, side, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.showHeading)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 13),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      runSpacing: 4,
                      children: [
                        Text(
                          widget.peer == null ? '我的主页' : '音乐主页',
                          style: type(30, weight: FontWeight.w700),
                        ),
                        if (widget.peer != null) messagePeer(),
                      ],
                    ),
                  ),
                ProfileCard(
                  user: user,
                  background: background,
                  deviceCover: deviceCover,
                  onEditCover: user != null && widget.peer == null
                      ? (button) => editCover(button, user.id)
                      : null,
                  onConnections: user == null
                      ? null
                      : (followers) => openSocial(
                          context,
                          FeatureFrame(
                            name: followers ? '粉丝' : '关注',
                            player: widget.studio,
                            child: ListenableBuilder(
                              listenable: widget.studio,
                              builder: (context, _) => SocialFeed<SocialUser>(
                                bottom: detailClearance(
                                  widget.studio.current != null,
                                ),
                                load: (offset, _) => api.connections(
                                  user.id,
                                  offset,
                                  followers: followers,
                                ),
                                identity: (person) => person.id,
                                empty: followers ? '暂无可见粉丝' : '暂无可见关注',
                                loading: const TrackListSkeleton(
                                  count: 6,
                                  avatarCircle: true,
                                  showActions: false,
                                ),
                                loadingMore: const TrackListSkeleton(
                                  count: 2,
                                  avatarCircle: true,
                                  showActions: false,
                                ),
                                row: (person, _) => StudioRow(
                                  title: person.name,
                                  detail: person.signature,
                                  leading: SocialImage(person.avatar),
                                  onTap: () => openSocial(
                                    context,
                                    ProfilePage(
                                      studio: widget.studio,
                                      peer: person,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                  membership: membership,
                  total: total,
                  pendant: pendant,
                  onLogin: user == null ? login : null,
                  onArtist:
                      user != null &&
                          (user.artistId ?? widget.peer?.artistId) != null
                      ? () => openSocial(
                          context,
                          ArtistPage(
                            studio: widget.studio,
                            credit: ArtistCredit(
                              user.name,
                              artistId:
                                  (user.artistId ?? widget.peer?.artistId)!,
                              userId: user.id,
                            ),
                          ),
                        )
                      : null,
                  onArchive: widget.peer != null
                      ? null
                      : user == null
                      ? login
                      : () => openSocial(
                          context,
                          ListeningArchive(
                            studio: widget.studio,
                            owner: user.id,
                          ),
                        ),
                ),
                if (user != null && widget.peer == null)
                  FutureBuilder<Membership?>(
                    future: membership,
                    builder: (context, result) {
                      if (result.connectionState != ConnectionState.done) {
                        return const SizedBox.shrink();
                      }
                      final member = result.data ?? user.membership;
                      if (member == null ||
                          member.tier != MemberTier.standard) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: FreeListenBanner(
                          studio: widget.studio,
                          uid: user.id,
                        ),
                      );
                    },
                  ),
                if (user != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: _buildProfileActions(context, user),
                  ),
                const SizedBox(height: 15),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ModeSelector(
                      const ['歌单', '笔记'],
                      section,
                      (value) => setState(() => section = value),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 8,
                      children: [
                        if (widget.peer == null && user != null && section == 0)
                          Builder(
                            builder: (button) => RoundTool(
                              label: '管理歌单',
                              icon: CupertinoIcons.checkmark_alt_circle,
                              onTap: () => managePlaylists(
                                context,
                                widget.studio,
                                anchorRect(button),
                              ),
                            ),
                          ),
                        if (widget.peer == null && user != null && section == 0)
                          Builder(
                            builder: (button) => RoundTool(
                              label: '新建歌单',
                              icon: CupertinoIcons.folder_badge_plus,
                              onTap: () => createPlaylist(
                                context,
                                widget.studio,
                                anchorRect(button),
                              ),
                            ),
                          ),
                        if (widget.peer == null && user != null && section == 1)
                          Builder(
                            builder: (button) => RoundTool(
                              key: const ValueKey('compose-note'),
                              label: '发布笔记',
                              icon: CupertinoIcons.square_pencil,
                              onTap: () async {
                                if (await composeSocial(
                                      context,
                                      widget.studio,
                                      anchorRect(button),
                                    ) &&
                                    mounted) {
                                  setState(() => noteRevision++);
                                }
                              },
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (user == null)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(side, 8, side, bottom),
            sliver: SliverToBoxAdapter(
              child: softSwap(
                context,
                child: SocialNotice(
                  section == 0 ? '登录后查看歌单' : '登录后查看自己发布的笔记',
                  key: ValueKey(section),
                  icon: section == 0
                      ? CupertinoIcons.music_albums
                      : CupertinoIcons.doc_text,
                ),
              ),
            ),
          )
        else if (section == 0)
          ValueListenableBuilder(
            valueListenable: widget.studio.libraryRevision,
            builder: (context, libraryRevision, _) => _ProfilePlaylists(
              key: ValueKey('lists-${user.id}-$revision-$libraryRevision'),
              bottom: bottom,
              read: () => api.allPlaylists(user.id),
              row: (item) => CoverLink(
                key: ValueKey('profile-list-${item.id}'),
                cover: SocialImage(item.cover, person: false),
                title: item.name,
                layout: (art) => StudioRow(
                  leading: art,
                  title: item.name,
                  detail: '${item.count} 首',
                ),
                onOpen: () => openSocial(
                  context,
                  SocialPlaylistPage(studio: widget.studio, playlist: item),
                ),
              ),
            ),
          )
        else
          SocialFeed<SocialPost>(
            sliver: true,
            key: ValueKey('notes-${user.id}-$revision-$noteRevision'),
            start: -1,
            bottom: bottom,
            load: (before, _) => api.posts(before, author: user.id),
            identity: (item) => item.id,
            empty: '还没有发布笔记',
            loading: const PostFeedSkeleton(count: 3),
            loadingMore: const PostFeedSkeleton(count: 1),
            row: (item, items) => PostRow(
              item,
              studio: widget.studio,
              key: ValueKey('note-${item.id}'),
            ),
          ),
      ],
    );
  }

  Widget _buildProfileActions(BuildContext context, SocialUser user) {
    List<_ProfileActionItem> collect(SocialUser? viewer) {
      final items = <_ProfileActionItem>[];
      if (widget.peer == null) {
        items.add(
          _ProfileActionItem(
            key: const ValueKey('profile-account-manager'),
            label: '账号管理',
            icon: CupertinoIcons.person_2,
            onTap: () async {
              await openSocial(
                context,
                AccountManagementPage(studio: widget.studio),
              );
              if (mounted) reload();
            },
          ),
        );
        if (widget.studio.localLibrary != null) {
          items.add(
            _ProfileActionItem(
              key: const ValueKey('profile-local-music'),
              label: '本地音乐',
              icon: CupertinoIcons.folder,
              onTap: () => openSocial(
                context,
                LocalMusicPage(studio: widget.studio, embedded: false),
              ),
            ),
          );
        }
        items.add(
          _ProfileActionItem(
            key: const ValueKey('profile-cloud-disk'),
            label: '云盘歌曲',
            icon: CupertinoIcons.cloud,
            onTap: () => openSocial(
              context,
              FeatureFrame(
                name: '我的音乐云盘',
                player: widget.studio,
                child: ListeningShelvesPage(
                  destination: RoomDestination.cloud,
                  studio: widget.studio,
                  onPlaylist: (playlist) => openSocial(
                    context,
                    SocialPlaylistPage(
                      studio: widget.studio,
                      playlist: playlist,
                    ),
                  ),
                  showHeading: false,
                ),
              ),
            ),
          ),
        );
      } else if (viewer != null && viewer.id != user.id) {
        items.add(
          _ProfileActionItem(
            key: const ValueKey('profile-follow'),
            label: followed == true ? '已关注' : '关注',
            icon: followed == true
                ? CupertinoIcons.person_crop_circle_badge_checkmark
                : CupertinoIcons.person_badge_plus,
            accent: followed != true,
            onTap: followingBusy
                ? null
                : () async {
                    final next = followed != true;
                    if (!next &&
                        !await confirmFeature(
                          context,
                          '取消关注${user.name}？',
                          submit: '取消关注',
                        )) {
                      return;
                    }
                    if (!mounted || followingBusy) return;
                    setState(() => followingBusy = true);
                    try {
                      await api.follow(user.id, next);
                      if (mounted) {
                        setState(() => followed = next);
                      }
                    } catch (error) {
                      widget.studio.notifyUser(socialError(error));
                    } finally {
                      if (mounted) {
                        setState(() => followingBusy = false);
                      }
                    }
                  },
          ),
        );
      }
      return items;
    }

    if (widget.peer == null) {
      return _ProfileActionBar(items: collect(null));
    }
    return FutureBuilder<SocialUser?>(
      future: widget.studio.viewer,
      builder: (context, snapshot) =>
          _ProfileActionBar(items: collect(snapshot.data)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = FutureBuilder<SocialUser?>(
      future: future,
      builder: (context, result) {
        if (result.connectionState != ConnectionState.done) {
          return softSwap(
            context,
            expand: true,
            child: const ProfileSkeleton(key: ValueKey('loading')),
          );
        }
        if (result.hasError) {
          return softSwap(
            context,
            expand: true,
            child: Center(
              key: const ValueKey('error'),
              child: SocialNotice(socialError(result.error), onAction: reload),
            ),
          );
        }
        return softSwap(context, expand: true, child: profileBody(result.data));
      },
    );
    return widget.embedded
        ? content
        : FeatureFrame(
            name: widget.peer?.name ?? '我的主页',
            player: widget.studio,
            child: content,
          );
  }
}

class _ProfileActionItem {
  const _ProfileActionItem({
    required this.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.accent = false,
  });
  final Key key;
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool accent;
}

class _ProfileActionBar extends StatelessWidget {
  const _ProfileActionBar({required this.items});
  final List<_ProfileActionItem> items;

  Widget _cell(
    BuildContext context,
    _ProfileActionItem item, {
    bool expand = true,
    bool dense = false,
  }) {
    final colors = palette(context);
    final ink = item.accent ? colors.accent : colors.ink;
    final iconInk = item.accent ? colors.accent : colors.muted;
    final body = SpringTap(
      key: item.key,
      label: item.label,
      onTap: item.onTap,
      hint: false,
      child: Center(
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: expand ? (dense ? 4 : 6) : 14,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: dense ? 4 : 5,
            children: [
              Icon(item.icon, size: dense ? 14.5 : 15.5, color: iconInk),
              Flexible(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type(
                    dense ? 12.5 : 13,
                    weight: FontWeight.w600,
                    color: ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return expand ? Expanded(child: body) : body;
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final colors = palette(context);
    final decoration = BoxDecoration(
      color: colors.surface,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: colors.high ? colors.line : colors.rule),
    );
    if (items.length == 1) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          key: const ValueKey('profile-action-bar'),
          height: 40,
          decoration: decoration,
          child: _cell(context, items.first, expand: false),
        ),
      );
    }
    final dense = items.length >= 4;
    return Container(
      key: const ValueKey('profile-action-bar'),
      height: 44,
      decoration: decoration,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Center(
                child: Container(
                  width: 1,
                  height: 18,
                  color: colors.rule,
                ),
              ),
            _cell(context, items[i], dense: dense),
          ],
        ],
      ),
    );
  }
}

class _ProfilePlaylists extends StatefulWidget {
  const _ProfilePlaylists({
    super.key,
    required this.read,
    required this.row,
    required this.bottom,
  });
  final Future<List<SocialPlaylist>> Function() read;
  final Widget Function(SocialPlaylist) row;
  final double bottom;
  @override
  State<_ProfilePlaylists> createState() => _ProfilePlaylistsState();
}

class _ProfilePlaylistsState extends State<_ProfilePlaylists> {
  late Future<List<SocialPlaylist>> data = widget.read();
  String query = '';
  PlaylistOrder order = PlaylistOrder.original;
  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: EdgeInsets.fromLTRB(
      pageInset(MediaQuery.sizeOf(context).width),
      10,
      pageInset(MediaQuery.sizeOf(context).width),
      widget.bottom,
    ),
    sliver: FutureBuilder<List<SocialPlaylist>>(
      future: data,
      builder: (context, result) {
        if (result.hasError) {
          return SliverToBoxAdapter(
            child: SocialNotice(
              socialError(result.error),
              onAction: () => setState(() => data = widget.read()),
            ),
          );
        }
        final source = result.data;
        if (source == null || source.isEmpty) {
          return SliverToBoxAdapter(
            child: source == null
                ? const TrackListSkeleton(count: 6, showActions: false)
                : const SocialNotice('暂无公开歌单'),
          );
        }
        final visible = order.apply(source, query);
        return SliverMainAxisGroup(
          slivers: [
            SliverToBoxAdapter(
              child: Row(
                children: [
                  Expanded(
                    child: SearchControl(
                      id: 'profile-playlist-search',
                      hint: '搜索歌单',
                      onChanged: (text) => setState(() => query = text),
                    ),
                  ),
                  Builder(
                    builder: (button) => RoundTool(
                      key: const ValueKey('profile-playlist-sort'),
                      label: '排序：${order.label}',
                      icon: CupertinoIcons.sort_down,
                      onTap: () async {
                        final choice = await glassPopover<PlaylistOrder>(
                          context,
                          anchorRect(button),
                          title: '歌单排序',
                          builder: (context) => Column(
                            children: [
                              for (final value in PlaylistOrder.values)
                                MenuLine(
                                  value.label,
                                  CupertinoIcons.sort_down,
                                  () => Navigator.pop(context, value),
                                  selected: order == value,
                                ),
                            ],
                          ),
                        );
                        if (choice != null && mounted) {
                          setState(() => order = choice);
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
            if (visible.isEmpty)
              const SliverToBoxAdapter(child: SocialNotice('没有匹配的歌单'))
            else
              SliverList.builder(
                itemCount: visible.length,
                itemBuilder: (context, index) => widget.row(visible[index]),
              ),
          ],
        );
      },
    ),
  );
}
