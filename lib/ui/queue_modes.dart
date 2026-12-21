import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../studio/controller.dart';
import '../studio/track.dart';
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
  transitionDuration: Duration.zero,
  width: 372,
  maxHeight: 492,
  builder: (context) => _QueuePanel(studio),
);

class _QueuePanel extends StatefulWidget {
  const _QueuePanel(this.studio);

  final StudioController studio;

  @override
  State<_QueuePanel> createState() => _QueuePanelState();
}

class _QueuePanelState extends State<_QueuePanel> {
  ScrollController? _scroll;
  final _initialRow = FocusNode(debugLabel: 'queue-initial-row');
  int? _initialIndex;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          _initialRow.context != null &&
          ModalRoute.isCurrentOf(context) == true) {
        _initialRow.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _initialRow.dispose();
    _scroll?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final studio = widget.studio;
    final colors = palette(context);
    final scale = MediaQuery.textScalerOf(context);
    final lineHeight = math.max(
      60.0,
      (scale.scale(14) * 1.25).ceil() + (scale.scale(12) * 1.25).ceil() + 23.0,
    );
    final headerHeight = math.max(50.0, scale.scale(16) * 1.25 + 14);
    return ListenableBuilder(
      listenable: studio,
      builder: (context, _) => LayoutBuilder(
        builder: (context, bounds) {
          final queue = studio.queue;
          final active = queue.indexWhere(
            (item) => item.id == studio.current?.id,
          );
          _initialIndex ??= math.max(0, active);
          final viewport = math.max(0.0, bounds.maxHeight - headerHeight);
          final maxOffset = math.max(0.0, queue.length * lineHeight - viewport);
          final target = ((active + .5) * lineHeight - viewport / 2).clamp(
            0.0,
            maxOffset,
          );
          // Set the offset before building the first frame. While browsing,
          // changes of track shouldn't steal the user's position.
          final scroll = _scroll ??= ScrollController(
            initialScrollOffset: target,
            keepScrollOffset: false,
          );
          final showTimes = bounds.maxWidth >= 254 && scale.scale(12) <= 20;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: math.min(headerHeight, bounds.maxHeight),
                child: Padding(
                  padding: const EdgeInsets.only(left: 10, bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text.rich(
                            TextSpan(
                              text: '播放队列',
                              style: type(
                                16,
                                color: colors.ink,
                                weight: FontWeight.w700,
                              ),
                              children: [
                                TextSpan(
                                  text: ' · ${queue.length} 首',
                                  style: type(13, color: colors.muted),
                                ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      if (active >= 0 &&
                          maxOffset > 0 &&
                          bounds.maxWidth >= 196)
                        RoundTool(
                          key: const ValueKey('queue-locate'),
                          label: '定位到当前歌曲',
                          icon: CupertinoIcons.scope,
                          color: colors.ink,
                          size: 38,
                          iconSize: 18,
                          onTap: () {
                            if (!scroll.hasClients) return;
                            if (quiet(context)) {
                              scroll.jumpTo(target);
                            } else {
                              scroll.animateTo(
                                target,
                                duration: motionTime(context, 245),
                                curve: cleanEase,
                              );
                            }
                          },
                        ),
                      QueueModeButton(studio),
                    ],
                  ),
                ),
              ),
              Flexible(
                child: queue.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          '队列为空',
                          style: type(14, color: colors.muted),
                        ),
                      )
                    : ListView.builder(
                        key: const ValueKey('queue-popover-list'),
                        controller: scroll,
                        primary: false,
                        padding: EdgeInsets.zero,
                        shrinkWrap: true,
                        itemExtent: lineHeight,
                        itemCount: queue.length,
                        itemBuilder: (_, index) => Builder(
                          builder: (context) {
                            final track = queue[index];
                            final current = index == active;
                            void tools(Rect anchor) => songTools(
                              context,
                              studio,
                              track,
                              anchor,
                              removal: studio.together.room != null
                                  ? null
                                  : (
                                      label: '从队列删除',
                                      run: () => studio.removeFromQueue(track),
                                    ),
                            );
                            return CallbackShortcuts(
                              bindings: {
                                const SingleActivator(
                                  LogicalKeyboardKey.contextMenu,
                                ): () =>
                                    tools(anchorRect(context)),
                                const SingleActivator(
                                  LogicalKeyboardKey.f10,
                                  shift: true,
                                ): () =>
                                    tools(anchorRect(context)),
                              },
                              child: GestureDetector(
                                onSecondaryTapUp: (details) => tools(
                                  details.globalPosition & const Size(1, 1),
                                ),
                                onLongPressStart: (details) => tools(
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
                                  focusNode: index == _initialIndex
                                      ? _initialRow
                                      : null,
                                  selected: current,
                                  compact: true,
                                  showFocusRing: false,
                                  subtitle: track.credit,
                                  trailing:
                                      showTimes &&
                                          track.duration > Duration.zero
                                      ? clockText(track.duration)
                                      : null,
                                  leading: _QueueArt(studio, track, current),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _QueueArt extends StatelessWidget {
  const _QueueArt(this.studio, this.track, this.current);

  final StudioController studio;
  final StudioTrack track;
  final bool current;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [
      RecordArt(
        track,
        backend: studio.backend,
        online: true,
        size: 42,
        radius: 10,
      ),
      if (current)
        Container(
          key: const ValueKey('queue-active-art'),
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: const Color(0x80000000),
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                studio.playing
                    ? CupertinoIcons.waveform
                    : CupertinoIcons.pause_fill,
                size: 18,
                color: white,
              ),
              const SizedBox(height: 5),
              RepaintBoundary(
                child: ValueListenableBuilder<Timeline>(
                  valueListenable: studio.timeline,
                  builder: (_, time, _) {
                    final total = time.total > Duration.zero
                        ? time.total
                        : track.duration;
                    if (total.inMilliseconds <= 0) {
                      return const SizedBox.shrink();
                    }
                    final fraction =
                        (time.position.inMilliseconds / total.inMilliseconds)
                            .clamp(0.0, 1.0);
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: SizedBox(
                        width: 26,
                        height: 2,
                        child: ColoredBox(
                          color: const Color(0x70ffffff),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: fraction,
                              heightFactor: 1,
                              child: const ColoredBox(color: white),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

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
