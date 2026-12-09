import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../features/social.dart';
import '../studio/controller.dart';
import '../studio/together.dart';
import '../studio/track.dart';
import 'design.dart';
import 'feature_layout.dart';
import 'liquid_surface.dart';
import 'share_song.dart';
import 'social_widgets.dart';

class TogetherPage extends StatefulWidget {
  const TogetherPage(this.studio, {super.key});
  final StudioController studio;
  @override
  State<TogetherPage> createState() => _TogetherPageState();
}

class _TogetherPageState extends State<TogetherPage> {
  Together get model => widget.studio.together;
  final invite = TextEditingController();
  bool busy = false, joining = false;
  String? notice;
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    model.addListener(_syncClock);
    _syncClock();
    if (model.enabled && model.room == null) {
      unawaited(model.checkIncomingInvites());
    }
  }

  Future<void> _inviteFriend() async {
    final viewer = await widget.studio.viewer;
    if (!mounted) return;
    if (viewer == null) {
      setState(() => notice = '请先登录后再邀请好友');
      return;
    }
    final api = SocialApi(widget.studio.backend.runFeature);
    final peer = await pickSocialFriend(
      context,
      api,
      viewer,
      title: '邀请好友一起听',
    );
    if (!mounted || peer == null) return;
    await act(() async {
      await model.inviteFriend(peer);
      if (mounted) {
        setState(() => notice = '已向 ${peer.name} 发送一起听邀请');
      }
    });
  }

  void _syncClock() {
    if (model.room != null) {
      _clockTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted && model.room != null) setState(() {});
      });
    } else {
      _clockTimer?.cancel();
      _clockTimer = null;
    }
  }

  Future<void> act(Future<void> Function() work) async {
    if (busy) return;
    setState(() {
      busy = true;
      notice = null;
    });
    try {
      await work();
    } catch (error) {
      if (mounted) setState(() => notice = socialError(error));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    model.removeListener(_syncClock);
    _clockTimer?.cancel();
    invite.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([model, widget.studio]),
    builder: (context, _) {
      final room = model.room,
          owner = model.owner,
          partner = model.partner,
          colors = palette(context),
          song = widget.studio.current;
      final statusLabel = room == null
          ? '双人同步听歌'
          : model.reconnecting
          ? '重连中 · 自动同步进度'
          : room.connected
          ? '已连接 · 进度与队列实时同步'
          : '等待好友加入 · ${room.members.length} 人在房间';
      return FeatureFrame(
        name: '一起听',
        player: widget.studio,
        trailing: RoundTool(
          label: '刷新房间',
          icon: CupertinoIcons.refresh,
          onTap: !model.enabled || busy
              ? null
              : () => act(owner == null ? model.start : model.resyncNow),
        ),
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            detailClearance(widget.studio.current != null),
          ),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (room == null && model.incomingInvite != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: TogetherInviteBanner(
                          studio: widget.studio,
                          openOnAccept: false,
                          onStatus: (msg) {
                            if (mounted) setState(() => notice = msg);
                          },
                        ),
                      ),
                    LiquidSurface(
                      radius: 32,
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: room == null
                                        ? colors.muted.withValues(alpha: .45)
                                        : model.reconnecting
                                        ? const Color(0xFFF59E0B)
                                        : colors.accent,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    statusLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: type(
                                      13.5,
                                      color: room != null
                                          ? colors.accent
                                          : colors.muted,
                                      weight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (room != null && partner != null)
                                  Text(
                                    '与 ${partner.name}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: type(12.5, color: colors.muted),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            Row(
                              children: [
                                if (song != null) ...[
                                  SocialImage(
                                    song.art,
                                    size: 76,
                                    person: false,
                                    radius: 18,
                                  ),
                                  const SizedBox(width: 16),
                                ],
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        song?.title ??
                                            (room == null
                                                ? '邀请好友一起听'
                                                : '等待播放'),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: type(
                                          23,
                                          weight: FontWeight.w700,
                                        ),
                                      ),
                                      if (song != null)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 4,
                                          ),
                                          child: Text(
                                            song.credit,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: type(
                                              14,
                                              color: colors.muted,
                                            ),
                                          ),
                                        ),
                                      if (room != null && song != null)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 6,
                                          ),
                                          child: ValueListenableBuilder(
                                            valueListenable:
                                                widget.studio.timeline,
                                            builder: (context, time, _) => Text(
                                              '${widget.studio.playing ? '正在同步播放' : '已暂停'}  ·  '
                                              '${clockText(time.position)} / ${clockText(time.total)}',
                                              style: mono(
                                                12,
                                                color: colors.muted,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (room != null) ...[
                              const SizedBox(height: 18),
                              Row(
                                spacing: 10,
                                children: [
                                  Expanded(
                                    child: _TogetherStatTile(
                                      key: const ValueKey(
                                        'together-session-duration',
                                      ),
                                      label: '本次一起听',
                                      value: formatTogetherClock(
                                        model.sessionDuration,
                                      ),
                                      accent: true,
                                    ),
                                  ),
                                  Expanded(
                                    child: _TogetherStatTile(
                                      key: const ValueKey(
                                        'together-total-duration',
                                      ),
                                      label: '累计时长',
                                      value: formatTogetherSummary(
                                        model.totalDuration,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: _TogetherStatTile(
                                      key: const ValueKey(
                                        'together-queue-count',
                                      ),
                                      label: '同步队列',
                                      value: '${widget.studio.queue.length} 首',
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 20),
                            if (!model.enabled)
                              ActionPill(
                                '开启一起听',
                                icon: CupertinoIcons.headphones,
                                primary: true,
                                onTap: busy
                                    ? null
                                    : () => act(() => model.setEnabled(true)),
                              )
                            else if (owner == null)
                              Text(
                                model.initialized ? '登录后使用一起听' : '正在读取账号…',
                                style: type(15),
                              )
                            else if (room == null)
                              Wrap(
                                spacing: 10,
                                runSpacing: 8,
                                children: [
                                  ActionPill(
                                    '邀请好友',
                                    key: const ValueKey(
                                      'together-invite-friend',
                                    ),
                                    icon: CupertinoIcons.person_add,
                                    primary: true,
                                    onTap: busy ? null : _inviteFriend,
                                  ),
                                  ActionPill(
                                    '创建房间',
                                    icon: CupertinoIcons.plus,
                                    onTap: busy
                                        ? null
                                        : () => act(() => model.createOrJoin()),
                                  ),
                                  ActionPill(
                                    '邀请链接',
                                    icon: CupertinoIcons.link,
                                    selected: joining,
                                    onTap: busy
                                        ? null
                                        : () => setState(
                                            () => joining = !joining,
                                          ),
                                  ),
                                ],
                              )
                            else
                              Wrap(
                                spacing: 10,
                                runSpacing: 8,
                                children: [
                                  ActionPill(
                                    '邀请好友',
                                    key: const ValueKey(
                                      'together-invite-friend',
                                    ),
                                    icon: CupertinoIcons.person_add,
                                    primary: true,
                                    onTap: busy ? null : _inviteFriend,
                                  ),
                                  ActionPill(
                                    '复制链接',
                                    icon: CupertinoIcons.link,
                                    onTap: busy
                                        ? null
                                        : () => act(() async {
                                            await Clipboard.setData(
                                              ClipboardData(
                                                text: room
                                                    .invite(
                                                      owner,
                                                      song?.remoteId,
                                                    )
                                                    .toString(),
                                              ),
                                            );
                                            if (mounted) {
                                              setState(
                                                () => notice = '邀请链接已复制',
                                              );
                                            }
                                          }),
                                  ),
                                  ActionPill(
                                    '立即同步进度',
                                    key: const ValueKey('together-resync'),
                                    icon: CupertinoIcons.arrow_2_circlepath,
                                    onTap: busy
                                        ? null
                                        : () => act(() async {
                                            await model.resyncNow();
                                            if (mounted) {
                                              setState(
                                                () => notice = '已同步当前播放队列与进度',
                                              );
                                            }
                                          }),
                                  ),
                                ],
                              ),
                            reveal(
                              context,
                              joining &&
                                      room == null &&
                                      model.enabled &&
                                      owner != null
                                  ? Padding(
                                      padding: const EdgeInsets.only(top: 12),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: GlassInput(
                                              controller: invite,
                                              placeholder: '网易云一起听邀请链接',
                                              decoration: fieldDecoration(
                                                context,
                                              ),
                                              onChanged: (_) => setState(() {}),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          RoundTool(
                                            label: '加入房间',
                                            icon: CupertinoIcons
                                                .arrow_right_circle_fill,
                                            color: colors.accent,
                                            onTap:
                                                busy ||
                                                    invite.text.trim().isEmpty
                                                ? null
                                                : () => act(
                                                    () => model.createOrJoin(
                                                      invite.text,
                                                    ),
                                                  ),
                                          ),
                                        ],
                                      ),
                                    )
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (room == null && model.lastSummary != null) ...[
                      const SizedBox(height: 16),
                      LiquidSurface(
                        radius: 22,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                CupertinoIcons.clock,
                                size: 18,
                                color: colors.accent,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '上次一起听 ${formatTogetherSummary(Duration(seconds: model.lastSummary!.thisDurationSeconds))}'
                                  ' · 累计 ${formatTogetherSummary(Duration(seconds: model.lastSummary!.totalDurationSeconds))}',
                                  style: type(13.5, color: colors.muted),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    if (room != null) ...[
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '房间成员',
                              style: type(18, weight: FontWeight.w700),
                            ),
                          ),
                          RoundTool(
                            label: '结束一起听',
                            icon: CupertinoIcons.power,
                            onTap: busy
                                ? null
                                : () => act(() async {
                                    if (await confirmFeature(
                                          context,
                                          '结束一起听？',
                                          detail: '双方将退出当前房间。',
                                          submit: '结束',
                                        ) &&
                                        model.room?.id == room.id) {
                                      await model.leave();
                                    }
                                  }),
                          ),
                        ],
                      ),
                      for (final member in room.members)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Row(
                            children: [
                              SocialImage(member.avatar, size: 40),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      member.name,
                                      style: type(16, weight: FontWeight.w500),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    if (member.id != owner &&
                                        room.partnerDevice != null)
                                      Text(
                                        room.partnerDevice!,
                                        style: type(12, color: colors.muted),
                                      ),
                                  ],
                                ),
                              ),
                              Text(
                                member.id == owner
                                    ? '我'
                                    : member.id == room.creator
                                    ? '房主'
                                    : '在线',
                                style: type(13, color: colors.muted),
                              ),
                            ],
                          ),
                        ),
                    ],
                    reveal(
                      context,
                      notice == null && model.error == null
                          ? null
                          : Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text(
                                notice ?? model.error!,
                                textAlign: TextAlign.center,
                                style: type(14, color: colors.muted),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _TogetherStatTile extends StatelessWidget {
  const _TogetherStatTile({
    super.key,
    required this.label,
    required this.value,
    this.accent = false,
  });

  final String label, value;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.fill.withValues(alpha: colors.dark ? .42 : .55),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accent
              ? colors.accent.withValues(alpha: .28)
              : colors.rule,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: type(11.5, color: colors.muted, weight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: mono(
              14.5,
              color: accent ? colors.accent : colors.ink,
            ).copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// Compact live Together duration pill used in PlayerSheet header and Messages
/// bar whenever the user is in an active listen-together room.
class TogetherLivePill extends StatefulWidget {
  const TogetherLivePill({
    super.key,
    required this.studio,
    this.compact = false,
    this.onTap,
  });

  final StudioController studio;
  final bool compact;
  final VoidCallback? onTap;

  @override
  State<TogetherLivePill> createState() => _TogetherLivePillState();
}

class _TogetherLivePillState extends State<TogetherLivePill> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    widget.studio.together.addListener(_syncTimer);
    _syncTimer();
  }

  @override
  void didUpdateWidget(TogetherLivePill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.studio != widget.studio) {
      oldWidget.studio.together.removeListener(_syncTimer);
      widget.studio.together.addListener(_syncTimer);
      _syncTimer();
    }
  }

  void _syncTimer() {
    if (widget.studio.together.room != null) {
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted && widget.studio.together.room != null) setState(() {});
      });
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    widget.studio.together.removeListener(_syncTimer);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.studio.together,
      builder: (context, _) {
        final together = widget.studio.together;
        final room = together.room;
        if (room == null) return const SizedBox.shrink();
        final colors = palette(context);
        final partner = together.partner;
        final clock = formatTogetherClock(together.sessionDuration);
        final label = widget.compact || partner == null
            ? '一起听 · $clock'
            : '与 ${partner.name} · $clock';
        return SpringTap(
          label: '一起听 $clock，点击查看详情',
          radius: 999,
          onTap:
              widget.onTap ??
              () => openSocial(context, TogetherPage(widget.studio)),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: widget.compact ? 10 : 12,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: colors.accentWash.withValues(
                alpha: colors.dark ? .72 : .88,
              ),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: colors.accent.withValues(alpha: .35),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  CupertinoIcons.headphones,
                  size: 13.5,
                  color: colors.accent,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: mono(
                      11.5,
                      color: colors.accent,
                    ).copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Interactive banner shown in MessagesPage and TogetherPage when a friend has
/// an active, joinable Listen Together invitation waiting.
class TogetherInviteBanner extends StatefulWidget {
  const TogetherInviteBanner({
    super.key,
    required this.studio,
    this.openOnAccept = true,
    this.onStatus,
  });

  final StudioController studio;
  final bool openOnAccept;
  final ValueChanged<String>? onStatus;

  @override
  State<TogetherInviteBanner> createState() => _TogetherInviteBannerState();
}

class _TogetherInviteBannerState extends State<TogetherInviteBanner> {
  bool _joining = false;

  Future<void> _accept(TogetherIncomingInvite pending) async {
    if (_joining) return;
    setState(() => _joining = true);
    try {
      await widget.studio.together.acceptIncomingInvite(pending);
      if (!mounted) return;
      widget.studio.notifyUser('已加入 ${pending.sender.name} 的一起听房间');
      widget.onStatus?.call('已加入 ${pending.sender.name} 的一起听房间');
      if (widget.openOnAccept) {
        await openSocial(context, TogetherPage(widget.studio));
      }
    } catch (error) {
      final msg = socialError(error);
      widget.studio.notifyUser(msg);
      widget.onStatus?.call(msg);
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.studio.together,
      builder: (context, _) {
        final together = widget.studio.together;
        final pending = together.incomingInvite;
        if (pending == null || together.room != null) {
          return const SizedBox.shrink();
        }
        final colors = palette(context);
        return LiquidSurface(
          key: const ValueKey('together-invite-banner'),
          radius: 24,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Row(
              children: [
                SocialImage(pending.sender.avatar, size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Icon(
                            CupertinoIcons.headphones,
                            size: 13,
                            color: colors.accent,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '收到一起听邀请',
                            style: type(
                              11.5,
                              color: colors.accent,
                              weight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${pending.sender.name} 邀请你一起听歌',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: type(14.5, weight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ActionPill(
                  _joining ? '加入中…' : '加入',
                  key: const ValueKey('together-accept-invite'),
                  primary: true,
                  onTap: _joining ? null : () => _accept(pending),
                ),
                const SizedBox(width: 4),
                RoundTool(
                  key: const ValueKey('together-dismiss-invite'),
                  label: '忽略邀请',
                  icon: CupertinoIcons.xmark,
                  size: 32,
                  iconSize: 15,
                  onTap: _joining
                      ? null
                      : () => together.dismissIncomingInvite(
                          pending.invite.roomId,
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
