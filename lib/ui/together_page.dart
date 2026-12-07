import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../studio/controller.dart';
import '../studio/together.dart';
import 'design.dart';
import 'feature_layout.dart';
import 'liquid_surface.dart';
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
    invite.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([model, widget.studio]),
    builder: (context, _) {
      final room = model.room,
          owner = model.owner,
          colors = palette(context),
          song = widget.studio.current;
      return FeatureFrame(
        name: '一起听',
        player: widget.studio,
        trailing: RoundTool(
          label: '刷新房间',
          icon: CupertinoIcons.refresh,
          onTap: !model.enabled || busy
              ? null
              : () => act(owner == null ? model.start : model.refresh),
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
                constraints: const BoxConstraints(maxWidth: 536),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LiquidSurface(
                      radius: 32,
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  CupertinoIcons.headphones,
                                  size: 18,
                                  color: colors.accent,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    room == null
                                        ? '双人听歌'
                                        : '${room.members.length} 人在房间',
                                    style: type(14, color: colors.muted),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '实验功能，尚不完善',
                              style: type(13, color: colors.muted),
                            ),
                            const SizedBox(height: 22),
                            Row(
                              children: [
                                if (song != null) ...[
                                  SocialImage(
                                    song.art,
                                    size: 76,
                                    person: false,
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
                                            (room == null ? '邀请好友一起听' : '等待播放'),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: type(
                                          25,
                                          weight: FontWeight.w700,
                                        ),
                                      ),
                                      if (song != null)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 5,
                                          ),
                                          child: Text(
                                            song.credit,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: type(
                                              14,
                                              color: colors.muted,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 24),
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
                                    '创建房间',
                                    icon: CupertinoIcons.plus,
                                    primary: true,
                                    onTap: busy
                                        ? null
                                        : () => act(() => model.createOrJoin()),
                                  ),
                                  ActionPill(
                                    '使用邀请链接',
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
                              ActionPill(
                                '复制邀请',
                                icon: CupertinoIcons.link,
                                primary: true,
                                onTap: busy
                                    ? null
                                    : () => act(() async {
                                        await Clipboard.setData(
                                          ClipboardData(
                                            text: room
                                                .invite(owner, song?.remoteId)
                                                .toString(),
                                          ),
                                        );
                                        if (mounted) {
                                          setState(() => notice = '邀请链接已复制');
                                        }
                                      }),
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
                                child: Text(
                                  member.name,
                                  style: type(16),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                member.id == owner
                                    ? '我'
                                    : member.id == room.creator
                                    ? '房主'
                                    : '',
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
