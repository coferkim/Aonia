import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../features/social.dart';
import '../features/service.dart';
import '../studio/controller.dart';
import 'design.dart';
import 'feature_account.dart';
import 'feature_layout.dart';
import 'frosted.dart';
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
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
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
                                            label: widget.studio.together.enabled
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
                        ? InboxPage(
                            studio: widget.studio,
                            viewer: account,
                            embedded: true,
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
                                        if (message.song case final song?)
                                          GestureDetector(
                                            onSecondaryTapUp: (details) =>
                                                songTools(
                                                  context,
                                                  widget.studio,
                                                  song,
                                                  details.globalPosition &
                                                      const Size(1, 1),
                                                ),
                                            onLongPressStart: (details) =>
                                                songTools(
                                                  context,
                                                  widget.studio,
                                                  song,
                                                  details.globalPosition &
                                                      const Size(1, 1),
                                                ),
                                            child: ConstrainedBox(
                                              constraints: const BoxConstraints(
                                                maxWidth: 284,
                                              ),
                                              child: StudioRow(
                                                key: ValueKey(
                                                  'message-song-${message.id}',
                                                ),
                                                title: song.title,
                                                detail: song.credit,
                                                leading: SocialImage(
                                                  song.art,
                                                  size: 44,
                                                  radius: 11,
                                                  person: false,
                                                ),
                                                trailing: Icon(
                                                  CupertinoIcons.play_fill,
                                                  size: 15,
                                                  color: palette(context)
                                                      .accent,
                                                ),
                                                onTap: () => widget.studio
                                                    .playInsertedNext(song),
                                              ),
                                            ),
                                          ),
                                        if (message.text.isNotEmpty)
                                          CopyText(
                                            message.text,
                                            style: type(15),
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
