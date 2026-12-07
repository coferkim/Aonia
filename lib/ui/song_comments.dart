import 'package:cupertino_ui/cupertino_ui.dart';

import '../features/social.dart';
import '../studio/controller.dart';
import '../studio/track.dart';
import 'design.dart';
import 'feature_layout.dart';
import 'feature_account.dart';
import 'frosted.dart';
import 'record_widgets.dart';
import 'social_profile.dart';
import 'social_widgets.dart';

class SongCommentsPage extends StatelessWidget {
  const SongCommentsPage({super.key, required this.studio, required this.song});
  final StudioController studio;
  final StudioTrack song;
  @override
  Widget build(BuildContext context) => FeatureFrame(
    name: '歌曲评论',
    child: CommentDiscussion.song(studio: studio, song: song),
  );
}

class CommentDiscussion extends StatefulWidget {
  const CommentDiscussion.song({
    super.key,
    required this.studio,
    required StudioTrack this.song,
  }) : post = null,
       header = null;
  const CommentDiscussion.event({
    super.key,
    required this.studio,
    required SocialPost this.post,
    required WidgetBuilder this.header,
  }) : song = null;
  final StudioController studio;
  final StudioTrack? song;
  final SocialPost? post;
  final WidgetBuilder? header;
  @override
  State<CommentDiscussion> createState() => _CommentDiscussionState();
}

class _CommentDiscussionState extends State<CommentDiscussion> {
  late final api = SocialApi(widget.studio.backend.runFeature);
  final draft = TextEditingController(), verification = TextEditingController();
  final focus = FocusNode();
  bool newest = false, sending = false, verify = false;
  int revision = 0;
  SocialComment? reply;
  String? feedback;
  @override
  void dispose() {
    draft.dispose();
    verification.dispose();
    focus.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (sending || draft.text.trim().isEmpty) return;
    setState(() {
      sending = true;
      feedback = null;
    });
    try {
      final studio = widget.studio, post = widget.post;
      if (post != null && await studio.viewer == null) {
        if (!mounted) return;
        await openSocial(
          context,
          QrAccountPage(
            call: studio.backend.runFeature,
            onAccountChanged: studio.refreshAccount,
          ),
        );
        if (!mounted || await studio.viewer == null || !mounted) return;
      }
      final token = verification.text.trim();
      final writer = token.isEmpty
          ? api
          : SocialApi(
              (endpoint, args) => studio.backend.runFeature(
                endpoint,
                args,
                verification: token,
              ),
            );
      if (post != null) {
        await writer.writeEventReply(post, draft.text, parent: reply?.id);
        post.replied();
      } else {
        await writer.writeComment(
          widget.song!.remoteId,
          draft.text,
          parent: reply?.id,
        );
      }
      if (!mounted) return;
      FocusScope.of(context).unfocus();
      setState(() {
        draft.clear();
        verification.clear();
        verify = false;
        reply = null;
        newest = true;
        revision++;
        feedback = '已发送';
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          feedback = socialError(error);
          verify = verify || feedback!.contains('验证');
        });
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  void replyTo(SocialComment item) {
    if (sending) return;
    setState(() {
      reply = item;
      feedback = null;
    });
    focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final song = widget.song,
        post = widget.post,
        sort = newest,
        colors = palette(context);
    return Column(
      children: [
        Expanded(
          child: softSwap(
            context,
            expand: true,
            child: SocialFeed<SocialComment>(
              key: ValueKey((sort, revision)),
              start: song == null ? 0 : 1,
              load: (page, cursor) => song == null
                  ? api.eventComments(post!.threadId!, page, cursor)
                  : api.comments(
                      song.remoteId,
                      newest: sort,
                      page: page,
                      cursor: cursor,
                    ),
              identity: (item) => item.id,
              empty: song == null ? '还没有回复' : '还没有评论',
              loading: const CommentListSkeleton(count: 5),
              loadingMore: const CommentListSkeleton(count: 2),
              header: song == null
                  ? widget.header!(context)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        StudioRow(
                          title: song.title,
                          detail: song.credit,
                          leading: RecordArt(
                            song,
                            backend: widget.studio.backend,
                            online: true,
                            size: 64,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 7,
                          children: [
                            for (final value in [false, true])
                              ActionPill(
                                value ? '最新' : '热门',
                                key: ValueKey('comment-sort-$value'),
                                selected: sort == value,
                                onTap: () => setState(() => newest = value),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                      ],
                    ),
              row: (item, _) => CommentTile(
                key: ValueKey('comment-${item.id}'),
                item: item,
                studio: widget.studio,
                onLike: (like) => api.likeComment(
                  song?.remoteId ?? post!.id,
                  item.id,
                  like,
                  thread: post?.threadId,
                ),
                onReply: () => replyTo(item),
                floor: song != null && item.replies > 0
                    ? _FloorReplies(
                        studio: widget.studio,
                        song: song.remoteId,
                        parent: item,
                        onReply: replyTo,
                      )
                    : null,
              ),
            ),
          ),
        ),
        DockedMiniPlayer(studio: widget.studio),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
          child: FrostedSurface(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  reveal(
                    context,
                    reply == null
                        ? null
                        : Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '回复 ${reply!.author?.name ?? '用户'}',
                                  style: type(13, color: colors.accent),
                                ),
                              ),
                              RoundTool(
                                label: '取消回复',
                                icon: CupertinoIcons.xmark,
                                onTap: sending
                                    ? null
                                    : () => setState(() => reply = null),
                              ),
                            ],
                          ),
                  ),
                  reveal(
                    context,
                    feedback == null
                        ? null
                        : Semantics(
                            liveRegion: true,
                            child: Text(
                              feedback!,
                              style: type(13, color: colors.muted),
                            ),
                          ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: GlassInput(
                          key: const ValueKey('comment-draft'),
                          focusNode: focus,
                          controller: draft,
                          readOnly: sending,
                          onChanged: (_) => setState(() {}),
                          placeholder: reply == null && song != null
                              ? '写下你的评论'
                              : '写下你的回复',
                          minLines: 1,
                          maxLines: 3,
                        ),
                      ),
                      const SizedBox(width: 6),
                      RoundTool(
                        key: const ValueKey('comment-send'),
                        label: post == null ? '发送评论' : '发送回复',
                        icon: CupertinoIcons.arrow_up_circle_fill,
                        color: colors.accent,
                        iconSize: 29,
                        onTap:
                            sending ||
                                draft.text.trim().isEmpty ||
                                (verify && verification.text.trim().isEmpty)
                            ? null
                            : send,
                      ),
                    ],
                  ),
                  reveal(
                    context,
                    !verify
                        ? null
                        : GlassInput(
                            controller: verification,
                            placeholder: '网易云官方验证凭证',
                            readOnly: sending,
                            obscureText: true,
                            autocorrect: false,
                            enableSuggestions: false,
                            onChanged: (_) => setState(() {}),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class CommentTile extends StatefulWidget {
  const CommentTile({
    super.key,
    required this.item,
    required this.studio,
    this.onLike,
    this.onReply,
    this.floor,
    this.nested = false,
  });
  final SocialComment item;
  final StudioController studio;
  final Future<void> Function(bool)? onLike;
  final VoidCallback? onReply;
  final Widget? floor;
  final bool nested;
  @override
  State<CommentTile> createState() => _CommentTileState();
}

class _CommentTileState extends State<CommentTile> {
  late bool liked = widget.item.liked;
  late int count = widget.item.count;
  bool busy = false;
  String? error;
  @override
  void didUpdateWidget(CommentTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item != widget.item) {
      liked = widget.item.liked;
      count = widget.item.count;
    }
  }

  Future<void> like() async {
    if (busy) return;
    final next = !liked;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.onLike!(next);
      if (mounted) {
        setState(() {
          liked = next;
          count = (count + (next ? 1 : -1)).clamp(0, 1 << 52);
        });
      }
    } catch (failure) {
      if (mounted) setState(() => error = socialError(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item, author = item.author, colors = palette(context);
    final date = item.time > 0 && item.time < 8640000000000000
        ? DateTime.fromMillisecondsSinceEpoch(item.time)
        : null;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: widget.nested
          ? const EdgeInsets.only(top: 5)
          : const EdgeInsets.fromLTRB(14, 14, 12, 8),
      decoration: widget.nested
          ? null
          : BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(24),
            ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SpringTap(
            key: ValueKey('comment-user-${item.id}'),
            label: author == null ? '已注销用户' : '查看${author.name}的主页',
            onTap: author == null
                ? null
                : () => openSocial(
                    context,
                    ProfilePage(studio: widget.studio, peer: author),
                  ),
            child: SocialImage(author?.avatar, size: widget.nested ? 27 : 38),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  author?.name ?? '已注销用户',
                  style: type(14, weight: FontWeight.w700),
                ),
                if (date != null)
                  Text(
                    '${date.year}.${date.month}.${date.day}',
                    style: mono(11, color: colors.muted),
                  ),
                const SizedBox(height: 6),
                CopyText(item.content, style: type(16, height: 1.45)),
                for (final quote in item.quotes)
                  Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(color: colors.line, width: 2),
                        ),
                      ),
                      padding: const EdgeInsets.only(left: 9),
                      child: Text(quote, style: type(14, color: colors.muted)),
                    ),
                  ),
                Row(
                  children: [
                    if (widget.onReply != null)
                      SpringTap(
                        key: ValueKey('reply-${item.id}'),
                        label: '回复评论',
                        onTap: widget.onReply,
                        hint: false,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 12,
                            horizontal: 2,
                          ),
                          child: Text(
                            '回复',
                            style: type(13, color: colors.muted),
                          ),
                        ),
                      ),
                    const Spacer(),
                    SpringTap(
                      key: ValueKey('like-${item.id}'),
                      label: '${liked ? '已赞' : '赞'}，${formatLikeCount(count)}',
                      selected: liked,
                      onTap: widget.onLike == null || busy ? null : like,
                      hint: false,
                      child: Padding(
                        padding: const EdgeInsets.all(9),
                        child: Row(
                          children: [
                            softSwap(
                              context,
                              child: Icon(
                                liked
                                    ? CupertinoIcons.heart_fill
                                    : CupertinoIcons.heart,
                                key: ValueKey(liked),
                                color: liked ? colors.accent : colors.muted,
                                size: 17,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              formatLikeCount(count),
                              style: mono(12, color: colors.muted),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                if (error != null)
                  Text(error!, style: type(12, color: colors.error)),
                ?widget.floor,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FloorReplies extends StatefulWidget {
  const _FloorReplies({
    required this.studio,
    required this.song,
    required this.parent,
    required this.onReply,
  });
  final StudioController studio;
  final String song;
  final SocialComment parent;
  final ValueChanged<SocialComment> onReply;
  @override
  State<_FloorReplies> createState() => _FloorRepliesState();
}

class _FloorRepliesState extends State<_FloorReplies> {
  late final api = SocialApi(widget.studio.backend.runFeature);
  final rows = <String, SocialComment>{}, seenCursors = <String>{};
  bool expanded = false, busy = false;
  String? next = '', error;

  Future<void> read() async {
    final cursor = next;
    if (cursor == null || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final page = await api.floor(widget.song, widget.parent.id, cursor);
      if (!mounted) return;
      setState(() {
        seenCursors.add(cursor);
        for (final item in page.items) {
          rows.putIfAbsent(item.id, () => item);
        }
        next = page.next != null && !seenCursors.contains(page.cursor)
            ? page.cursor
            : null;
      });
    } catch (failure) {
      if (mounted) setState(() => error = socialError(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context),
        label = expanded ? '收起回复' : '展开 ${widget.parent.replies} 条回复';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SpringTap(
          key: ValueKey('floor-${widget.parent.id}'),
          label: label,
          hint: false,
          onTap: () {
            setState(() => expanded = !expanded);
            if (expanded && seenCursors.isEmpty && error == null) read();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: type(13, color: colors.accent)),
                const SizedBox(width: 4),
                AnimatedRotation(
                  turns: expanded ? .5 : 0,
                  duration: motionTime(context, 180),
                  child: Icon(
                    CupertinoIcons.chevron_down,
                    size: 12,
                    color: colors.accent,
                  ),
                ),
              ],
            ),
          ),
        ),
        reveal(
          context,
          !expanded
              ? null
              : Container(
                  width: double.infinity,
                  padding: const EdgeInsets.only(left: 10),
                  decoration: BoxDecoration(
                    border: Border(left: BorderSide(color: colors.line)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final item in rows.values)
                        CommentTile(
                          key: ValueKey(item.id),
                          item: item,
                          studio: widget.studio,
                          nested: true,
                          onLike: (liked) =>
                              api.likeComment(widget.song, item.id, liked),
                          onReply: () => widget.onReply(item),
                        ),
                      if (busy)
                        const CommentListSkeleton(count: 2, compact: true)
                      else if (error != null)
                        SocialNotice(error!, onAction: read)
                      else if (next != null)
                        ActionPill('更多回复', onTap: read)
                      else if (rows.isEmpty)
                        Text('暂无可见回复', style: type(13, color: colors.muted)),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}
