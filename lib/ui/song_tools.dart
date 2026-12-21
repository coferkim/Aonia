import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../features/service.dart';
import '../studio/audio_fx.dart';
import '../studio/backend.dart';
import '../studio/cloud_upload.dart';
import '../studio/controller.dart';
import '../studio/song_download.dart';
import '../studio/stream_options.dart';
import '../studio/track.dart';
import 'audio_fx.dart';
import 'download_widgets.dart';
import 'glass_popover.dart';
import 'mv_player.dart';
import 'playlist_tools.dart';
import 'social_widgets.dart';
import 'song_comments.dart';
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
  Duration? transitionDuration,
}) async {
  final action = await glassPopover<String>(
    context,
    anchor,
    title: track.title,
    width: 244,
    maxHeight: 468,
    compact: true,
    transitionDuration: transitionDuration,
    builder: (context) => Column(
      children: [
        if (fullscreen != null)
          MenuLine(
            '全屏播放',
            CupertinoIcons.fullscreen,
            () => Navigator.pop(context, 'fullscreen'),
            compact: true,
          ),
        if (track.id != studio.current?.id)
          MenuLine(
            '下一首播放',
            CupertinoIcons.text_insert,
            () => Navigator.pop(context, 'play_next'),
            compact: true,
          ),
        if (track.hasMv)
          MenuLine(
            '观看 MV',
            CupertinoIcons.play_rectangle,
            () => Navigator.pop(context, 'mv'),
            compact: true,
          ),
        if (!track.isLocal)
          MenuLine(
            '歌曲评论',
            CupertinoIcons.text_bubble,
            () => Navigator.pop(context, 'comments'),
            key: const ValueKey('tool-comments'),
            compact: true,
          ),
        if (track.isLocal)
          MenuLine(
            '匹配封面与歌词',
            CupertinoIcons.sparkles,
            () => Navigator.pop(context, 'enrich_local'),
            key: const ValueKey('tool-enrich-local'),
            compact: true,
          ),
        if (track.isLocal && studio.localLibrary != null)
          MenuLine(
            '上传到云盘',
            CupertinoIcons.cloud_upload,
            () => Navigator.pop(context, 'upload_cloud'),
            key: const ValueKey('tool-upload-cloud'),
            compact: true,
          ),
        if (playbackOptions) ...[
          if (!track.isLocal) ...[
            MenuLine(
              '歌曲百科',
              CupertinoIcons.book,
              () => Navigator.pop(context, 'wiki'),
              compact: true,
            ),
            MenuLine(
              '播放音质 · ${qualityLabel(studio.streamLevel ?? studio.quality)}${studio.trial ? '（试听）' : ''}',
              CupertinoIcons.waveform,
              () => Navigator.pop(context, 'quality'),
              compact: true,
            ),
          ],
          if (studio.supportsPlaybackRate)
            MenuLine(
              '倍速播放 · ${speedLabel(studio.effectiveSpeed)}',
              CupertinoIcons.speedometer,
              () => Navigator.pop(context, 'speed'),
              compact: true,
            ),
          if (studio.supportsAudioFx)
            MenuLine(
              '音效 · ${audioFxLabel(studio.fxPreset)}',
              CupertinoIcons.hifispeaker,
              () => Navigator.pop(context, 'fx'),
              compact: true,
            ),
        ],
        MenuLine(
          '添加到歌单',
          CupertinoIcons.music_note_list,
          () => Navigator.pop(context, 'add'),
          compact: true,
        ),
        if (!track.isLocal) ...[
          MenuLine(
            '分享给私信好友',
            CupertinoIcons.paperplane,
            () => Navigator.pop(context, 'share'),
            compact: true,
          ),
          MenuLine(
            '复制歌曲链接',
            CupertinoIcons.link,
            () => Navigator.pop(context, 'copy'),
            compact: true,
          ),
          MenuLine(
            '下载歌曲',
            CupertinoIcons.arrow_down_circle,
            () => Navigator.pop(context, 'download'),
            compact: true,
          ),
        ],
        if (removal != null)
          MenuLine(
            removal.label,
            CupertinoIcons.trash,
            () => Navigator.pop(context, 'remove'),
            destructive: true,
            compact: true,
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
          SongWikiPage(
            call: studio.backend.runFeature,
            song: track,
            studio: studio,
          ),
        );
      case 'remove':
        await removal?.run();
      case 'fullscreen':
        fullscreen?.call();
      case 'play_next':
        await studio.playNext(track);
      case 'mv':
        await openSongMv(context, studio, track);
      case 'comments':
        await openSocial(
          context,
          SongCommentsPage(studio: studio, song: track),
        );
      case 'enrich_local':
        studio.notifyUser('正在匹配封面与歌词…');
        final matched = await studio.enrichLocalTrack(track, force: true);
        studio.notifyUser(matched ? '已更新歌曲封面与歌词' : '未匹配到更多歌曲信息');
      case 'upload_cloud':
        if (await studio.viewer == null) {
          studio.notifyUser('请先登录网易云后再上传到云盘');
          return;
        }
        studio.notifyUser('正在上传《${track.title}》到音乐云盘…');
        await uploadLocalTrackToCloud(studio, track);
        studio.notifyUser('已上传《${track.title}》到音乐云盘');
      case 'fx':
        await pickAudioFx(context, studio, anchor);
      case 'quality':
        final level = await glassPopover<String>(
          context,
          anchor,
          title:
              '选择音质 · ${studio.streamLevel == null ? '首选' : '当前'}${qualityLabel(studio.streamLevel ?? studio.quality)}',
          width: 248,
          compact: true,
          builder: (context) => Column(
            children: [
              for (final entry in qualityNames.entries)
                MenuLine(
                  entry.value,
                  CupertinoIcons.headphones,
                  () => Navigator.pop(context, entry.key),
                  selected: (studio.streamLevel ?? studio.quality) == entry.key,
                  trailing: qualityEntitlements[entry.key],
                  compact: true,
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
          width: 224,
          compact: true,
          builder: (context) => Column(
            children: [
              for (final speed in inRoom ? const [1.0] : playbackSpeeds)
                MenuLine(
                  speedLabel(speed),
                  CupertinoIcons.speedometer,
                  () => Navigator.pop(context, speed),
                  selected: studio.effectiveSpeed == speed,
                  compact: true,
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
        final level = await pickDownloadQuality(context, studio, anchor);
        if (level == null || !context.mounted) return;
        studio.preferredDownloadQuality = level;
        try {
          final message = await downloadSong(studio, track, level: level);
          if (message != null) studio.notifyUser(message);
        } on DownloadCancelled {
          // Banner already reflects cancellation.
        }
    }
  } catch (error) {
    studio.notifyUser(switch (error) {
      FeatureFailure(:final message) || StudioError(:final message) => message,
      _ => '操作失败，请重试',
    });
  }
}
