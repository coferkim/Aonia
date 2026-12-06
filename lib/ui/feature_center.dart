import 'package:cupertino_ui/cupertino_ui.dart';

import '../api/netease.dart';
import '../features/catalog.dart';
import '../studio/controller.dart';
import 'design.dart';
import 'search_control.dart';
import 'feature_account.dart';
import 'feature_form.dart';
import 'feature_layout.dart';

export 'feature_layout.dart' show featureRoute;

class FeatureCenter extends StatefulWidget {
  const FeatureCenter({super.key, required this.studio});
  final StudioController studio;
  @override
  State<FeatureCenter> createState() => _FeatureCenterState();
}

class _FeatureCenterState extends State<FeatureCenter> {
  String query = '';
  FeatureGroup? group;
  static const quick = [
    (CupertinoIcons.qrcode, '扫码登录', null),
    (CupertinoIcons.chart_bar, '排行榜', NeteaseEndpoint.toplist),
    (CupertinoIcons.music_albums, '我的歌单', NeteaseEndpoint.userPlaylist),
    (CupertinoIcons.folder_badge_plus, '新建歌单', NeteaseEndpoint.playlistCreate),
    (CupertinoIcons.cloud, '云盘歌曲', NeteaseEndpoint.userCloud),
    (CupertinoIcons.cloud_upload, '云盘上传', NeteaseEndpoint.cloud),
  ];
  void open(NeteaseEndpoint? endpoint) {
    final page = endpoint == null
        ? QrAccountPage(
            call: widget.studio.backend.runFeature,
            onAccountChanged: widget.studio.refreshAccount,
          )
        : FeatureForm(
            studio: widget.studio,
            endpoint: endpoint,
            useCurrentUser: endpoint == NeteaseEndpoint.userPlaylist,
          );
    Navigator.push(context, featureRoute(context, page));
  }

  @override
  Widget build(BuildContext context) {
    final found = MusicFeature.search(
      query,
      group,
    ).where((item) => !item.local).toList();
    final side = MediaQuery.sizeOf(context).width < 600 ? 16.0 : 30.0;
    return FeatureFrame(
      name: '音乐服务',
      trailing: SmallLabel(
        '${MusicFeature.all.where((item) => !item.local).length}   ',
      ),
      child: CustomScrollView(
        key: const PageStorageKey('music-features'),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(side, 16, side, 10),
            sliver: SliverToBoxAdapter(
              child: SearchControl(
                id: 'feature-search',
                hint: '搜索功能或接口路径',
                onChanged: (value) => setState(() => query = value),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: reveal(
              context,
              query.isNotEmpty || group != null
                  ? null
                  : Padding(
                      padding: EdgeInsets.fromLTRB(side, 4, side, 14),
                      child: LayoutBuilder(
                        builder: (context, box) {
                          final columns = box.maxWidth < 560 ? 3 : 6;
                          return Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final (icon, title, route) in quick)
                                SizedBox(
                                  width:
                                      (box.maxWidth - (columns - 1) * 6) /
                                      columns,
                                  child: SpringTap(
                                    key: ValueKey(
                                      'quick-${route?.module ?? 'qr'}',
                                    ),
                                    label: title,
                                    hint: false,
                                    onTap: () => open(route),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                        horizontal: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: palette(context).surface,
                                        borderRadius: BorderRadius.circular(23),
                                      ),
                                      child: Column(
                                        children: [
                                          Icon(
                                            icon,
                                            color: palette(context).accent,
                                            size: 22,
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            title,
                                            style: type(13),
                                            textAlign: TextAlign.center,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
            ),
          ),
          SliverToBoxAdapter(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: side),
              child: Row(
                children: [
                  for (final item in <FeatureGroup?>[
                    null,
                    ...FeatureGroup.values,
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionPill(
                        item?.label ?? '全部',
                        selected: group == item,
                        onTap: () => setState(() => group = item),
                      ),
                    ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(side, 12, side, 16),
            sliver: SliverList.builder(
              itemCount: found.isEmpty ? 1 : found.length,
              itemBuilder: (context, index) {
                if (found.isEmpty) {
                  return softSwap(
                    context,
                    child: const Padding(
                      padding: EdgeInsets.all(30),
                      child: Center(child: Text('没有找到功能')),
                    ),
                  );
                }
                final item = found[index];
                return softSwap(
                  context,
                  alignment: Alignment.centerLeft,
                  child: StudioRow(
                    key: ValueKey('feature-${item.endpoint.module}'),
                    title: item.title,
                    detail: item.endpoint.path,
                    onTap: () => open(item.endpoint),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
