import 'package:cupertino_ui/cupertino_ui.dart';

import '../features/service.dart';
import '../features/song_wiki.dart';
import '../studio/controller.dart';
import '../studio/track.dart';
import 'design.dart';
import 'feature_layout.dart';
import 'social_widgets.dart';

class SongWikiPage extends StatefulWidget {
  const SongWikiPage({
    super.key,
    required this.call,
    required this.song,
    this.studio,
  });
  final FeatureCall call;
  final StudioTrack song;
  final StudioController? studio;
  @override
  State<SongWikiPage> createState() => _SongWikiPageState();
}

class _SongWikiPageState extends State<SongWikiPage> {
  late Future<List<WikiSection>> wiki = readSongWiki(
    widget.call,
    widget.song.remoteId,
  );
  @override
  Widget build(BuildContext context) {
    final song = widget.song, colors = palette(context);
    return FeatureFrame(
      name: '歌曲百科',
      player: widget.studio,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          22,
          6,
          22,
          detailClearance(widget.studio?.current != null),
        ),
        children: [
          Row(
            children: [
              SocialImage(song.art, size: 78, person: false, radius: 17),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(song.title, style: type(22, weight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Text(
                      [
                        song.credit,
                        if (song.album.isNotEmpty) song.album,
                      ].join(' · '),
                      style: type(14, color: colors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          FutureBuilder(
            future: wiki,
            builder: (context, result) {
              Widget body;
              if (result.connectionState != ConnectionState.done) {
                body = const WikiSkeleton();
              } else if (result.hasError) {
                body = SocialNotice(
                  socialError(result.error),
                  onAction: () => setState(() {
                    wiki = readSongWiki(widget.call, song.remoteId);
                  }),
                );
              } else if (result.data!.isEmpty) {
                body = const SocialNotice(
                  '网易云暂未收录这首歌的百科',
                  icon: CupertinoIcons.book,
                );
              } else {
                body = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final section in result.data!)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        decoration: BoxDecoration(
                          border: Border(top: BorderSide(color: colors.line)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              section.name,
                              style: type(
                                13,
                                weight: FontWeight.w600,
                                color: colors.muted,
                              ),
                            ),
                            const SizedBox(height: 5),
                            CopyText(
                              section.values.join('  ·  '),
                              style: type(17, height: 1.5),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              }
              return softSwap(context, child: body);
            },
          ),
        ],
      ),
    );
  }
}
