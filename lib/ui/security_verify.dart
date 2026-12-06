import 'dart:async';
import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../api/netease.dart';
import '../features/ad_rewards.dart';
import '../studio/backend.dart';
import '../studio/controller.dart';
import 'design.dart';
import 'liquid_surface.dart';
import 'water_scene.dart';

const securityVerifyChannel = MethodChannel('aonia/security-verify');

Map<String, String> _extractCookies(StudioController studio) {
  final backend = studio.backend;
  if (backend is! AccountSwitching) return const {};
  final snapshot = (backend as AccountSwitching).captureSession();
  final out = <String, String>{};
  for (final entry in snapshot.entries) {
    final value = entry.value;
    if (value is Map && value['value'] is String) {
      final cookie = value['value'] as String;
      if (cookie.isNotEmpty) out[entry.key] = cookie;
    }
  }
  return out;
}

/// Opens a visible interactive security / graphical captcha verification flow
/// so the user can complete NetEase's verification challenge themselves.
/// Returns `true` if the user completed verification and the caller should retry.
Future<bool> presentSecurityVerification(
  BuildContext context,
  StudioController studio,
  AdSecurityChallenge challenge,
) async {
  final sourceScene = SceneScope.maybeOf(context);
  final result = await Navigator.of(context).push<bool>(
    RawDialogRoute<bool>(
      barrierLabel: '关闭安全验证',
      barrierColor: const Color(0x4a0c121b),
      transitionDuration: motionTime(context, 220),
      transitionBuilder: (_, animation, _, child) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(
            begin: .96,
            end: 1.0,
          ).animate(animation.drive(CurveTween(curve: cleanEase))),
          child: child,
        ),
      ),
      pageBuilder: (dialog, _, _) => SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: LiquidSurface(
                radius: 28,
                scene: sourceScene,
                diffusion: 26,
                density: palette(dialog).dark ? .64 : .72,
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: _SecurityVerifyDialog(
                    studio: studio,
                    challenge: challenge,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return result == true;
}

class _SecurityVerifyDialog extends StatefulWidget {
  const _SecurityVerifyDialog({
    required this.studio,
    required this.challenge,
  });

  final StudioController studio;
  final AdSecurityChallenge challenge;

  @override
  State<_SecurityVerifyDialog> createState() => _SecurityVerifyDialogState();
}

class _SecurityVerifyDialogState extends State<_SecurityVerifyDialog> {
  String? _verifyUrl;
  Uint8List? _qrBytes;
  String? _statusText;
  bool _preparing = true;
  bool _launching = false;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    unawaited(_prepare());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _prepare() async {
    String? url = widget.challenge.verifyUrl;
    String? qrCode;
    Uint8List? qrBytes;

    if (widget.challenge.canRequestQr) {
      try {
        final reply = await widget.studio.backend.runFeature(
          NeteaseEndpoint.verifyGetQr,
          {
            'vid': widget.challenge.verifyId,
            'type': widget.challenge.verifyType,
            'token': widget.challenge.verifyToken,
            if (widget.challenge.eventId != null)
              'evid': widget.challenge.eventId,
            if (widget.challenge.sign != null) 'sign': widget.challenge.sign,
          },
        );
        final body = reply['body'];
        final data = body is Map ? body['data'] : null;
        if (data is Map) {
          if (data['qrurl'] is String && (data['qrurl'] as String).isNotEmpty) {
            url ??= data['qrurl'] as String;
          }
          if (data['qrCode'] is String &&
              (data['qrCode'] as String).isNotEmpty) {
            qrCode = data['qrCode'] as String;
          }
          if (data['qrimg'] is String) {
            final img = data['qrimg'] as String;
            final comma = img.indexOf(',');
            if (comma >= 0) {
              try {
                qrBytes = base64Decode(img.substring(comma + 1));
              } catch (_) {}
            }
          }
        }
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _verifyUrl = url;
      _qrBytes = qrBytes;
      _preparing = false;
    });

    if (qrCode != null && qrCode.isNotEmpty) {
      _pollTimer = Timer.periodic(
        const Duration(seconds: 2),
        (_) => unawaited(_pollQrStatus(qrCode!)),
      );
    }

    if (url != null && url.isNotEmpty) {
      unawaited(_openInteractiveWebView(url));
    }
  }

  Future<void> _pollQrStatus(String qrCode) async {
    try {
      final reply = await widget.studio.backend.runFeature(
        NeteaseEndpoint.verifyQrcodestatus,
        {'qr': qrCode},
      );
      final body = reply['body'];
      final data = body is Map ? body['data'] : null;
      final status = data is Map ? data['qrCodeStatus'] : null;
      final verified =
          status == 3 ||
          status == '3' ||
          (data is Map && data['verifySuccess'] == true);
      if (verified && mounted) {
        _pollTimer?.cancel();
        securityVerifyChannel.invokeMethod<void>('close').ignore();
        Navigator.of(context).pop(true);
      }
    } catch (_) {}
  }

  Future<void> _openInteractiveWebView(String url) async {
    if (_launching) return;
    setState(() {
      _launching = true;
      _statusText = '请在弹出的验证窗口中完成图形验证码';
    });
    try {
      final done = await securityVerifyChannel.invokeMethod<bool>('open', {
        'url': url,
        'title': '网易云安全验证',
        'cookies': _extractCookies(widget.studio),
      });
      if (!mounted) return;
      if (done == true) {
        Navigator.of(context).pop(true);
        return;
      }
    } on MissingPluginException {
      if (mounted) {
        setState(() {
          _statusText = _qrBytes != null
              ? '当前平台不支持内嵌验证窗口，请使用网易云音乐扫码完成验证'
              : '当前平台暂不支持内嵌验证窗口，请稍后重试';
        });
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() => _statusText = error.message ?? '无法打开安全验证窗口');
      }
    } finally {
      if (mounted) setState(() => _launching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(CupertinoIcons.shield_lefthalf_fill, color: colors.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '网易云安全验证',
                style: type(19, weight: FontWeight.w700),
              ),
            ),
            RoundTool(
              label: '关闭',
              icon: CupertinoIcons.xmark,
              size: 36,
              onTap: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          widget.challenge.message,
          style: type(14, color: colors.muted),
        ),
        if (_statusText != null) ...[
          const SizedBox(height: 8),
          Text(
            _statusText!,
            style: type(13, color: colors.accent, weight: FontWeight.w600),
          ),
        ],
        const SizedBox(height: 16),
        if (_preparing)
          const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: CupertinoActivityIndicator(),
            ),
          )
        else if (_qrBytes != null) ...[
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Container(
                color: white,
                padding: const EdgeInsets.all(10),
                child: Image.memory(_qrBytes!, width: 176, height: 176),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '可在验证窗口完成图形验证，或使用手机网易云音乐扫码验证',
            textAlign: TextAlign.center,
            style: type(12, color: colors.muted),
          ),
          const SizedBox(height: 16),
        ],
        Wrap(
          spacing: 10,
          runSpacing: 8,
          alignment: WrapAlignment.end,
          children: [
            if (_verifyUrl != null && _verifyUrl!.isNotEmpty)
              ActionPill(
                '打开验证窗口',
                key: const ValueKey('open-security-webview'),
                icon: CupertinoIcons.shield,
                onTap: _launching
                    ? null
                    : () => _openInteractiveWebView(_verifyUrl!),
              ),
            ActionPill(
              '我已完成验证',
              key: const ValueKey('confirm-security-verified'),
              primary: true,
              onTap: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      ],
    );
  }
}
