import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../studio/controller.dart';
import 'design.dart';
import 'glass_popover.dart';
import 'record_widgets.dart';
import 'song_tools.dart';

Future<void> openQueuePopover(
  BuildContext button,
  Rect anchor,
  StudioController studio,
) => glassPopover<void>(
  button,
  anchor,
  title: '播放队列',
  showTitle: false,
  scrollContent: false,
  width: 356,
  builder: (context) => ListenableBuilder(
    listenable: studio,
    builder: (context, _) {
      final queue = studio.queue;
      final lineHeight = math.max(
        54.0,
        MediaQuery.textScalerOf(context).scale(14) * 2.5 + 22,
      );
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 10, bottom: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '播放队列 · ${queue.length}',
                    style: type(15, weight: FontWeight.w700),
                  ),
                ),
                QueueModeButton(studio),
              ],
            ),
          ),
          Flexible(
            child: ListView.builder(
              key: const ValueKey('queue-popover-list'),
              primary: false,
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              itemExtent: lineHeight,
              itemCount: queue.length,
              itemBuilder: (_, index) {
                final track = queue[index];
                final current = track.id == studio.current?.id;
                return GestureDetector(
                  onSecondaryTapUp: (details) => songTools(
                    context,
                    studio,
                    track,
                    details.globalPosition & const Size(1, 1),
                  ),
                  child: MenuLine(
                    track.title,
                    current
                        ? CupertinoIcons.waveform
                        : CupertinoIcons.music_note,
                    () {
                      Navigator.pop(context);
                      studio.play(track, queue);
                    },
                    key: ValueKey('queue-entry-${track.id}'),
                    selected: current,
                    compact: true,
                    subtitle: track.credit.isEmpty ? null : track.credit,
                    leading: Stack(
                      alignment: Alignment.center,
                      children: [
                        RecordArt(
                          track,
                          backend: studio.backend,
                          online: true,
                          size: 36,
                          radius: 9,
                        ),
                        if (current)
                          Container(
                            width: 36,
                            height: 36,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: const Color(0x66000000),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Icon(
                              studio.playing
                                  ? CupertinoIcons.waveform
                                  : CupertinoIcons.play_fill,
                              size: 16,
                              color: white,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      );
    },
  ),
);

IconData modeIcon(QueueMode mode) => switch (mode) {
  QueueMode.sequential => CupertinoIcons.list_bullet,
  QueueMode.repeatOne => CupertinoIcons.repeat_1,
  QueueMode.repeatAll => CupertinoIcons.repeat,
  QueueMode.shuffle => CupertinoIcons.shuffle,
};

class QueueModeButton extends StatelessWidget {
  const QueueModeButton(this.studio, {super.key});
  final StudioController studio;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: studio,
    builder: (button, _) => RoundTool(
      key: const ValueKey('queue-mode'),
      size: 38,
      iconSize: 19,
      label: studio.privateFm ? '私人 FM · 连续推荐' : '播放方式：${studio.mode.label}',
      icon: studio.privateFm
          ? CupertinoIcons.heart_fill
          : modeIcon(studio.mode),
      color: palette(context).accent,
      onTap: studio.privateFm
          ? null
          : () async {
              final mode = await glassPopover<QueueMode>(
                button,
                anchorRect(button),
                title: '播放方式',
                width: 212,
                builder: (context) => Column(
                  children: [
                    for (final mode in QueueMode.values)
                      MenuLine(
                        mode.label,
                        modeIcon(mode),
                        () => Navigator.pop(context, mode),
                        selected: mode == studio.mode,
                      ),
                  ],
                ),
              );
              if (mode != null) studio.setMode(mode);
            },
    ),
  );
}
