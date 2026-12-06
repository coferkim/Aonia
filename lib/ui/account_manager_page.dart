import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../features/service.dart';
import '../studio/accounts.dart';
import '../studio/controller.dart';
import 'ad_rewards.dart';
import 'design.dart';
import 'feature_account.dart';
import 'feature_layout.dart';
import 'social_profile.dart';
import 'social_widgets.dart';

class AccountManagementPage extends StatefulWidget {
  const AccountManagementPage({super.key, required this.studio});
  final StudioController studio;

  @override
  State<AccountManagementPage> createState() => _AccountManagementPageState();
}

class _AccountManagementPageState extends State<AccountManagementPage> {
  String? _error;
  bool _syncing = true;

  AccountManager get _accounts => widget.studio.accounts;

  @override
  void initState() {
    super.initState();
    unawaited(_sync());
  }

  Future<void> _sync() async {
    try {
      await _accounts.syncCurrent(fetchMembership: true);
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _switchTo(SavedAccount account) async {
    if (_accounts.busy) return;
    setState(() => _error = null);
    try {
      await _accounts.switchTo(account.id);
    } catch (failure) {
      if (mounted) {
        setState(() {
          _error = failure is FeatureFailure
              ? failure.message
              : socialError(failure);
        });
      }
    }
  }

  Future<void> _openAddAccount({String? prompt}) async {
    if (_accounts.busy) return;
    setState(() => _error = null);
    await Navigator.push<void>(
      context,
      featureRoute(
        context,
        AddAccountPage(studio: widget.studio, prompt: prompt),
      ),
    );
    if (mounted) {
      await _accounts.syncCurrent(fetchMembership: true);
    }
  }

  Future<void> _logoutCurrent() async {
    if (_accounts.busy) return;
    if (!await confirmFeature(context, '退出当前账号', submit: '退出登录') || !mounted) {
      return;
    }
    setState(() => _error = null);
    try {
      await _accounts.logoutCurrent();
    } catch (failure) {
      if (mounted) {
        setState(() {
          _error = failure is FeatureFailure
              ? failure.message
              : socialError(failure);
        });
      }
    }
  }

  Future<void> _removeAccount(SavedAccount account) async {
    if (_accounts.busy) return;
    if (!await confirmFeature(
          context,
          '移除已保存账号「${account.name}」',
          submit: '移除',
        ) ||
        !mounted) {
      return;
    }
    setState(() => _error = null);
    try {
      await _accounts.removeSaved(account.id);
    } catch (failure) {
      if (mounted) {
        setState(() {
          _error = failure is FeatureFailure
              ? failure.message
              : socialError(failure);
        });
      }
    }
  }

  Future<void> _handleInlineGuestLogin() async {
    setState(() => _error = null);
    await _accounts.completeAddAccount();
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return ListenableBuilder(
      listenable: _accounts,
      builder: (context, _) {
        final active = _accounts.active;
        final saved = _accounts.saved;
        final loading = _syncing && !_accounts.loaded;
        return FeatureFrame(
          name: '账号管理',
          player: widget.studio,
          maxWidth: 680,
          trailing: active != null || saved.isNotEmpty
              ? ActionPill(
                  '添加账号',
                  key: const ValueKey('add-account-button'),
                  icon: CupertinoIcons.plus,
                  primary: true,
                  onTap: _accounts.busy ? null : () => _openAddAccount(),
                )
              : null,
          child: loading
              ? const Padding(
                  padding: EdgeInsets.fromLTRB(20, 12, 20, 28),
                  child: _AccountManagerSkeleton(),
                )
              : ListView(
                  key: const ValueKey('account-manager-scroll'),
                  padding: EdgeInsets.fromLTRB(
                    20,
                    10,
                    20,
                    detailClearance(widget.studio.current != null),
                  ),
                  children: [
                    if (_error != null) ...[
                      Container(
                        key: const ValueKey('account-manager-error'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: colors.error.withValues(
                            alpha: colors.dark ? .16 : .09,
                          ),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: colors.error.withValues(alpha: .32),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              CupertinoIcons.exclamationmark_circle_fill,
                              size: 18,
                              color: colors.error,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _error!,
                                style: type(
                                  13,
                                  color: colors.error,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (active != null) ...[
                      _ActiveAccountHero(
                        account: active,
                        busy: _accounts.busy,
                        onOpenProfile: () => openSocial(
                          context,
                          FeatureFrame(
                            name: '我的主页',
                            player: widget.studio,
                            child: ProfilePage(
                              studio: widget.studio,
                              showHeading: false,
                            ),
                          ),
                        ),
                        onOpenAdReward: active.isStandard
                            ? () => openSocial(
                                context,
                                AdRewardPage(
                                  studio: widget.studio,
                                  uid: active.id,
                                ),
                              )
                            : null,
                        onLogout: _logoutCurrent,
                      ),
                      const SizedBox(height: 22),
                    ],
                    if (saved.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              active == null ? '快速切换已保存账号' : '已保存账号',
                              style: type(
                                13,
                                color: colors.muted,
                                weight: FontWeight.w600,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: colors.fill,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${saved.length}',
                                style: mono(11, color: colors.muted),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        key: const ValueKey('saved-accounts-card'),
                        decoration: BoxDecoration(
                          color: colors.surface.withValues(
                            alpha: colors.dark ? .76 : .92,
                          ),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: colors.high ? colors.line : colors.rule,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            for (var i = 0; i < saved.length; i++) ...[
                              if (i > 0)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  child: Container(
                                    height: 1,
                                    color: colors.rule,
                                  ),
                                ),
                              _SavedAccountTile(
                                account: saved[i],
                                isActive: saved[i].id == active?.id,
                                switching: _accounts.switchingId == saved[i].id,
                                busy: _accounts.busy,
                                canSwitch: _accounts.canSwitch,
                                onSwitch: () => _switchTo(saved[i]),
                                onRelogin: () => _openAddAccount(
                                  prompt: '重新登录「${saved[i].name}」以恢复快捷切换',
                                ),
                                onRemove: () => _removeAccount(saved[i]),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          '多账号登录凭据均通过系统安全机制加密保存在本机，可随时一键切换。',
                          style: type(12, color: colors.muted),
                        ),
                      ),
                    ],
                    if (active == null) ...[
                      if (saved.isNotEmpty) const SizedBox(height: 24),
                      Center(
                        child: AccountAuthCard(
                          key: const ValueKey('account-manager-guest-auth'),
                          call: widget.studio.backend.runFeature,
                          autoStart: saved.isEmpty,
                          onAccountChanged: () =>
                              unawaited(_handleInlineGuestLogin()),
                        ),
                      ),
                    ],
                  ],
                ),
        );
      },
    );
  }
}

class AddAccountPage extends StatefulWidget {
  const AddAccountPage({super.key, required this.studio, this.prompt});
  final StudioController studio;
  final String? prompt;

  @override
  State<AddAccountPage> createState() => _AddAccountPageState();
}

class _AddAccountPageState extends State<AddAccountPage> {
  AddAccountToken? _token;
  bool _ready = false;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_prepare());
  }

  Future<void> _prepare() async {
    final token = await widget.studio.accounts.beginAddAccount();
    if (!mounted) {
      unawaited(widget.studio.accounts.cancelAddAccount(token));
      return;
    }
    setState(() {
      _token = token;
      _ready = true;
    });
  }

  Future<void> _onSignedIn() async {
    if (_completed) return;
    _completed = true;
    await widget.studio.accounts.completeAddAccount();
    if (mounted &&
        ModalRoute.isCurrentOf(context) == true &&
        Navigator.canPop(context)) {
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    final token = _token;
    if (!_completed && token != null) {
      unawaited(widget.studio.accounts.cancelAddAccount(token));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final hadAccount = _token?.previousActiveId != null;
    return FeatureFrame(
      name: '添加账号',
      player: widget.studio,
      maxWidth: 520,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          child: !_ready
              ? const SkeletonShimmer(
                  child: SkeletonBone(width: 360, height: 340, radius: 28),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.prompt != null || hadAccount) ...[
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: colors.accentWash.withValues(
                              alpha: colors.dark ? .45 : .75,
                            ),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: colors.accent.withValues(alpha: .22),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                CupertinoIcons.person_2_fill,
                                size: 17,
                                color: colors.accent,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  widget.prompt ?? '登录新账号不会清除原有账号，随时可一键切回',
                                  style: type(
                                    13,
                                    color: colors.ink,
                                    weight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    AccountAuthCard(
                      key: const ValueKey('add-account-auth-card'),
                      call: widget.studio.backend.runFeature,
                      autoStart: true,
                      popOnSuccess: false,
                      onAccountChanged: () => unawaited(_onSignedIn()),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class SavedAccountsStrip extends StatefulWidget {
  const SavedAccountsStrip({super.key, required this.studio, this.onSwitched});
  final StudioController studio;
  final VoidCallback? onSwitched;

  @override
  State<SavedAccountsStrip> createState() => _SavedAccountsStripState();
}

class _SavedAccountsStripState extends State<SavedAccountsStrip> {
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(widget.studio.accounts.load());
  }

  Future<void> _switch(SavedAccount account) async {
    setState(() => _error = null);
    try {
      await widget.studio.accounts.switchTo(account.id);
      widget.onSwitched?.call();
    } catch (failure) {
      if (mounted) {
        setState(() {
          _error = failure is FeatureFailure
              ? failure.message
              : socialError(failure);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = widget.studio.accounts;
    return ListenableBuilder(
      listenable: accounts,
      builder: (context, _) {
        final candidates = accounts.saved
            .where((account) => account.hasValidSession())
            .toList(growable: false);
        if (candidates.isEmpty || !accounts.canSwitch) {
          return const SizedBox.shrink();
        }
        final colors = palette(context);
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Container(
              key: const ValueKey('guest-saved-accounts'),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(
                color: colors.surface.withValues(
                  alpha: colors.dark ? .72 : .88,
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: colors.high ? colors.line : colors.rule,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '快捷登录已保存账号',
                    style: type(
                      13,
                      color: colors.muted,
                      weight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (var i = 0; i < candidates.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    Row(
                      children: [
                        SocialImage(candidates[i].avatar, size: 38),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                candidates[i].name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: type(14, weight: FontWeight.w700),
                              ),
                              Text(
                                'ID ${candidates[i].id}',
                                style: mono(11, color: colors.muted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        ActionPill(
                          accounts.switchingId == candidates[i].id
                              ? '切换中…'
                              : '登录',
                          key: ValueKey('quick-switch-${candidates[i].id}'),
                          primary: true,
                          onTap: accounts.busy
                              ? null
                              : () => _switch(candidates[i]),
                        ),
                      ],
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(_error!, style: type(12, color: colors.error)),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ActiveAccountHero extends StatelessWidget {
  const _ActiveAccountHero({
    required this.account,
    required this.busy,
    required this.onOpenProfile,
    required this.onLogout,
    this.onOpenAdReward,
  });

  final SavedAccount account;
  final bool busy;
  final VoidCallback onOpenProfile;
  final VoidCallback? onOpenAdReward;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return Container(
      key: const ValueKey('active-account-hero'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.accent.withValues(alpha: colors.dark ? .18 : .10),
            colors.surface.withValues(alpha: colors.dark ? .82 : .94),
          ],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: colors.accent.withValues(alpha: colors.dark ? .30 : .22),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xff0b0d14)
                .withValues(alpha: colors.dark ? .24 : .06),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  SocialImage(account.avatar, size: 62),
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: colors.accent,
                        shape: BoxShape.circle,
                        border: Border.all(color: colors.surface, width: 2.5),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        CupertinoIcons.checkmark_alt,
                        size: 12,
                        color: colors.paper,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          account.name,
                          style: type(20, weight: FontWeight.w700),
                        ),
                        _BadgePill(
                          '当前使用',
                          foreground: colors.accent,
                          background: colors.accentWash,
                        ),
                        if (account.vipLabel case final String badge)
                          _BadgePill(
                            badge,
                            foreground: account.isStandard
                                ? colors.muted
                                : colors.accent,
                            background: colors.fill,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'ID ${account.id}',
                      style: mono(12, color: colors.muted),
                    ),
                    if (account.signature.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        account.signature,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: type(13, color: colors.muted),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionPill(
                '个人主页',
                key: const ValueKey('account-open-profile'),
                icon: CupertinoIcons.person_crop_circle,
                onTap: busy ? null : onOpenProfile,
              ),
              if (onOpenAdReward != null)
                ActionPill(
                  '看广告领时长',
                  key: const ValueKey('account-open-ad-reward'),
                  icon: CupertinoIcons.play_rectangle_fill,
                  onTap: busy ? null : onOpenAdReward,
                ),
              ActionPill(
                '退出登录',
                key: const ValueKey('account-logout'),
                icon: CupertinoIcons.square_arrow_right,
                onTap: busy ? null : onLogout,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SavedAccountTile extends StatelessWidget {
  const _SavedAccountTile({
    required this.account,
    required this.isActive,
    required this.switching,
    required this.busy,
    required this.canSwitch,
    required this.onSwitch,
    required this.onRelogin,
    required this.onRemove,
  });

  final SavedAccount account;
  final bool isActive;
  final bool switching;
  final bool busy;
  final bool canSwitch;
  final VoidCallback onSwitch;
  final VoidCallback onRelogin;
  final VoidCallback onRemove;

  String _statusSubtitle(bool valid) {
    if (isActive) return 'ID ${account.id} · 当前登录中';
    if (!valid) return 'ID ${account.id} · 登录已过期';
    if (account.lastUsedAt <= 0) return 'ID ${account.id} · 已保存';
    final diff = DateTime.now().difference(
      DateTime.fromMillisecondsSinceEpoch(account.lastUsedAt),
    );
    if (diff.inMinutes < 1) return 'ID ${account.id} · 刚刚使用';
    if (diff.inHours < 1) return 'ID ${account.id} · ${diff.inMinutes} 分钟前';
    if (diff.inDays < 1) return 'ID ${account.id} · ${diff.inHours} 小时前';
    return 'ID ${account.id} · ${diff.inDays} 天前';
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final valid = isActive || account.hasValidSession();
    return Padding(
      key: ValueKey('saved-account-${account.id}'),
      padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 360;
          final leading = Stack(
            clipBehavior: Clip.none,
            children: [
              SocialImage(account.avatar, size: 46),
              if (isActive)
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: colors.accent,
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.surface, width: 2),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      CupertinoIcons.checkmark_alt,
                      size: 10,
                      color: colors.paper,
                    ),
                  ),
                ),
            ],
          );
          final info = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(account.name, style: type(15, weight: FontWeight.w700)),
                  if (account.vipLabel case final String badge)
                    _BadgePill(
                      badge,
                      foreground: account.isStandard
                          ? colors.muted
                          : colors.accent,
                      background: colors.fill,
                    ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                _statusSubtitle(valid),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: type(12, color: valid ? colors.muted : colors.error),
              ),
            ],
          );
          final trailing = isActive
              ? _BadgePill(
                  '使用中',
                  foreground: colors.accent,
                  background: colors.accentWash,
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (valid && canSwitch)
                      ActionPill(
                        switching ? '切换中…' : '切换',
                        key: ValueKey('switch-account-${account.id}'),
                        primary: true,
                        onTap: busy ? null : onSwitch,
                      )
                    else
                      ActionPill(
                        '重新登录',
                        key: ValueKey('relogin-account-${account.id}'),
                        icon: CupertinoIcons.refresh,
                        onTap: busy ? null : onRelogin,
                      ),
                    const SizedBox(width: 6),
                    RoundTool(
                      key: ValueKey('remove-account-${account.id}'),
                      label: '移除账号',
                      icon: CupertinoIcons.xmark,
                      size: 36,
                      iconSize: 15,
                      color: colors.muted,
                      onTap: busy ? null : onRemove,
                    ),
                  ],
                );
          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    leading,
                    const SizedBox(width: 12),
                    Expanded(child: info),
                  ],
                ),
                const SizedBox(height: 10),
                Align(alignment: Alignment.centerRight, child: trailing),
              ],
            );
          }
          return Row(
            children: [
              leading,
              const SizedBox(width: 12),
              Expanded(child: info),
              const SizedBox(width: 10),
              trailing,
            ],
          );
        },
      ),
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill(
    this.text, {
    required this.foreground,
    required this.background,
  });

  final String text;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      text,
      style: type(11, color: foreground, weight: FontWeight.w600),
    ),
  );
}

class _AccountManagerSkeleton extends StatelessWidget {
  const _AccountManagerSkeleton();

  @override
  Widget build(BuildContext context) => const SkeletonShimmer(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SkeletonBone(height: 132, radius: 26),
        SizedBox(height: 22),
        FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: .28,
          child: SkeletonBone(height: 14, radius: 6),
        ),
        SizedBox(height: 10),
        SkeletonBone(height: 76, radius: 24),
        SizedBox(height: 10),
        SkeletonBone(height: 76, radius: 24),
      ],
    ),
  );
}
