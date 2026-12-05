import 'package:cupertino_ui/cupertino_ui.dart';

import '../features/social.dart';
import '../studio/controller.dart';
import '../studio/track.dart';
import 'design.dart';
import 'feature_layout.dart';
import 'social_widgets.dart';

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
  final peer = await Navigator.push<SocialUser>(
    context,
    CupertinoPageRoute(builder: (_) => _Recipients(api, viewer)),
  );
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

class _Recipients extends StatefulWidget {
  const _Recipients(this.api, this.viewer);
  final SocialApi api;
  final SocialUser viewer;
  @override
  State<_Recipients> createState() => _RecipientsState();
}

class _RecipientsState extends State<_Recipients> {
  bool following = false;
  @override
  Widget build(BuildContext context) => FeatureFrame(
    name: '分享给私信好友',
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
