import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../features/social.dart';
import '../studio/controller.dart';
import '../studio/track.dart';
import 'design.dart';
import 'feature_layout.dart';
import 'glass_popover.dart';
import 'social_widgets.dart';

Future<SocialUser?> pickSocialFriend(
  BuildContext context,
  SocialApi api,
  SocialUser viewer, {
  String title = '分享给私信好友',
}) => Navigator.push<SocialUser>(
  context,
  CupertinoPageRoute(builder: (_) => _Recipients(api, viewer, title: title)),
);

Future<void> shareSong(
  BuildContext context,
  StudioController studio,
  StudioTrack song,
) async {
  final viewer = await studio.viewer,
      api = SocialApi(studio.backend.runFeature);
  if (!context.mounted) return;
  if (viewer == null) {
    studio.notifyUser('登录后可分享歌曲');
    return;
  }
  final peer = await pickSocialFriend(context, api, viewer);
  if (peer == null ||
      !context.mounted ||
      !await confirmFeature(
        context,
        '分享给${peer.name}？',
        detail: '${song.title} · ${song.credit}',
        submit: '发送歌曲',
      )) {
    return;
  }
  final revision = studio.accountRevision;
  if ((await api.me())?.id != viewer.id || revision != studio.accountRevision) {
    studio.notifyUser('账号已切换，未发送歌曲');
    return;
  }
  await api.sendSong(peer.id, song);
  studio.notifyUser('已分享给${peer.name}');
}

String formatPlaylistText(SocialPlaylist playlist, List<StudioTrack> tracks) {
  final buffer = StringBuffer('歌单：${playlist.name}');
  if (tracks.isNotEmpty) {
    buffer.writeln('（共 ${tracks.length} 首）');
    for (var i = 0; i < tracks.length; i++) {
      final track = tracks[i];
      buffer.writeln('${i + 1}. ${track.title} - ${track.credit}');
    }
  }
  return buffer.toString().trim();
}

Future<void> sharePlaylist(
  BuildContext context,
  StudioController studio,
  SocialPlaylist playlist, {
  required Rect anchor,
  List<StudioTrack> tracks = const [],
  VoidCallback? onPublished,
}) async {
  final api = SocialApi(studio.backend.runFeature);
  final viewer = await studio.viewer;
  if (!context.mounted) return;

  var target = playlist;
  if (target.isPrivate) {
    final canPublish = target.writableBy(viewer?.id);
    final choice = await glassPopover<String>(
      context,
      anchor,
      title: '私密歌单分享',
      width: 268,
      compact: true,
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(9, 0, 9, 8),
            child: Text(
              canPublish
                  ? '私密歌单无法被他人直接查看。可先公开歌单后再分享链接或私信，或导出曲目文字分享。'
                  : '该歌单为私密歌单，他人可能无法直接打开链接，建议导出文字曲目。',
              style: type(12, color: palette(context).muted),
            ),
          ),
          if (canPublish)
            MenuLine(
              '公开歌单并分享',
              CupertinoIcons.lock_open,
              () => Navigator.pop(context, 'publish'),
              compact: true,
            ),
          MenuLine(
            '复制歌单曲目文字',
            CupertinoIcons.doc_on_clipboard,
            () => Navigator.pop(context, 'text'),
            compact: true,
          ),
        ],
      ),
    );
    if (!context.mounted || choice == null) return;
    if (choice == 'text') {
      await Clipboard.setData(
        ClipboardData(text: formatPlaylistText(target, tracks)),
      );
      studio.notifyUser('已复制歌单曲目文字');
      return;
    }
    if (choice == 'publish' && viewer != null) {
      final confirmed = await confirmFeature(
        context,
        '公开「${target.name}」并分享？',
        detail: '将调用网易云公开歌单接口取消私密限制（公开后通常无法再改回私密）。',
        submit: '公开并继续',
      );
      if (!confirmed || !context.mounted) return;
      try {
        await api.publishList(target, viewer.id);
        studio.refreshLibrary();
        onPublished?.call();
        target = SocialPlaylist(
          target.id,
          target.name,
          target.cover,
          target.count,
          owner: target.owner,
          ownerName: target.ownerName,
          special: target.special,
          privacy: 0,
        );
        studio.notifyUser('已公开歌单「${target.name}」');
      } catch (error) {
        studio.notifyUser(socialError(error));
        return;
      }
    }
  }

  if (!context.mounted) return;
  final method = await glassPopover<String>(
    context,
    anchor,
    title: '分享歌单',
    width: 240,
    compact: true,
    builder: (context) => Column(
      children: [
        MenuLine(
          '分享给私信好友',
          CupertinoIcons.paperplane,
          () => Navigator.pop(context, 'dm'),
          compact: true,
        ),
        MenuLine(
          '分享到云村动态',
          CupertinoIcons.sparkles,
          () => Navigator.pop(context, 'feed'),
          compact: true,
        ),
        MenuLine(
          '复制歌单链接',
          CupertinoIcons.link,
          () => Navigator.pop(context, 'link'),
          compact: true,
        ),
        MenuLine(
          '复制歌单曲目文字',
          CupertinoIcons.doc_on_clipboard,
          () => Navigator.pop(context, 'text'),
          compact: true,
        ),
      ],
    ),
  );
  if (!context.mounted || method == null) return;

  try {
    switch (method) {
      case 'link':
        await Clipboard.setData(
          ClipboardData(text: 'https://music.163.com/playlist?id=${target.id}'),
        );
        studio.notifyUser('已复制歌单链接');
      case 'text':
        await Clipboard.setData(
          ClipboardData(text: formatPlaylistText(target, tracks)),
        );
        studio.notifyUser('已复制歌单曲目文字');
      case 'feed':
        if (viewer == null) {
          studio.notifyUser('登录后可分享歌单到动态');
          return;
        }
        final ok = await confirmFeature(
          context,
          '分享歌单到动态？',
          detail: target.name,
          submit: '发布分享',
        );
        if (!ok || !context.mounted) return;
        await api.sharePlaylist(target);
        studio.notifyUser('已分享歌单到云村动态');
      case 'dm':
        if (viewer == null) {
          studio.notifyUser('登录后可分享歌单给好友');
          return;
        }
        final peer = await Navigator.push<SocialUser>(
          context,
          CupertinoPageRoute(builder: (_) => _Recipients(api, viewer)),
        );
        if (peer == null ||
            !context.mounted ||
            !await confirmFeature(
              context,
              '分享歌单给${peer.name}？',
              detail: target.name,
              submit: '发送歌单',
            )) {
          return;
        }
        final revision = studio.accountRevision;
        if ((await api.me())?.id != viewer.id ||
            revision != studio.accountRevision) {
          studio.notifyUser('账号已切换，未发送歌单');
          return;
        }
        await api.sendPlaylist(peer.id, target);
        studio.notifyUser('已分享歌单给${peer.name}');
    }
  } catch (error) {
    studio.notifyUser(socialError(error));
  }
}

class _Recipients extends StatefulWidget {
  const _Recipients(this.api, this.viewer, {this.title = '分享给私信好友'});
  final SocialApi api;
  final SocialUser viewer;
  final String title;
  @override
  State<_Recipients> createState() => _RecipientsState();
}

class _RecipientsState extends State<_Recipients> {
  bool following = false;
  @override
  Widget build(BuildContext context) => FeatureFrame(
    name: widget.title,
    child: Column(
      children: [
        ModeSelector(
          const ['最近私信', '我的关注'],
          following ? 1 : 0,
          (index) => setState(() => following = index == 1),
        ),
        Expanded(
          child: SocialFeed<SocialUser>(
            key: ValueKey(following),
            identity: (user) => user.id,
            load: (offset, _) async {
              final uid = widget.viewer.id;
              if (following) {
                return widget.api.connections(uid, offset, followers: false);
              }
              final inbox = await widget.api.inbox(uid, offset);
              return SocialPage(
                inbox.items.map((row) => row.peer).toList(),
                next: inbox.next,
              );
            },
            empty: following ? '暂无关注' : '暂无私信会话',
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
            row: (user, _) => StudioRow(
              title: user.name,
              leading: SocialImage(user.avatar),
              onTap: user.id == widget.viewer.id
                  ? null
                  : () => Navigator.pop(context, user),
            ),
          ),
        ),
      ],
    ),
  );
}
