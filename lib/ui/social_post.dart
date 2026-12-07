import 'package:cupertino_ui/cupertino_ui.dart';

import '../features/social.dart';
import '../studio/controller.dart';
import '../studio/track.dart';
import 'design.dart';
import 'cloud_art.dart';
import 'feature_layout.dart';
import 'mv_player.dart';
import 'record_widgets.dart';
import 'song_comments.dart';
import 'song_tools.dart';
import 'social_widgets.dart';

String socialDate(int timestamp) {
  if (timestamp <= 0 || timestamp > 8640000000000000) return '';
  final date = DateTime.fromMillisecondsSinceEpoch(timestamp);
  return '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';
}

class PostRow extends StatelessWidget {
  const PostRow(
    this.post, {
    super.key,
    required this.studio,
    this.onAuthor,
    this.detail = false,
  });
  final StudioController studio;
  final bool detail;
  final SocialPost post;
  final VoidCallback? onAuthor;
  @override
  Widget build(BuildContext context) => StreamBuilder<void>(
    stream: post.changes,
    builder: (context, _) => buildCard(context),
  );

  Widget buildCard(BuildContext context) {
    final colors = palette(context);
    final avatar = SocialImage(post.author.avatar, size: 42);
    final card = Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: colors.line.withValues(alpha: .48)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  onAuthor == null
                      ? avatar
                      : SpringTap(
                          key: ValueKey('post-author-${post.id}'),
                          label: '查看${post.author.name}的主页',
                          onTap: onAuthor,
                          child: avatar,
                        ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      post.author.name,
                      style: type(15, weight: FontWeight.w700),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    socialDate(post.time),
                    style: mono(12, color: colors.muted),
                  ),
                ],
              ),
              if (post.text.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(post.text, style: type(16, height: 1.45)),
                ),
              if (post.song case final StudioTrack song)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: ListenableBuilder(
                    listenable: studio,
                    builder: (context, _) {
                      final active = studio.current?.id == song.id;
                      return GestureDetector(
                        onSecondaryTapUp: (details) => songTools(
                          context,
                          studio,
                          song,
                          details.globalPosition & const Size(1, 1),
                        ),
                        onLongPressStart: (details) => songTools(
                          context,
                          studio,
                          song,
                          details.globalPosition & const Size(1, 1),
                        ),
                        child: StudioRow(
                          key: ValueKey('post-song-${post.id}'),
                          title: song.title,
                          detail: song.credit,
                          leading: RecordArt(
                            song,
                            backend: studio.backend,
                            online: true,
                            size: 58,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (song.hasMv) ...[
                                MvBadge(
                                  key: ValueKey('post-mv-${post.id}'),
                                  track: song,
                                  compact: true,
                                  onTap: () => openSongMv(context, studio, song),
                                ),
                                const SizedBox(width: 8),
                              ],
                              Icon(
                                active && studio.playing
                                    ? CupertinoIcons.waveform
                                    : CupertinoIcons.play_fill,
                                size: 16,
                                color: colors.accent,
                              ),
                            ],
                          ),
                          onTap: () => studio.playInsertedNext(song),
                        ),
                      );
                    },
                  ),
                ),
              if (post.song == null && post.shared.isNotEmpty ||
                  post.repost.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.fill.withValues(alpha: .64),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(11),
                      child: Text(
                        [
                          if (post.song == null) post.shared,
                          post.repost,
                        ].where((part) => part.isNotEmpty).join('\n'),
                        style: type(14, color: colors.muted),
                      ),
                    ),
                  ),
                ),
              if (post.pictures.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: LayoutBuilder(
                    builder: (context, bounds) {
                      final columns = post.pictures.length == 1
                          ? 1
                          : post.pictures.length == 2
                          ? 2
                          : 3;
                      final width =
                          ((bounds.maxWidth - (columns - 1) * 5) / columns)
                              .clamp(1.0, columns == 1 ? 360.0 : 180.0);
                      return Wrap(
                        spacing: 5,
                        runSpacing: 5,
                        children: [
                          for (final (index, image) in post.pictures.indexed)
                            SpringTap(
                              label: '查看第 ${index + 1} 张图片',
                              hint: false,
                              radius: 16,
                              onTap: () =>
                                  openSocial(context, _PhotoPage(image)),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: SizedBox(
                                  width: width,
                                  height: columns == 1 ? width * .64 : width,
                                  child: _Photo(image, fit: BoxFit.cover),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 13),
                child: Row(
                  children: [
                    SpringTap(
                      key: ValueKey('post-like-${post.id}'),
                      label:
                          '${post.liked ? '取消点赞' : '点赞'}，${formatLikeCount(post.likes)}',
                      selected: post.liked,
                      onTap: () async {
                        try {
                          await post.toggleLike(
                            SocialApi(studio.backend.runFeature),
                          );
                        } catch (error) {
                          studio.notifyUser(socialError(error));
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 10,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            softSwap(
                              context,
                              child: Icon(
                                post.liked
                                    ? CupertinoIcons.heart_fill
                                    : CupertinoIcons.heart,
                                key: ValueKey(post.liked),
                                color: post.liked
                                    ? colors.accent
                                    : colors.muted,
                                size: 17,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              formatLikeCount(post.likes),
                              style: mono(13, color: colors.muted),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 18),
                    Icon(
                      CupertinoIcons.chat_bubble,
                      color: colors.muted,
                      size: 16,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '${post.comments}',
                      style: mono(13, color: colors.muted),
                    ),
                    if (!detail) ...[
                      const Spacer(),
                      Icon(
                        CupertinoIcons.chevron_forward,
                        size: 14,
                        color: colors.muted,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (detail) return card;
    void open() => openSocial(
      context,
      _EventPage(post: post, studio: studio, onAuthor: onAuthor),
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      button: true,
      label: '动态详情，${post.likes} 个赞，${post.comments} 条回复',
      onTap: open,
      child: GestureDetector(
        key: ValueKey('post-detail-${post.id}'),
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: open,
        child: FocusableActionDetector(
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                open();
                return null;
              },
            ),
          },
          child: card,
        ),
      ),
    );
  }
}

class _EventPage extends StatelessWidget {
  const _EventPage({required this.post, required this.studio, this.onAuthor});
  final SocialPost post;
  final StudioController studio;
  final VoidCallback? onAuthor;
  @override
  Widget build(BuildContext context) => FeatureFrame(
    name: '动态详情',
    player: studio,
    dockedPlayer: true,
    child: CommentDiscussion.event(
      studio: studio,
      post: post,
      header: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PostRow(post, studio: studio, detail: true, onAuthor: onAuthor),
          const SizedBox(height: 10),
          SectionTitle('回复 · ${post.comments}'),
        ],
      ),
    ),
  );
}

class _Photo extends StatelessWidget {
  const _Photo(this.url, {this.fit = BoxFit.contain});
  final String url;
  final BoxFit fit;
  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: palette(context).fill,
      child: Center(
        child: Icon(CupertinoIcons.photo, color: palette(context).muted),
      ),
    );
    return CloudArt(
      url,
      fit: fit,
      pixels: fit == BoxFit.cover ? 640 : 1600,
      placeholder: fallback,
    );
  }
}

class _PhotoPage extends StatelessWidget {
  const _PhotoPage(this.url);
  final String url;
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xff101013),
    child: SafeArea(
      child: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              child: SizedBox.expand(child: _Photo(url)),
            ),
          ),
          Positioned(
            top: 12,
            right: 14,
            child: RoundTool(
              label: '关闭图片',
              icon: CupertinoIcons.xmark,
              color: white,
              fill: const Color(0x66505056),
              onTap: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
    ),
  );
}
