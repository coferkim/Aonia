import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../features/service.dart';
import '../studio/audio_fx.dart';
import '../studio/backend.dart';
import '../studio/controller.dart';
import '../studio/song_download.dart';
import '../studio/stream_options.dart';
import '../studio/track.dart';
import 'audio_fx.dart';
import 'glass_popover.dart';
import 'playlist_tools.dart';
import 'social_widgets.dart';
import 'song_wiki_page.dart';
import 'share_song.dart';

typedef RowRemoval = ({String label, Future<void> Function() run});

Future<void> songTools(
  BuildContext context,
  StudioController studio,
  StudioTrack track,
  Rect anchor, {
  VoidCallback? fullscreen,
  bool playbackOptions = false,
  RowRemoval? removal,
}) async {
  final action = await glassPopover<String>(
    context,
    anchor,
    title: track.title,
    builder: (context) => Column(
      children: [
        if (fullscreen != null)
          MenuLine(
            '全屏播放',
            CupertinoIcons.fullscreen,
            () => Navigator.pop(context, 'fullscreen'),
          ),
        if (playbackOptions) ...[
          MenuLine(
            '歌曲百科',
            CupertinoIcons.book,
            () => Navigator.pop(context, 'wiki'),
          ),
          MenuLine(
            '播放音质 · ${qualityLabel(studio.streamLevel ?? studio.quality)}${studio.trial ? '（试听）' : ''}',
            CupertinoIcons.waveform,
            () => Navigator.pop(context, 'quality'),
          ),
          if (studio.supportsPlaybackRate)
            MenuLine(
              '倍速播放 · ${speedLabel(studio.effectiveSpeed)}',
              CupertinoIcons.speedometer,
              () => Navigator.pop(context, 'speed'),
            ),
          if (studio.supportsAudioFx)
            MenuLine(
              '音效 · ${audioFxLabel(studio.fxPreset)}',
              CupertinoIcons.hifispeaker,
              () => Navigator.pop(context, 'fx'),
            ),
        ],
        MenuLine(
          '添加到歌单',
          CupertinoIcons.music_note_list,
          () => Navigator.pop(context, 'add'),
        ),
        MenuLine(
          '分享给私信好友',
          CupertinoIcons.paperplane,
          () => Navigator.pop(context, 'share'),
        ),
        MenuLine(
          '复制歌曲链接',
          CupertinoIcons.link,
          () => Navigator.pop(context, 'copy'),
        ),
        MenuLine(
          '下载歌曲',
          CupertinoIcons.arrow_down_circle,
          () => Navigator.pop(context, 'download'),
        ),
        if (removal != null)
          MenuLine(
            removal.label,
            CupertinoIcons.trash,
            () => Navigator.pop(context, 'remove'),
            destructive: true,
          ),
      ],
    ),
  );
  if (!context.mounted || action == null) return;
  try {
    switch (action) {
      case 'share':
        await shareSong(context, studio, track);
      case 'wiki':
        await openSocial(
          context,
          SongWikiPage(call: studio.backend.runFeature, song: track),
        );
      case 'remove':
        await removal?.run();
      case 'fullscreen':
        fullscreen?.call();
      case 'fx':
        await pickAudioFx(context, studio, anchor);
      case 'quality':
        final level = await glassPopover<String>(
          context,
          anchor,
          title:
              '选择音质 · ${studio.streamLevel == null ? '首选' : '当前'}${qualityLabel(studio.streamLevel ?? studio.quality)}',
          builder: (context) => Column(
            children: [
              for (final entry in qualityNames.entries)
                MenuLine(
                  entry.value,
                  CupertinoIcons.headphones,
                  () => Navigator.pop(context, entry.key),
                  selected: (studio.streamLevel ?? studio.quality) == entry.key,
                  trailing: qualityEntitlements[entry.key],
                ),
            ],
          ),
        );
        if (level != null) await studio.changeQuality(level);
      case 'speed':
        final inRoom = studio.together.room != null;
        final speed = await glassPopover<double>(
          context,
          anchor,
          title: inRoom ? '一起听 · 固定 1x' : '倍速播放',
          builder: (context) => Column(
            children: [
              for (final speed in inRoom ? const [1.0] : playbackSpeeds)
                MenuLine(
                  speedLabel(speed),
                  CupertinoIcons.speedometer,
                  () => Navigator.pop(context, speed),
                  selected: studio.effectiveSpeed == speed,
                ),
            ],
          ),
        );
        if (speed != null && !inRoom) await studio.setPlaybackRate(speed);
      case 'add':
        await addToPlaylist(context, studio, track, anchor);
      case 'copy':
        await Clipboard.setData(
          ClipboardData(
            text: 'https://music.163.com/song?id=${track.remoteId}',
          ),
        );
        studio.notifyUser('已复制歌曲链接');
      case 'download':
        final message = await downloadSong(studio, track);
        if (message != null) studio.notifyUser(message);
    }
  } catch (error) {
    studio.notifyUser(switch (error) {
      FeatureFailure(:final message) || StudioError(:final message) => message,
      _ => '操作失败，请重试',
    });
  }
}
