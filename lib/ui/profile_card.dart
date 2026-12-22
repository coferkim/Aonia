import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../features/social.dart';
import 'cloud_art.dart';
import 'design.dart';
import 'social_widgets.dart';

class ProfileCard extends StatelessWidget {
  const ProfileCard({
    super.key,
    required this.user,
    required this.onArchive,
    this.onLogin,
    this.onArtist,
    this.membership,
    this.pendant,
    this.total,
    this.background,
    this.deviceCover,
    this.onEditCover,
    this.onConnections,
  });
  final SocialUser? user;
  final Future<Membership?>? membership;
  final Future<String?>? pendant, total, background;
  final Future<Uint8List?>? deviceCover;
  final ValueChanged<BuildContext>? onEditCover;
  final ValueChanged<bool>? onConnections;
  final VoidCallback? onArchive, onLogin, onArtist;

  @override
  Widget build(BuildContext context) {
    final account = user, colors = palette(context);
    final undercoat = Color.lerp(colors.fill, colors.accent, .10)!;
    final ground = ColoredBox(color: undercoat);
    final fallback = Stack(
      key: const ValueKey('profile-ambient-background'),
      fit: StackFit.expand,
      children: [
        ground,
        if (account?.avatar case final String avatar) ...[
          CloudArt(
            avatar,
            key: const ValueKey('profile-avatar-cover'),
            pixels: 320,
            placeholder: ground,
          ),
          // Paint a stable overlay in banner coordinates. A color-filtered
          // layer would be re-composited as the viewport clips the image.
          ColoredBox(color: undercoat.withValues(alpha: .64)),
        ],
      ],
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        final width = bounds.maxWidth;
        final inset = width < 440 ? 16.0 : 24.0;
        final coverHeight = account == null
            ? 84.0
            : (width * .205).clamp(112.0, 164.0);
        const avatarSize = 76.0;
        const overlap = 36.0;
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final stackFooter = width < 338 || scale > 1.25;
        final stats = account == null
            ? null
            : SizedBox(
                width: (width - inset * 2).clamp(0, stackFooter ? 190 : 142),
                child: Row(
                  children: [
                    Expanded(
                      child: _ProfileStat(
                        '关注',
                        account.follows,
                        onConnections == null
                            ? null
                            : () => onConnections!(false),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _ProfileStat(
                        '粉丝',
                        account.followers,
                        onConnections == null
                            ? null
                            : () => onConnections!(true),
                      ),
                    ),
                  ],
                ),
              );
        final archive = onArchive == null || account == null
            ? null
            : FutureBuilder<String?>(
                future: total,
                builder: (context, result) => _ArchiveLink(
                  value: result.data,
                  loading: result.connectionState == ConnectionState.waiting,
                  onTap: onArchive!,
                ),
              );
        final radius = BorderRadius.circular(28);
        return RepaintBoundary(
          key: const ValueKey('profile-card-surface'),
          child: ClipRRect(
            borderRadius: radius,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  color: colors.high ? colors.line : colors.rule,
                ),
              ),
              child: ColoredBox(
                color: colors.surface,
                child: Stack(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          key: const ValueKey('profile-banner'),
                          height: coverHeight,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              FutureBuilder<Uint8List?>(
                                key: ValueKey(account?.id),
                                future: deviceCover,
                                builder: (context, local) {
                                  final bytes = deviceCover == null
                                      ? null
                                      : local.data;
                                  final cloud = FutureBuilder<String?>(
                                    future: background,
                                    builder: (context, result) {
                                      final url = preferredCover([
                                        result.data,
                                        account?.cover,
                                      ]);
                                      return url == null
                                          ? fallback
                                          : CloudArt(
                                              url,
                                              key: ValueKey(
                                                'profile-cover-$url',
                                              ),
                                              placeholder: fallback,
                                              alternatives: [
                                                preferredCover([
                                                  account?.cover,
                                                ]),
                                              ],
                                              pixels:
                                                  (width *
                                                          MediaQuery.devicePixelRatioOf(
                                                            context,
                                                          ))
                                                      .ceil()
                                                      .clamp(420, 2000),
                                            );
                                    },
                                  );
                                  return softSwap(
                                    context,
                                    expand: true,
                                    child: bytes == null
                                        ? cloud
                                        : Image.memory(
                                            bytes,
                                            key: ObjectKey(bytes),
                                            fit: BoxFit.cover,
                                            excludeFromSemantics: true,
                                            errorBuilder: (_, _, _) => cloud,
                                          ),
                                  );
                                },
                              ),
                              if (onEditCover != null)
                                Positioned(
                                  top: 12,
                                  right: 12,
                                  child: Builder(
                                    builder: (button) => RoundTool(
                                      key: const ValueKey('edit-profile-cover'),
                                      label: '本机主页背景',
                                      icon: CupertinoIcons.photo,
                                      iconSize: 18,
                                      color: white,
                                      fill: const Color(0xe0212226),
                                      onTap: () => onEditCover!(button),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(inset, 12, inset, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: avatarSize + 12,
                                ),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: avatarSize - overlap - 12,
                                  ),
                                  child: Wrap(
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 8,
                                    runSpacing: 4,
                                    children: [
                                      Semantics(
                                        header: true,
                                        child: Text(
                                          account?.name ?? '我的音乐主页',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: type(
                                            24,
                                            weight: FontWeight.w700,
                                            color: colors.ink,
                                          ),
                                        ),
                                      ),
                                      FutureBuilder<Membership?>(
                                        future: membership,
                                        builder: (context, result) {
                                          final member =
                                              result.data ??
                                              account?.membership;
                                          return member == null
                                              ? const SizedBox.shrink()
                                              : _ProfileBadge(
                                                  label: [
                                                    member.label,
                                                    if (member.tier !=
                                                            MemberTier
                                                                .standard &&
                                                        (member.level ?? 0) > 0)
                                                      '${member.level}',
                                                  ].join(' '),
                                                  premium:
                                                      member.tier !=
                                                      MemberTier.standard,
                                                );
                                        },
                                      ),
                                      if (account?.level case final int level)
                                        _ProfileBadge(label: 'Lv.$level'),
                                      if (onArtist != null)
                                        _ArtistEntryPill(onTap: onArtist!),
                                    ],
                                  ),
                                ),
                              ),
                              if (account != null &&
                                  account.signature.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: Text(
                                    account.signature,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: type(14, color: colors.muted),
                                  ),
                                ),
                              if (stats != null) ...[
                                const SizedBox(height: 12),
                                SizedBox(
                                  height: 1,
                                  width: double.infinity,
                                  child: ColoredBox(color: colors.rule),
                                ),
                                const SizedBox(height: 6),
                                if (archive == null)
                                  stats
                                else if (stackFooter) ...[
                                  stats,
                                  const SizedBox(height: 4),
                                  archive,
                                ] else
                                  Row(
                                    children: [
                                      stats,
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Align(
                                          alignment: Alignment.centerRight,
                                          child: archive,
                                        ),
                                      ),
                                    ],
                                  ),
                              ] else if (onLogin != null ||
                                  onArchive != null) ...[
                                const SizedBox(height: 12),
                                ActionPill(
                                  '扫码登录',
                                  primary: true,
                                  onTap: onLogin ?? onArchive,
                                  icon: CupertinoIcons.qrcode_viewfinder,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    Positioned(
                      top: coverHeight - overlap,
                      left: inset,
                      child: RepaintBoundary(
                        child: _ProfileAvatar(
                          account,
                          pendant,
                          size: avatarSize,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar(this.user, this.pendant, {required this.size});
  final SocialUser? user;
  final Future<String?>? pendant;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: palette(context).surface,
          ),
          child: Center(child: SocialImage(user?.avatar, size: size - 8)),
        ),
        FutureBuilder<String?>(
          future: pendant,
          builder: (context, result) {
            final image = user?.pendant ?? result.data;
            return image == null ? const SizedBox.shrink() : _Adornment(image);
          },
        ),
        if (user?.avatarBadge case final String badge)
          Positioned(
            bottom: 3,
            right: 2,
            child: SizedBox.square(dimension: 23, child: _Adornment(badge)),
          ),
      ],
    ),
  );
}

class _Adornment extends StatelessWidget {
  const _Adornment(this.url);
  final String url;

  @override
  Widget build(BuildContext context) => Image.network(
    url,
    key: ValueKey(url),
    fit: BoxFit.contain,
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) => const SizedBox.shrink(),
    frameBuilder: (context, child, frame, sync) =>
        artworkFrame(context, child, frame, sync, const SizedBox.shrink()),
  );
}

class _ArtistEntryPill extends StatelessWidget {
  const _ArtistEntryPill({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final fill = colors.high
        ? colors.ink
        : colors.accent.withValues(alpha: colors.dark ? .22 : .12);
    final border = colors.high
        ? colors.ink
        : colors.accent.withValues(alpha: colors.dark ? .44 : .28);
    final fg = colors.high ? colors.paper : colors.accent;
    return SpringTap(
      key: const ValueKey('profile-artist'),
      label: '音乐人主页',
      radius: 14,
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border, width: .9),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(CupertinoIcons.music_mic, size: 12, color: fg),
              const SizedBox(width: 4),
              Text(
                '音乐人主页',
                maxLines: 1,
                softWrap: false,
                style: type(11.5, weight: FontWeight.w600, color: fg),
              ),
              const SizedBox(width: 2),
              Icon(CupertinoIcons.chevron_forward, size: 11, color: fg),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileBadge extends StatelessWidget {
  const _ProfileBadge({required this.label, this.premium = false});
  final String label;
  final bool premium;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final showTier = premium && !colors.high;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: showTier
            ? (colors.dark ? const Color(0xff463623) : const Color(0xfff6e8d0))
            : colors.fill,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: type(
            11,
            weight: FontWeight.w600,
            color: showTier
                ? (colors.dark
                      ? const Color(0xfff8d7a1)
                      : const Color(0xff6a461e))
                : colors.ink,
          ),
        ),
      ),
    );
  }
}

class _ProfileStat extends StatelessWidget {
  const _ProfileStat(this.label, this.value, this.onTap);
  final String label;
  final int? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context), count = value;
    final number = count == null
        ? '—'
        : count < 10000
        ? '$count'
        : '${(count / 10000).toStringAsFixed(1)}万';
    return SpringTap(
      key: ValueKey('connections-$label'),
      label: '$label：${count ?? '未公开'}',
      onTap: onTap,
      hint: false,
      radius: 12,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              number,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: mono(
                17,
                color: count == null ? colors.muted : colors.ink,
              ).copyWith(fontWeight: FontWeight.w600),
            ),
            Text(label, style: type(12, color: colors.muted)),
          ],
        ),
      ),
    );
  }
}

class _ArchiveLink extends StatelessWidget {
  const _ArchiveLink({
    required this.value,
    required this.loading,
    required this.onTap,
  });
  final String? value;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final status = value == null ? (loading ? '读取中' : '暂无统计') : '累计 $value';
    return SpringTap(
      key: const ValueKey('listening-archive'),
      label: '听歌档案，$status',
      hint: false,
      onTap: onTap,
      radius: 12,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(CupertinoIcons.headphones, color: colors.muted, size: 19),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '听歌档案',
                    style: type(14, weight: FontWeight.w600, color: colors.ink),
                  ),
                  Text(status, style: mono(12, color: colors.muted)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(CupertinoIcons.chevron_right, color: colors.muted, size: 13),
          ],
        ),
      ),
    );
  }
}
