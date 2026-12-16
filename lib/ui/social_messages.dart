import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../api/netease.dart';
import '../features/social.dart';
import '../features/service.dart';
import '../studio/controller.dart';
import 'artist_page.dart';
import 'cloud_art.dart';
import 'design.dart';
import 'feature_account.dart';
import 'feature_layout.dart';
import 'frosted.dart';
import 'mv_player.dart';
import 'social_profile.dart';
import 'social_post.dart';
import 'social_compose.dart';
import '../studio/track.dart';
import 'glass_popover.dart';
import 'song_tools.dart';
import 'social_widgets.dart';
import 'together_page.dart';

class MessagesPage extends StatefulWidget {
  const MessagesPage({
    super.key,
    required this.studio,
    required this.showFriends,
    required this.onShowFriendsChanged,
    this.showHeading = true,
  });
  final StudioController studio;
  final bool showHeading, showFriends;
  final ValueChanged<bool> onShowFriendsChanged;
  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends State<MessagesPage> {
  late final api = SocialApi(widget.studio.backend.runFeature);
  late Future<SocialUser?> viewer = api.me();
  int feedRevision = 0;
  void reload() => setState(() => viewer = api.me());
  Future<void> login() async {
    await openSocial(
      context,
      QrAccountPage(
        call: widget.studio.backend.runFeature,
        onAccountChanged: widget.studio.refreshAccount,
      ),
    );
    if (mounted) reload();
  }

  @override
  Widget build(BuildContext context) {
    final side = pageInset(MediaQuery.sizeOf(context).width);
    final mode = widget.showFriends ? 1 : 0;
    return Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(side, 13, side, 8),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 7,
                children: [
                  if (widget.showHeading)
                    Text('消息', style: type(30, weight: FontWeight.w700)),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: ModeSelector(
                          const ['私信', '朋友圈'],
                          mode,
                          (value) => widget.onShowFriendsChanged(value == 1),
                        ),
                      ),
                      ListenableBuilder(
                        listenable: widget.studio.together,
                        builder: (context, _) {
                          final inRoom = widget.studio.together.room != null;
                          return reveal(
                            context,
                            mode == 0
                                ? Padding(
                                    padding: const EdgeInsets.only(left: 8),
                                    child: inRoom
                                        ? TogetherLivePill(
                                            key: const ValueKey(
                                              'open-together',
                                            ),
                                            studio: widget.studio,
                                            compact: true,
                                          )
                                        : RoundTool(
                                            key: const ValueKey(
                                              'open-together',
                                            ),
                                            label:
                                                widget.studio.together.enabled
                                                ? '一起听'
                                                : '一起听（未开启）',
                                            icon: CupertinoIcons.headphones,
                                            size: 36,
                                            iconSize: 18,
                                            color:
                                                widget.studio.together.enabled
                                                ? palette(context).accent
                                                : palette(context).muted,
                                            onTap: () => openSocial(
                                              context,
                                              TogetherPage(widget.studio),
                                            ),
                                          ),
                                  )
                                : null,
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<SocialUser?>(
                future: viewer,
                builder: (context, result) {
                  final account = result.data;
                  return softSwap(
                    context,
                    expand: true,
                    child: result.connectionState != ConnectionState.done
                        ? (mode == 0
                              ? TrackListSkeleton(
                                  count: 6,
                                  avatarCircle: true,
                                  showActions: false,
                                  scrollable: true,
                                  padding: EdgeInsets.fromLTRB(
                                    side,
                                    12,
                                    side,
                                    dockClearance(
                                      widget.studio.current != null,
                                    ),
                                  ),
                                )
                              : PostFeedSkeleton(
                                  count: 3,
                                  scrollable: true,
                                  padding: EdgeInsets.fromLTRB(
                                    side,
                                    12,
                                    side,
                                    dockClearance(
                                      widget.studio.current != null,
                                    ),
                                  ),
                                ))
                        : result.hasError
                        ? Center(
                            child: SocialNotice(
                              socialError(result.error),
                              onAction: reload,
                            ),
                          )
                        : account == null
                        ? Center(
                            child: SocialNotice(
                              key: ValueKey(mode),
                              mode == 0 ? '登录后查看私信' : '登录后查看朋友圈',
                              label: '扫码登录',
                              icon: mode == 0
                                  ? CupertinoIcons.envelope
                                  : CupertinoIcons.person_2,
                              onAction: login,
                            ),
                          )
                        : mode == 0
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ListenableBuilder(
                                listenable: widget.studio.together,
                                builder: (context, _) {
                                  final hasInvite =
                                      widget.studio.together.incomingInvite !=
                                          null &&
                                      widget.studio.together.room == null;
                                  if (!hasInvite) {
                                    return const SizedBox.shrink();
                                  }
                                  return Padding(
                                    padding: EdgeInsets.fromLTRB(
                                      side,
                                      4,
                                      side,
                                      8,
                                    ),
                                    child: TogetherInviteBanner(
                                      studio: widget.studio,
                                    ),
                                  );
                                },
                              ),
                              Expanded(
                                child: InboxPage(
                                  studio: widget.studio,
                                  viewer: account,
                                  embedded: true,
                                ),
                              ),
                            ],
                          )
                        : SocialFeed<SocialPost>(
                            key: ValueKey(
                              'friends-${account.id}-$feedRevision',
                            ),
                            header: Align(
                              alignment: Alignment.centerRight,
                              child: Builder(
                                builder: (button) => RoundTool(
                                  key: const ValueKey('compose-feed-note'),
                                  label: '发布笔记',
                                  icon: CupertinoIcons.square_pencil,
                                  onTap: () async {
                                    if (await composeSocial(
                                          context,
                                          widget.studio,
                                          anchorRect(button),
                                        ) &&
                                        mounted) {
                                      setState(() => feedRevision++);
                                    }
                                  },
                                ),
                              ),
                            ),
                            start: -1,
                            bottom: dockClearance(
                              widget.studio.current != null,
                            ),
                            loading: const PostFeedSkeleton(count: 3),
                            loadingMore: const PostFeedSkeleton(count: 1),
                            load: (before, _) => api.posts(before),
                            identity: (item) => item.id,
                            empty: '朋友圈还没有动态',
                            row: (item, items) => PostRow(
                              item,
                              studio: widget.studio,
                              key: ValueKey('friend-post-${item.id}'),
                              onAuthor: () => openSocial(
                                context,
                                ProfilePage(
                                  studio: widget.studio,
                                  peer: item.author,
                                ),
                              ),
                            ),
                          ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class InboxPage extends StatefulWidget {
  const InboxPage({
    super.key,
    required this.studio,
    required this.viewer,
    this.embedded = false,
  });
  final StudioController studio;
  final SocialUser viewer;
  final bool embedded;
  @override
  State<InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends State<InboxPage> {
  int revision = 0;
  @override
  Widget build(BuildContext context) {
    final content = ListenableBuilder(
      listenable: widget.studio,
      builder: (context, _) => SocialFeed<SocialThread>(
        key: ValueKey(revision),
        bottom: widget.embedded
            ? dockClearance(widget.studio.current != null)
            : detailClearance(widget.studio.current != null),
        load: (offset, _) async => widget.studio.threadReads.apply(
          widget.viewer.id,
          await SocialApi(widget.studio.backend.runFeature)
              .inbox(widget.viewer.id, offset),
        ),
        identity: (item) => item.peer.id,
        empty: '暂无私信',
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
        row: (item, items) => StudioRow(
          key: ValueKey('thread-${item.peer.id}'),
          leading: SocialImage(item.peer.avatar),
          title: item.peer.name,
          detail: item.preview,
          trailing: item.unread > 0
              ? Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: palette(context).accentWash,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    item.unread > 99 ? '99+' : '${item.unread}',
                    style: mono(12, color: palette(context).accent),
                  ),
                )
              : null,
          onTap: () async {
            await openSocial(
              context,
              ConversationPage(
                studio: widget.studio,
                peer: item.peer,
                viewer: widget.viewer,
                onRead: () =>
                    widget.studio.threadReads.mark(widget.viewer.id, item),
              ),
            );
            if (mounted) setState(() => revision++);
          },
        ),
      ),
    );
    return widget.embedded
        ? content
        : FeatureFrame(name: '私信', player: widget.studio, child: content);
  }
}

class ConversationPage extends StatefulWidget {
  const ConversationPage({
    super.key,
    required this.studio,
    required this.peer,
    this.viewer,
    this.onRead,
  });
  final StudioController studio;
  final SocialUser peer;
  final SocialUser? viewer;
  final Future<void> Function()? onRead;
  @override
  State<ConversationPage> createState() => _ConversationPageState();
}

class _ConversationPageState extends State<ConversationPage> {
  late final api = SocialApi(widget.studio.backend.runFeature);
  final draft = TextEditingController(), scroll = ScrollController();
  final timeline = <SocialMessage>[];
  SocialUser? viewer;
  int? next = 0;
  bool loading = false,
      sending = false,
      guest = false,
      initial = true,
      retryRefresh = false;
  String? readError, sendError;
  String? arriving;
  StudioTrack? attachment;
  @override
  void initState() {
    super.initState();
    viewer = widget.viewer;
    read();
  }

  Future<void> read({bool refresh = false}) async {
    if (loading || sending || !refresh && next == null) return;
    setState(() {
      loading = true;
      readError = null;
    });
    try {
      viewer ??= await api.me();
      if (!mounted) return;
      guest = viewer == null;
      if (guest) return;
      final page = await api.history(widget.peer.id, refresh ? 0 : next!);
      if (!mounted) return;
      if (initial || refresh || next == 0) await widget.onRead?.call();
      if (!mounted) return;
      setState(() {
        if (refresh) {
          final sent = timeline
              .where((item) => item.id.startsWith('sent:'))
              .toList();
          for (final item in page.items.where(
            (item) => item.sender == viewer!.id,
          )) {
            final index = sent.indexWhere(
              (local) =>
                  local.song?.id == item.song?.id &&
                  local.invite?.roomId == item.invite?.roomId &&
                  local.playlist?.id == item.playlist?.id &&
                  local.text == item.text &&
                  (local.time - item.time).abs() < 120000,
            );
            if (index >= 0) sent.removeAt(index);
          }
          timeline
            ..clear()
            ..addAll(sent);
        }
        final known = timeline.map((item) => item.id).toSet();
        timeline.addAll(page.items.where((item) => known.add(item.id)));
        next = page.next;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          readError = socialError(error);
          retryRefresh = refresh;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          initial = false;
          loading = false;
        });
      }
    }
  }

  Future<void> send() async {
    final text = draft.text.trim(), song = attachment;
    if ((text.isEmpty && song == null) ||
        viewer == null ||
        viewer!.id == widget.peer.id ||
        sending ||
        loading) {
      return;
    }
    setState(() {
      sending = true;
      sendError = null;
    });
    try {
      final revision = widget.studio.accountRevision;
      if ((await api.me())?.id != viewer!.id ||
          revision != widget.studio.accountRevision) {
        throw const FeatureFailure('账号已切换，请重新打开对话');
      }
      if (!mounted) return;
      if (song != null) {
        await api.sendSong(widget.peer.id, song, text: text);
      } else {
        await api.send(widget.peer.id, text);
      }
      if (!mounted) return;
      final now = DateTime.now().millisecondsSinceEpoch;
      setState(() {
        arriving = 'sent:${DateTime.now().microsecondsSinceEpoch}';
        timeline.insert(
          0,
          SocialMessage(arriving!, viewer!.id, text, now, song: song),
        );
        attachment = null;
        draft.clear();
      });
      if (scroll.hasClients) {
        if (quiet(context)) {
          scroll.jumpTo(0);
        } else {
          unawaited(
            scroll.animateTo(
              0,
              duration: motionTime(context, stateDuration),
              curve: stateEase,
            ),
          );
        }
      }
    } catch (error) {
      if (mounted) setState(() => sendError = socialError(error));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> _inviteTogether() async {
    if (sending || loading || viewer == null || viewer!.id == widget.peer.id) {
      return;
    }
    final ok = await confirmFeature(
      context,
      '邀请 ${widget.peer.name} 一起听？',
      detail: '将自动创建一起听房间并通过私信发送邀请卡片。',
      submit: '发送邀请',
    );
    if (!ok || !mounted) return;
    setState(() {
      sending = true;
      sendError = null;
    });
    try {
      final inviteUri = await widget.studio.together.inviteFriend(widget.peer);
      if (!mounted) return;
      final parsedInvite = SocialMessageInvite.parseSources([
        inviteUri.toString(),
      ]);
      final now = DateTime.now().millisecondsSinceEpoch;
      setState(() {
        arriving = 'sent:${DateTime.now().microsecondsSinceEpoch}';
        timeline.insert(
          0,
          SocialMessage(arriving!, viewer!.id, '', now, invite: parsedInvite),
        );
      });
      widget.studio.notifyUser('已向 ${widget.peer.name} 发送一起听邀请');
      if (scroll.hasClients) {
        if (quiet(context)) {
          scroll.jumpTo(0);
        } else {
          unawaited(
            scroll.animateTo(
              0,
              duration: motionTime(context, stateDuration),
              curve: stateEase,
            ),
          );
        }
      }
    } catch (error) {
      if (mounted) setState(() => sendError = socialError(error));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  void dispose() {
    draft.dispose();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final peer = widget.peer;
    return FeatureFrame(
      name: peer.name,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          if (viewer != null && peer.id != viewer!.id)
            RoundTool(
              key: const ValueKey('conversation-invite-together'),
              label: '邀请一起听',
              icon: CupertinoIcons.headphones,
              color: palette(context).accent,
              onTap: loading || sending ? null : _inviteTogether,
            ),
          RoundTool(
            label: '刷新对话',
            icon: CupertinoIcons.refresh,
            onTap: loading || sending ? null : () => read(refresh: true),
          ),
          RoundTool(
            label: '查看主页',
            icon: CupertinoIcons.person,
            onTap: () => openSocial(
              context,
              ProfilePage(studio: widget.studio, peer: peer),
            ),
          ),
        ],
      ),
      child: softSwap(
        context,
        expand: true,
        child: guest
            ? Center(
                child: SocialNotice(
                  '登录后查看私信',
                  label: '扫码登录',
                  onAction: () async {
                    await openSocial(
                      context,
                      QrAccountPage(
                        call: widget.studio.backend.runFeature,
                        onAccountChanged: widget.studio.refreshAccount,
                      ),
                    );
                    if (mounted) read(refresh: true);
                  },
                ),
              )
            : Column(
                children: [
                  Expanded(
                    child: softSwap(
                      context,
                      expand: true,
                      child: initial
                          ? const ConversationSkeleton(key: ValueKey('loading'))
                          : readError != null && timeline.isEmpty
                          ? Center(
                              key: const ValueKey('error'),
                              child: SocialNotice(
                                readError!,
                                onAction: () => read(refresh: true),
                              ),
                            )
                          : ListView.builder(
                              controller: scroll,
                              reverse: true,
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.all(16),
                              itemCount: timeline.length + 1,
                              itemBuilder: (context, index) {
                                if (index == timeline.length) {
                                  if (readError != null) {
                                    return softSwap(
                                      context,
                                      child: SocialNotice(
                                        key: const ValueKey('error'),
                                        readError!,
                                        onAction: () =>
                                            read(refresh: retryRefresh),
                                      ),
                                    );
                                  }
                                  if (loading) {
                                    return softSwap(
                                      context,
                                      child: const ConversationSkeleton(
                                        key: ValueKey('loading'),
                                        count: 2,
                                        scrollable: false,
                                      ),
                                    );
                                  }
                                  if (timeline.isEmpty) {
                                    return softSwap(
                                      context,
                                      child: const SocialNotice('暂无聊天记录'),
                                    );
                                  }
                                  return softSwap(
                                    context,
                                    child: next == null
                                        ? const SizedBox.shrink()
                                        : Center(
                                            child: ActionPill(
                                              '更早的消息',
                                              onTap: read,
                                            ),
                                          ),
                                  );
                                }
                                final message = timeline[index],
                                    mine = message.sender == viewer?.id;
                                final bubble = Align(
                                  key: ValueKey('message-${message.id}'),
                                  alignment: mine
                                      ? Alignment.centerRight
                                      : Alignment.centerLeft,
                                  child: Container(
                                    constraints: BoxConstraints(
                                      maxWidth:
                                          MediaQuery.sizeOf(context).width *
                                          .73,
                                    ),
                                    margin: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 15,
                                      vertical: 11,
                                    ),
                                    decoration: BoxDecoration(
                                      color: mine
                                          ? palette(context).accentWash
                                          : palette(context).surface,
                                      borderRadius: BorderRadius.circular(23),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (message.invite case final inv?)
                                          _MessageInviteCard(
                                            key: ValueKey(
                                              'message-invite-${message.id}',
                                            ),
                                            studio: widget.studio,
                                            invite: inv,
                                            mine: mine,
                                            sentAtMs: message.time,
                                          ),
                                        if (message.song case final song?)
                                          _MessageSongCard(
                                            key: ValueKey(
                                              'message-song-${message.id}',
                                            ),
                                            studio: widget.studio,
                                            song: song,
                                          ),
                                        if (message.playlist
                                            case final playlist?)
                                          _MessagePlaylistCard(
                                            key: ValueKey(
                                              'message-playlist-${message.id}',
                                            ),
                                            studio: widget.studio,
                                            playlist: playlist,
                                          ),
                                        if (message.album case final album?)
                                          _MessageAlbumCard(
                                            key: ValueKey(
                                              'message-album-${message.id}',
                                            ),
                                            studio: widget.studio,
                                            album: album,
                                          ),
                                        if (message.mv case final mv?)
                                          _MessageMvCard(
                                            key: ValueKey(
                                              'message-mv-${message.id}',
                                            ),
                                            studio: widget.studio,
                                            mv: mv,
                                          ),
                                        if (message.image case final img?)
                                          _MessageImageAttachment(
                                            key: ValueKey(
                                              'message-image-${message.id}',
                                            ),
                                            url: img,
                                          ),
                                        if (message.card case final card?)
                                          _MessageGeneralCard(
                                            key: ValueKey(
                                              'message-card-${message.id}',
                                            ),
                                            card: card,
                                          ),
                                        if (message.text.isNotEmpty)
                                          Padding(
                                            padding: EdgeInsets.only(
                                              top: message.hasAttachment
                                                  ? 8
                                                  : 0,
                                            ),
                                            child: CopyText(
                                              message.text,
                                              style: type(15),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                                if (message.id != arriving || quiet(context)) {
                                  return bubble;
                                }
                                return TweenAnimationBuilder<double>(
                                  key: ValueKey('arrival-${message.id}'),
                                  duration: const Duration(milliseconds: 155),
                                  curve: cleanEase,
                                  tween: Tween(begin: 0, end: 1),
                                  onEnd: () {
                                    if (arriving == message.id) arriving = null;
                                  },
                                  builder: (context, value, child) => Opacity(
                                    opacity: value,
                                    child: Transform.translate(
                                      offset: Offset(0, 5 * (1 - value)),
                                      child: child,
                                    ),
                                  ),
                                  child: bubble,
                                );
                              },
                            ),
                    ),
                  ),
                  reveal(
                    context,
                    sendError == null
                        ? null
                        : Padding(
                            key: ValueKey(sendError),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 5,
                            ),
                            child: Text(
                              sendError!,
                              style: type(13, color: palette(context).error),
                            ),
                          ),
                  ),
                  reveal(
                    context,
                    attachment == null
                        ? null
                        : StudioRow(
                            title: attachment!.title,
                            detail: attachment!.credit,
                            leading: SocialImage(
                              attachment!.art,
                              size: 36,
                              person: false,
                              radius: 8,
                            ),
                            trailing: RoundTool(
                              label: '移除歌曲',
                              size: 34,
                              icon: CupertinoIcons.xmark,
                              onTap: sending
                                  ? null
                                  : () => setState(() => attachment = null),
                            ),
                          ),
                  ),
                  reveal(
                    context,
                    viewer == null || peer.id == viewer!.id
                        ? null
                        : Padding(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                            child: FrostedSurface(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: GlassInput(
                                        key: const ValueKey('message-draft'),
                                        controller: draft,
                                        readOnly: sending,
                                        minLines: 1,
                                        maxLines: 4,
                                        onChanged: (_) => setState(() {}),
                                        placeholder: '写私信',
                                        decoration: null,
                                      ),
                                    ),
                                    RoundTool(
                                      key: const ValueKey('message-pick-song'),
                                      label: '附上歌曲',
                                      size: 38,
                                      icon: CupertinoIcons.music_note_2,
                                      onTap: loading || sending
                                          ? null
                                          : () async {
                                              final song =
                                                  await chooseSocialSong(
                                                    context,
                                                    widget.studio,
                                                  );
                                              if (mounted && song != null) {
                                                setState(
                                                  () => attachment = song,
                                                );
                                              }
                                            },
                                    ),
                                    const SizedBox(width: 6),
                                    RoundTool(
                                      key: const ValueKey('message-send'),
                                      label: '发送私信',
                                      icon: CupertinoIcons.arrow_up_circle_fill,
                                      color: palette(context).accent,
                                      onTap:
                                          sending ||
                                              loading ||
                                              (draft.text.trim().isEmpty &&
                                                  attachment == null)
                                          ? null
                                          : send,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _MessageCardTag extends StatelessWidget {
  const _MessageCardTag(this.label, {this.icon});
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: colors.accent.withValues(alpha: colors.dark ? .2 : .11),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: colors.accent),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: type(10.5, color: colors.accent, weight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _MessageSongCard extends StatefulWidget {
  const _MessageSongCard({super.key, required this.studio, required this.song});
  final StudioController studio;
  final StudioTrack song;

  @override
  State<_MessageSongCard> createState() => _MessageSongCardState();
}

class _MessageSongCardState extends State<_MessageSongCard> {
  late StudioTrack _song = widget.song;

  @override
  void initState() {
    super.initState();
    if (_song.duration == Duration.zero &&
        _song.title == '分享单曲' &&
        !_song.isLocal) {
      unawaited(_hydrate());
    }
  }

  Future<void> _hydrate() async {
    try {
      final reply = FeatureReply(
        await widget.studio.backend.runFeature(NeteaseEndpoint.songDetail, {
          'ids': _song.remoteId,
        }),
      );
      reply.requireSuccess();
      final songs = reply.body is Map ? reply.body['songs'] : null;
      if (songs is List && songs.isNotEmpty) {
        final loaded = StudioTrack.fromCloud(songs.first);
        if (loaded != null && mounted) {
          setState(() => _song = loaded);
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return ListenableBuilder(
      listenable: widget.studio,
      builder: (context, _) {
        final active = widget.studio.current?.id == _song.id;
        return GestureDetector(
          onSecondaryTapUp: (details) => songTools(
            context,
            widget.studio,
            _song,
            details.globalPosition & const Size(1, 1),
          ),
          onLongPressStart: (details) => songTools(
            context,
            widget.studio,
            _song,
            details.globalPosition & const Size(1, 1),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 296),
            child: SpringTap(
              label: '播放单曲 ${_song.title}',
              radius: 16,
              onTap: () => widget.studio.playInsertedNext(_song),
              child: Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: colors.fill.withValues(alpha: colors.dark ? .46 : .52),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: active
                        ? colors.accent.withValues(alpha: .42)
                        : colors.line.withValues(alpha: .42),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SocialImage(_song.art, size: 46, radius: 11, person: false),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const _MessageCardTag(
                                '单曲',
                                icon: CupertinoIcons.music_note,
                              ),
                              if (_song.hasMv) ...[
                                const SizedBox(width: 5),
                                MvBadge(
                                  track: _song,
                                  compact: true,
                                  onTap: () =>
                                      openSongMv(context, widget.studio, _song),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type(
                              14.5,
                              color: active ? colors.accent : colors.ink,
                              weight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            _song.credit,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type(12, color: colors.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Icon(
                      active && widget.studio.playing
                          ? CupertinoIcons.waveform
                          : CupertinoIcons.play_fill,
                      size: 16,
                      color: colors.accent,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MessagePlaylistCard extends StatefulWidget {
  const _MessagePlaylistCard({
    super.key,
    required this.studio,
    required this.playlist,
  });
  final StudioController studio;
  final SocialPlaylist playlist;

  @override
  State<_MessagePlaylistCard> createState() => _MessagePlaylistCardState();
}

class _MessagePlaylistCardState extends State<_MessagePlaylistCard> {
  late SocialPlaylist _playlist = widget.playlist;

  @override
  void initState() {
    super.initState();
    if (_playlist.count == 0 && _playlist.name == '分享歌单') {
      unawaited(_hydrate());
    }
  }

  Future<void> _hydrate() async {
    try {
      final reply = FeatureReply(
        await widget.studio.backend.runFeature(NeteaseEndpoint.playlistDetail, {
          'id': _playlist.id,
        }),
      );
      reply.requireSuccess();
      final raw = reply.body is Map ? reply.body['playlist'] : null;
      final loaded = SocialPlaylist.parse(raw);
      if (loaded != null && mounted) {
        setState(() => _playlist = loaded);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final meta = [
      if (_playlist.ownerName != null && _playlist.ownerName!.isNotEmpty)
        _playlist.ownerName!,
      if (_playlist.count > 0) '${_playlist.count} 首',
    ].join(' · ');
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 296),
      child: SpringTap(
        label: '打开歌单 ${_playlist.name}',
        radius: 16,
        onTap: () => openSocial(
          context,
          SocialPlaylistPage(studio: widget.studio, playlist: _playlist),
        ),
        child: Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: colors.fill.withValues(alpha: colors.dark ? .46 : .52),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.line.withValues(alpha: .42)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SocialImage(_playlist.cover, size: 48, radius: 11, person: false),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _MessageCardTag(
                      '歌单',
                      icon: CupertinoIcons.music_note_list,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _playlist.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type(14.5, weight: FontWeight.w700),
                    ),
                    if (meta.isNotEmpty)
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: type(12, color: colors.muted),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                CupertinoIcons.chevron_forward,
                size: 14,
                color: colors.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageAlbumCard extends StatelessWidget {
  const _MessageAlbumCard({
    super.key,
    required this.studio,
    required this.album,
  });
  final StudioController studio;
  final HeardAlbum album;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 296),
      child: SpringTap(
        label: '打开专辑 ${album.name}',
        radius: 16,
        onTap: () =>
            openSocial(context, AlbumPage(studio: studio, album: album)),
        child: Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: colors.fill.withValues(alpha: colors.dark ? .46 : .52),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.line.withValues(alpha: .42)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SocialImage(album.cover, size: 48, radius: 11, person: false),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _MessageCardTag(
                      '专辑',
                      icon: CupertinoIcons.music_albums,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      album.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type(14.5, weight: FontWeight.w700),
                    ),
                    if (album.artist.isNotEmpty)
                      Text(
                        album.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: type(12, color: colors.muted),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                CupertinoIcons.chevron_forward,
                size: 14,
                color: colors.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageMvCard extends StatelessWidget {
  const _MessageMvCard({super.key, required this.studio, required this.mv});
  final StudioController studio;
  final SocialMessageMv mv;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 296),
      child: SpringTap(
        label: '观看 MV ${mv.name}',
        radius: 16,
        onTap: () => openSongMv(context, studio, mv.toTrack()),
        child: Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: colors.fill.withValues(alpha: colors.dark ? .46 : .52),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.line.withValues(alpha: .42)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 68,
                  height: 44,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      mv.cover == null
                          ? ColoredBox(color: colors.fill)
                          : CloudArt(
                              mv.cover!,
                              fit: BoxFit.cover,
                              pixels: 240,
                              placeholder: ColoredBox(color: colors.fill),
                            ),
                      ColoredBox(
                        color: const Color(0x40000000),
                        child: Center(
                          child: Transform.translate(
                            offset: opticalIconOffset(
                              CupertinoIcons.play_fill,
                              16,
                            ),
                            child: const Icon(
                              CupertinoIcons.play_fill,
                              size: 16,
                              color: white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _MessageCardTag(
                      'MV',
                      icon: CupertinoIcons.play_rectangle,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      mv.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type(14.5, weight: FontWeight.w700),
                    ),
                    if (mv.artist.isNotEmpty)
                      Text(
                        mv.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: type(12, color: colors.muted),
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

class _MessageInviteCard extends StatefulWidget {
  const _MessageInviteCard({
    super.key,
    required this.studio,
    required this.invite,
    required this.mine,
    required this.sentAtMs,
  });
  final StudioController studio;
  final SocialMessageInvite invite;
  final bool mine;
  final int sentAtMs;

  @override
  State<_MessageInviteCard> createState() => _MessageInviteCardState();
}

class _MessageInviteCardState extends State<_MessageInviteCard> {
  bool _busy = false;
  bool? _expired;

  @override
  void initState() {
    super.initState();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final stale =
        widget.sentAtMs > 0 && (nowMs - widget.sentAtMs) > 35 * 60 * 1000;
    if (stale) {
      _expired = true;
    } else if (!widget.mine) {
      unawaited(_checkStatus());
    }
  }

  Future<void> _checkStatus() async {
    try {
      final reply = FeatureReply(
        await widget.studio.backend.runFeature(
          NeteaseEndpoint.listentogetherRoomCheck,
          {'roomId': widget.invite.roomId},
        ),
      );
      if (!reply.ok || reply.data is! Map) return;
      final data = reply.data as Map;
      final joinable = data['joinable'];
      final status = '${data['status'] ?? ''}'.toUpperCase();
      final isExpired =
          joinable == false ||
          const {'FULL', 'END', 'EXPIRED', 'INVALID'}.contains(status);
      if (mounted && isExpired) {
        setState(() => _expired = true);
      }
    } catch (_) {}
  }

  Future<void> _join() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.studio.together.joinInvite(widget.invite);
      if (!mounted) return;
      widget.studio.notifyUser('已加入一起听房间');
      await openSocial(context, TogetherPage(widget.studio));
    } catch (error) {
      final msg = socialError(error);
      if (mounted) {
        if (msg.contains('失效') || msg.contains('结束') || msg.contains('满')) {
          setState(() => _expired = true);
        }
        widget.studio.notifyUser(msg);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return ListenableBuilder(
      listenable: widget.studio.together,
      builder: (context, _) {
        final inThisRoom =
            widget.studio.together.room?.id == widget.invite.roomId;
        final expired = !inThisRoom && _expired == true;
        final subtitle = inThisRoom
            ? '正在一起听 · 点击查看房间'
            : expired
            ? '该一起听邀请已失效'
            : widget.mine
            ? '已向好友发送一起听邀请'
            : widget.invite.subtitle;
        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 296),
          child: Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: colors.fill.withValues(alpha: colors.dark ? .48 : .58),
              borderRadius: BorderRadius.circular(17),
              border: Border.all(
                color: inThisRoom || (!expired && !widget.mine)
                    ? colors.accent.withValues(alpha: .36)
                    : colors.line.withValues(alpha: .42),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: expired
                            ? colors.fill
                            : colors.accentWash.withValues(
                                alpha: colors.dark ? .72 : .92,
                              ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        CupertinoIcons.headphones,
                        size: 20,
                        color: expired ? colors.muted : colors.accent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const _MessageCardTag(
                            '一起听',
                            icon: CupertinoIcons.headphones,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            widget.invite.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type(14.5, weight: FontWeight.w700),
                          ),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type(12, color: colors.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (inThisRoom) ...[
                  const SizedBox(height: 9),
                  ActionPill(
                    '查看一起听房间',
                    icon: CupertinoIcons.headphones,
                    primary: true,
                    onTap: () =>
                        openSocial(context, TogetherPage(widget.studio)),
                  ),
                ] else if (!widget.mine) ...[
                  const SizedBox(height: 9),
                  ActionPill(
                    _busy
                        ? '加入中…'
                        : expired
                        ? '邀请已失效'
                        : '加入一起听',
                    key: ValueKey('join-invite-${widget.invite.roomId}'),
                    icon: CupertinoIcons.headphones,
                    primary: !expired,
                    onTap: _busy || expired ? null : _join,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MessageImageAttachment extends StatelessWidget {
  const _MessageImageAttachment({super.key, required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return SpringTap(
      label: '查看大图',
      radius: 14,
      onTap: () => openSocial(context, PhotoPage(url)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 220, maxHeight: 220),
          child: CloudArt(
            url,
            fit: BoxFit.cover,
            pixels: 640,
            placeholder: ColoredBox(
              color: colors.fill,
              child: SizedBox(
                width: 160,
                height: 120,
                child: Center(
                  child: Icon(CupertinoIcons.photo, color: colors.muted),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageGeneralCard extends StatelessWidget {
  const _MessageGeneralCard({super.key, required this.card});
  final SocialMessageCard card;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 296),
      child: Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: colors.fill.withValues(alpha: colors.dark ? .46 : .52),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.line.withValues(alpha: .42)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (card.cover != null) ...[
              SocialImage(card.cover, size: 46, radius: 10, person: false),
              const SizedBox(width: 10),
            ],
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (card.tag.isNotEmpty) ...[
                    _MessageCardTag(card.tag),
                    const SizedBox(height: 4),
                  ],
                  Text(
                    card.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: type(14, weight: FontWeight.w700),
                  ),
                  if (card.subtitle.isNotEmpty)
                    Text(
                      card.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type(12, color: colors.muted),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
