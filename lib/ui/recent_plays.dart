import 'package:cupertino_ui/cupertino_ui.dart';

import '../features/social.dart';
import '../studio/controller.dart';
import 'design.dart';
import 'feature_layout.dart';
import 'recent_history_actions.dart';
import 'record_widgets.dart';
import 'social_post.dart' show socialDate;
import 'social_widgets.dart';
import 'glass_popover.dart';
import 'sort_menu.dart';

class RecentPlays extends StatefulWidget {
  const RecentPlays({
    super.key,
    required this.studio,
    required this.uid,
    this.bottom = 28,
    this.dates = false,
  });
  final StudioController studio;
  final String uid;
  final double bottom;
  final bool dates;
  @override
  State<RecentPlays> createState() => _RecentPlaysState();
}

class _RecentPlaysState extends State<RecentPlays> {
  final _entrance = TrackListEntrance();
  final selected = <String, HeardTrack>{};
  int revision = 0;
  bool editing = false, busy = false, counts = false, descending = true;

  List<HeardTrack> ordered(List<HeardTrack> rows) {
    int? count(HeardTrack row) =>
        row.count ?? (row.deviceCount == 0 ? null : row.deviceCount);
    final result = rows.toList()
      ..sort((left, right) {
        final first = counts ? count(left) : left.time,
            second = counts ? count(right) : right.time;
        if (first == null && second != null) return 1;
        if (first != null && second == null) return -1;
        final compare = (first ?? 0).compareTo(second ?? 0);
        if (compare != 0) return descending ? -compare : compare;
        final time = right.time.compareTo(left.time);
        return time != 0 ? time : left.track.id.compareTo(right.track.id);
      });
    return result;
  }

  Future<void> remove() async {
    final studio = widget.studio,
        uid = widget.uid,
        account = studio.accountRevision,
        rows = selected.values.toList();
    if (busy || rows.isEmpty) return;
    setState(() => busy = true);
    try {
      if (!await confirmFeature(
            context,
            '删除 ${rows.length} 条播放记录',
            detail: '仅从本机此账号的最近播放和听歌足迹中移除。',
            submit: '删除记录',
          ) ||
          !mounted ||
          studio.accountRevision != account ||
          (await studio.viewer)?.id != uid ||
          studio.accountRevision != account) {
        return;
      }
      await studio.recentHistory.removeMany(uid, rows);
      if (mounted) {
        setState(() {
          selected.clear();
          editing = false;
          revision++;
        });
      }
    } catch (_) {
      if (mounted) studio.notifyUser('未能保存删除记录，请重试');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final studio = widget.studio, uid = widget.uid;
    return ListenableBuilder(
      listenable: studio,
      builder: (context, _) => SocialFeed<HeardTrack>(
        key: ValueKey((uid, revision)),
        bottom: widget.bottom,
        trackEntrance: _entrance,
        load: (_, _) async => SocialPage(
          await studio.recentHistory.visible(
            uid,
            await SocialApi(studio.backend.runFeature).countedFootprints(uid),
          ),
        ),
        identity: (row) => row.track.id,
        order: ordered,
        empty: widget.dates ? '暂无听歌足迹' : '还没有播放记录',
        loading: const TrackListSkeleton(count: 8, statistic: true),
        loadingMore: const TrackListSkeleton(count: 2, statistic: true),
        header: Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 2,
          runSpacing: 6,
          children: [
            Builder(
              builder: (button) => RoundTool(
                key: const ValueKey('recent-sort'),
                label: '最近播放排序',
                color: palette(context).muted,
                iconSize: 19,
                icon: descending
                    ? CupertinoIcons.sort_down
                    : CupertinoIcons.sort_up,
                onTap: () async {
                  final choice = await chooseSort(
                    context,
                    anchorRect(button),
                    title: '最近播放排序',
                    field: counts,
                    descending: descending,
                    labels: const {false: '播放时间', true: '播放次数'},
                  );
                  if (mounted && choice != null) {
                    setState(() {
                      counts = choice.$1;
                      descending = choice.$2;
                    });
                  }
                },
              ),
            ),
            if (editing)
              _HistoryTool(
                '删除 (${selected.length})',
                icon: CupertinoIcons.trash,
                color: palette(context).error,
                onTap: selected.isEmpty || busy ? null : remove,
              ),
            _HistoryTool(
              editing ? '取消' : '批量选择',
              key: const ValueKey('recent-batch'),
              color: editing
                  ? palette(context).lyricInk
                  : palette(context).muted,
              icon: editing
                  ? CupertinoIcons.xmark
                  : CupertinoIcons.checkmark_circle,
              onTap: busy
                  ? null
                  : () => setState(() {
                      editing = !editing;
                      selected.clear();
                    }),
            ),
          ],
        ),
        row: (row, rows) {
          final index = rows.indexOf(row), id = row.track.id;
          final checked = selected.containsKey(id);
          final tile = TrackSelection(
            editing: editing,
            checked: checked,
            title: row.track.title,
            onSelect: busy
                ? null
                : () => setState(() {
                    if (checked) {
                      selected.remove(id);
                    } else {
                      selected[id] = row;
                    }
                  }),
            child: TrackRow(
              track: row.track,
              order: index,
              studio: studio,
              playlist: [for (final item in rows) item.track],
              onlineArt: true,
              statistic: row.count != null
                  ? '${row.count} 次'
                  : row.deviceCount > 0
                  ? '本机 ${row.deviceCount} 次'
                  : '暂无次数',
              removal: recentRemoval(
                context,
                studio,
                uid,
                row,
                () => setState(() => revision++),
              ),
            ),
          );
          if (!widget.dates || counts) return tile;
          final date = socialDate(row.time);
          if (date.isEmpty ||
              index > 0 && socialDate(rows[index - 1].time) == date) {
            return tile;
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 5),
                child: Text(
                  date,
                  style: mono(13, color: palette(context).muted),
                ),
              ),
              tile,
            ],
          );
        },
      ),
    );
  }
}

class _HistoryTool extends StatelessWidget {
  const _HistoryTool(
    this.label, {
    super.key,
    required this.icon,
    required this.color,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = onTap == null
        ? palette(context).muted.withValues(alpha: .6)
        : color;
    return SpringTap(
      label: label,
      onTap: onTap,
      radius: 13,
      hint: false,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              softSwap(
                context,
                millis: feedbackTime,
                child: Icon(
                  icon,
                  key: ValueKey(icon),
                  size: 17,
                  color: foreground,
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type(13, color: foreground, weight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
