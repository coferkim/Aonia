import 'package:cupertino_ui/cupertino_ui.dart';

import '../features/social.dart';
import '../studio/controller.dart';
import 'appearance.dart';
import 'design.dart';
import 'feature_layout.dart';
import 'record_widgets.dart';
import 'social_widgets.dart';

class SpatialPlaylistsPage extends StatefulWidget {
  const SpatialPlaylistsPage({super.key, required this.studio});
  final StudioController studio;

  @override
  State<SpatialPlaylistsPage> createState() => _SpatialPlaylistsPageState();
}

class _SpatialPlaylistsPageState extends State<SpatialPlaylistsPage> {
  late Future<AccountPlaylists> _library = widget.studio.library;

  void _reload() => setState(() => _library = widget.studio.library);

  @override
  Widget build(BuildContext context) {
    final model = AppearanceScope.of(context)!;
    final colors = palette(context);
    return FeatureFrame(
      name: '补算歌单',
      player: widget.studio,
      child: FutureBuilder<AccountPlaylists>(
        future: _library,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: SocialNotice(
                socialError(snapshot.error),
                onAction: _reload,
              ),
            );
          }
          final library = snapshot.data;
          if (library == null) {
            return TrackListSkeleton(
              count: 6,
              showActions: false,
              scrollable: true,
              padding: EdgeInsets.fromLTRB(
                18,
                8,
                18,
                detailClearance(widget.studio.current != null),
              ),
            );
          }
          if (library.viewer == null) {
            return const Center(
              child: EmptyShelf(
                icon: CupertinoIcons.person_crop_circle,
                text: '登录后可选择要后台补算的在线歌单',
              ),
            );
          }
          final lists = library.lists;
          if (lists.isEmpty) {
            return Center(
              child: EmptyShelf(
                icon: CupertinoIcons.music_note_list,
                text: '还没有可用的在线歌单',
                action: '刷新',
                onTap: _reload,
              ),
            );
          }
          return ListenableBuilder(
            listenable: widget.studio,
            builder: (_, _) => ListView(
              key: const ValueKey('spatial-playlists'),
              padding: EdgeInsets.fromLTRB(
                18,
                8,
                18,
                detailClearance(widget.studio.current != null),
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
                  child: Text(
                    '选中的歌单会在后台逐首补算；取消选择不会删除已经补算好的文件。',
                    style: type(13, color: colors.muted),
                  ),
                ),
                for (final list in lists)
                  StudioRow(
                    key: ValueKey('spatial-list-${list.id}'),
                    title: list.name,
                    detail: '${list.count} 首',
                    leading: Icon(
                      CupertinoIcons.music_note_list,
                      color: colors.muted,
                    ),
                    trailing: CupertinoSwitch(
                      value: model.spatialPlaylists.containsKey(list.id),
                      activeTrackColor: colors.accent,
                      onChanged: (value) =>
                          model.setSpatialPlaylist(list.id, list.name, value),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
