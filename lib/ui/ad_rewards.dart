import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../features/ad_rewards.dart';
import '../features/service.dart';
import '../studio/controller.dart';
import 'design.dart';
import 'feature_layout.dart';
import 'security_verify.dart';
import 'social_widgets.dart';

class FreeListenBanner extends StatefulWidget {
  const FreeListenBanner({
    super.key,
    required this.studio,
    required this.uid,
  });
  final StudioController studio;
  final String uid;

  @override
  State<FreeListenBanner> createState() => _FreeListenBannerState();
}

class _FreeListenBannerState extends State<FreeListenBanner> {
  late final _api = AdRewardApi(widget.studio.backend.runFeature);
  late Future<AdListeningStatus?> _status = _loadStatus();

  Future<AdListeningStatus?> _loadStatus() async {
    try {
      return await _api.status();
    } catch (_) {
      return null;
    }
  }

  void _refresh() {
    if (!mounted) return;
    setState(() {
      _status = _loadStatus();
    });
  }

  Future<void> _open() async {
    await openSocial(
      context,
      AdRewardPage(
        studio: widget.studio,
        uid: widget.uid,
        onClaimed: _refresh,
      ),
    );
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return FutureBuilder<AdListeningStatus?>(
      future: _status,
      builder: (context, snapshot) {
        final info = snapshot.data;
        final loading = snapshot.connectionState == ConnectionState.waiting;
        return Container(
          key: const ValueKey('free-listen-banner'),
          padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
          decoration: BoxDecoration(
            color: colors.surface.withValues(alpha: colors.dark ? .70 : .86),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: colors.accent.withValues(alpha: colors.dark ? .26 : .18),
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 380;
              final leading = Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.accentWash,
                  borderRadius: BorderRadius.circular(13),
                ),
                alignment: Alignment.center,
                child: Icon(
                  CupertinoIcons.play_rectangle_fill,
                  size: 20,
                  color: colors.accent,
                ),
              );
              final copy = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '免费听歌时长',
                        style: type(15, weight: FontWeight.w700),
                      ),
                      if (loading)
                        const SkeletonShimmer(
                          child: SkeletonBone(
                            width: 64,
                            height: 16,
                            radius: 8,
                          ),
                        )
                      else if (info != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.accentWash,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            info.remainingLabel,
                            style: type(
                              11,
                              color: colors.accent,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    info?.summary ??
                        '普通用户观看广告可领取 ${info?.rewardStep.inMinutes ?? 30} 分钟免费听歌',
                    maxLines: narrow ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: type(12, color: colors.muted),
                  ),
                ],
              );
              final button = ActionPill(
                '看广告领时长',
                key: const ValueKey('open-ad-reward'),
                primary: true,
                onTap: _open,
              );
              if (narrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        leading,
                        const SizedBox(width: 12),
                        Expanded(child: copy),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Align(alignment: Alignment.centerRight, child: button),
                  ],
                );
              }
              return Row(
                children: [
                  leading,
                  const SizedBox(width: 12),
                  Expanded(child: copy),
                  const SizedBox(width: 10),
                  button,
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class AdRewardPage extends StatefulWidget {
  const AdRewardPage({
    super.key,
    required this.studio,
    required this.uid,
    this.onClaimed,
  });
  final StudioController studio;
  final String uid;
  final VoidCallback? onClaimed;

  @override
  State<AdRewardPage> createState() => _AdRewardPageState();
}

class _AdRewardPageState extends State<AdRewardPage> {
  late final _api = AdRewardApi(widget.studio.backend.runFeature);
  AdListeningStatus? _status;
  AdOffer? _offer;
  String? _error, _claimedMessage;
  bool _loadingStatus = true, _loadingAd = true, _claiming = false;
  int _secondsLeft = 0;
  int? _exposureTime;
  Timer? _countdown;

  @override
  void initState() {
    super.initState();
    unawaited(_startSession());
  }

  Future<void> _startSession() async {
    await _loadStatus(initial: true);
    if (mounted) await _loadAd(initial: true);
  }

  Future<void> _loadStatus({bool initial = false}) async {
    if (!initial && mounted) setState(() => _loadingStatus = true);
    try {
      final info = await _api.status();
      if (mounted) setState(() => _status = info);
    } catch (_) {
      // Keep status optional so ad fetching still works if rights status fails.
    } finally {
      if (mounted) setState(() => _loadingStatus = false);
    }
  }

  Future<void> _loadAd({bool initial = false, bool allowVerify = true}) async {
    _countdown?.cancel();
    if (!initial && mounted) {
      setState(() {
        _loadingAd = true;
        _error = null;
        _claimedMessage = null;
        _offer = null;
        _exposureTime = null;
        _secondsLeft = 0;
      });
    }
    try {
      final ad = await _api.fetchAd(status: _status);
      if (!mounted) return;
      final startedAt = DateTime.now().millisecondsSinceEpoch;
      setState(() {
        _offer = ad;
        _exposureTime = startedAt;
        _secondsLeft = ad.viewSeconds;
      });
      _countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || _secondsLeft <= 1) {
          timer.cancel();
          if (mounted) setState(() => _secondsLeft = 0);
        } else {
          setState(() => _secondsLeft--);
        }
      });
    } on AdSecurityChallengeFailure catch (failure) {
      if (allowVerify && mounted) {
        setState(() => _loadingAd = false);
        final verified = await presentSecurityVerification(
          context,
          widget.studio,
          failure.challenge,
        );
        if (verified && mounted) {
          await _loadAd(allowVerify: false);
          return;
        }
      }
      if (mounted) {
        setState(() => _error = failure.message);
      }
    } catch (failure) {
      if (mounted) {
        setState(() {
          _error = failure is FeatureFailure
              ? failure.message
              : socialError(failure);
        });
      }
    } finally {
      if (mounted) setState(() => _loadingAd = false);
    }
  }

  Future<void> _claim({bool allowVerify = true}) async {
    final offer = _offer;
    final exposure = _exposureTime;
    if (offer == null || exposure == null || _claiming || _secondsLeft > 0) {
      return;
    }
    setState(() {
      _claiming = true;
      _error = null;
    });
    try {
      final message = await _api.claim(
        offer,
        uid: widget.uid,
        exposureTime: exposure,
      );
      if (!mounted) return;
      setState(() => _claimedMessage = message);
      widget.studio.notifyUser(message);
      widget.onClaimed?.call();
      await _loadStatus();
    } on AdSecurityChallengeFailure catch (failure) {
      if (allowVerify && mounted) {
        setState(() => _claiming = false);
        final verified = await presentSecurityVerification(
          context,
          widget.studio,
          failure.challenge,
        );
        if (verified && mounted) {
          await _claim(allowVerify: false);
          return;
        }
      }
      if (mounted) {
        setState(() => _error = failure.message);
      }
    } catch (failure) {
      if (mounted) {
        setState(() {
          _error = failure is FeatureFailure
              ? failure.message
              : socialError(failure);
        });
      }
    } finally {
      if (mounted) setState(() => _claiming = false);
    }
  }

  @override
  void dispose() {
    _countdown?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final offer = _offer;
    final total = offer?.viewSeconds ?? 15;
    final progress = offer == null
        ? 0.0
        : ((total - _secondsLeft) / total).clamp(0.0, 1.0);
    return FeatureFrame(
      name: '看广告领听歌时长',
      player: widget.studio,
      maxWidth: 680,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          10,
          20,
          detailClearance(widget.studio.current != null),
        ),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colors.surface.withValues(alpha: colors.dark ? .72 : .88),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: colors.high ? colors.line : colors.rule),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    CupertinoIcons.clock_fill,
                    color: colors.accent,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('当前免费听歌权益', style: type(13, color: colors.muted)),
                      const SizedBox(height: 4),
                      if (_loadingStatus && _status == null)
                        const SkeletonShimmer(
                          child: SkeletonBone(width: 110, height: 18, radius: 6),
                        )
                      else
                        Wrap(
                          spacing: 10,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              _status?.remainingLabel ?? '普通用户免费听歌',
                              key: const ValueKey('ad-remaining-label'),
                              style: type(18, weight: FontWeight.w700),
                            ),
                            if (_status?.upperLimit == true)
                              Text(
                                '今日已达上限',
                                style: type(12, color: colors.muted),
                              )
                            else if (_status?.remainingCount case final int left)
                              Text(
                                '今日还可领 $left 次',
                                style: type(12, color: colors.muted),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: colors.surface.withValues(alpha: colors.dark ? .76 : .92),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: colors.high ? colors.line : colors.rule),
            ),
            child: softSwap(
              context,
              child: _loadingAd
                  ? const SkeletonShimmer(
                      key: ValueKey('ad-loading'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SkeletonBone(height: 210, radius: 18),
                          SizedBox(height: 14),
                          FractionallySizedBox(
                            widthFactor: .58,
                            child: SkeletonBone(height: 18, radius: 7),
                          ),
                          SizedBox(height: 8),
                          FractionallySizedBox(
                            widthFactor: .82,
                            child: SkeletonBone(
                              height: 13,
                              radius: 6,
                              opacity: .72,
                            ),
                          ),
                        ],
                      ),
                    )
                  : _claimedMessage != null
                  ? Column(
                      key: const ValueKey('ad-claimed'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(height: 12),
                        Icon(
                          CupertinoIcons.checkmark_seal_fill,
                          size: 56,
                          color: colors.accent,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _claimedMessage!,
                          textAlign: TextAlign.center,
                          style: type(18, weight: FontWeight.w700),
                        ),
                        const SizedBox(height: 18),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            ActionPill(
                              '再看一条',
                              key: const ValueKey('next-ad-reward'),
                              icon: CupertinoIcons.refresh,
                              onTap: _loadAd,
                            ),
                            ActionPill(
                              '完成',
                              primary: true,
                              onTap: () => Navigator.maybePop(context),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                      ],
                    )
                  : offer == null
                  ? SocialNotice(
                      _error ?? '当前暂无可观看的激励广告',
                      key: const ValueKey('ad-empty'),
                      icon: CupertinoIcons.play_rectangle,
                      label: '重新获取',
                      onAction: _loadAd,
                    )
                  : Column(
                      key: ValueKey('ad-offer-${offer.reqUid}'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (offer.imageUrl case final String url) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: AspectRatio(
                              aspectRatio: 16 / 9,
                              child: Image.network(
                                url,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  color: colors.fill,
                                  alignment: Alignment.center,
                                  child: Icon(
                                    CupertinoIcons.play_rectangle,
                                    size: 42,
                                    color: colors.muted,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colors.fill,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '广告',
                                style: type(
                                  11,
                                  color: colors.muted,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                offer.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: type(17, weight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          offer.subtitle,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: type(14, color: colors.muted),
                        ),
                        const SizedBox(height: 16),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: SizedBox(
                            height: 6,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                ColoredBox(color: colors.fill),
                                FractionallySizedBox(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: progress,
                                  child: ColoredBox(color: colors.accent),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              _secondsLeft > 0
                                  ? '观看广告中 · 还剩 ${_secondsLeft}s'
                                  : '已满足观看时长，可立即领取',
                              key: const ValueKey('ad-countdown-text'),
                              style: type(
                                13,
                                color: _secondsLeft > 0
                                    ? colors.muted
                                    : colors.accent,
                                weight: FontWeight.w600,
                              ),
                            ),
                            ActionPill(
                              _claiming
                                  ? '领取中…'
                                  : _secondsLeft > 0
                                  ? '${_secondsLeft}s 后可领'
                                  : '领取听歌时长',
                              key: const ValueKey('claim-ad-reward'),
                              primary: true,
                              onTap: _claiming || _secondsLeft > 0
                                  ? null
                                  : _claim,
                            ),
                          ],
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            _error!,
                            style: type(13, color: colors.error),
                          ),
                        ],
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
