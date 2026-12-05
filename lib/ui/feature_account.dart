import 'dart:async';
import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../api/netease.dart';
import '../features/service.dart';
import 'design.dart';
import 'feature_layout.dart';

class QrAccountPage extends StatelessWidget {
  const QrAccountPage({
    super.key,
    required this.call,
    this.onAccountChanged,
    this.signedIn = false,
    this.autoStart = true,
  });
  final FeatureCall call;
  final VoidCallback? onAccountChanged;
  final bool signedIn;
  final bool autoStart;

  @override
  Widget build(BuildContext context) => FeatureFrame(
    name: signedIn ? '账号' : '登录网易云',
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        child: AccountAuthCard(
          call: call,
          signedIn: signedIn,
          autoStart: autoStart,
          popOnSuccess: true,
          onAccountChanged: onAccountChanged,
        ),
      ),
    ),
  );
}

class AccountAuthCard extends StatefulWidget {
  const AccountAuthCard({
    super.key,
    required this.call,
    this.onAccountChanged,
    this.signedIn = false,
    this.autoStart = true,
    this.popOnSuccess = false,
  });
  final FeatureCall call;
  final VoidCallback? onAccountChanged;
  final bool signedIn;
  final bool autoStart;
  final bool popOnSuccess;

  @override
  State<AccountAuthCard> createState() => _AccountAuthCardState();
}

class _AccountAuthCardState extends State<AccountAuthCard>
    with WidgetsBindingObserver {
  late final flow = AccountFlow(widget.call);
  final _country = TextEditingController(text: '86');
  final _phone = TextEditingController();
  final _code = TextEditingController();
  Timer? _pollTimer, _cooldownTimer;
  String? _keyValue, _qrError, _smsError, _smsNotice;
  Uint8List? _image;
  QrPhase? _phase;
  int _mode = 0; // 0: QR, 1: SMS
  int _cooldown = 0;
  bool _qrBusy = false, _smsBusy = false, _sendingSms = false, _active = true;

  @override
  void initState() {
    super.initState();
    if (widget.signedIn) {
      _phase = QrPhase.authorized;
    } else if (widget.autoStart) {
      unawaited(startQr());
    }
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (_active) {
      _schedulePoll();
    } else {
      _pollTimer?.cancel();
    }
  }

  void _schedulePoll() {
    _pollTimer?.cancel();
    if (mounted &&
        _active &&
        _mode == 0 &&
        !_qrBusy &&
        _keyValue != null &&
        (_phase == QrPhase.waiting || _phase == QrPhase.scanned) &&
        _qrError == null) {
      _pollTimer = Timer(const Duration(seconds: 3), checkQr);
    }
  }

  void _completeLogin() {
    _pollTimer?.cancel();
    widget.onAccountChanged?.call();
    if (widget.popOnSuccess &&
        mounted &&
        ModalRoute.isCurrentOf(context) == true &&
        Navigator.canPop(context)) {
      Navigator.pop(context);
    }
  }

  Future<void> _runQr(Future<void> Function() action) async {
    if (_qrBusy) return;
    _pollTimer?.cancel();
    setState(() {
      _qrBusy = true;
      _qrError = null;
    });
    try {
      await action();
    } catch (failure) {
      if (mounted) {
        _qrError = failure is FeatureFailure ? failure.message : '登录服务暂不可用';
      }
    } finally {
      if (mounted) {
        setState(() => _qrBusy = false);
        _schedulePoll();
      }
    }
  }

  Future<void> startQr() => _runQr(() async {
    _image = null;
    _keyValue = null;
    _phase = null;
    final code = await flow.start();
    if (!mounted) return;
    _keyValue = code.key;
    _image = code.image;
    _phase = QrPhase.waiting;
  });

  Future<void> checkQr() => _runQr(() async {
    final key = _keyValue;
    if (key == null) return;
    final value = await flow.check(key);
    if (!mounted) return;
    _phase = value;
    if (value == QrPhase.expired || value == QrPhase.authorized) _image = null;
    if (value == QrPhase.authorized) _completeLogin();
  });

  Future<void> _sendSms() async {
    if (_sendingSms || _smsBusy || _cooldown > 0) return;
    setState(() {
      _sendingSms = true;
      _smsError = null;
      _smsNotice = null;
    });
    try {
      await flow.sendCaptcha(_phone.text, countryCode: _country.text);
      if (!mounted) return;
      _cooldownTimer?.cancel();
      setState(() {
        _cooldown = 60;
        _smsNotice = '验证码已发送，请查收短信';
      });
      _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (clock) {
        if (!mounted || _cooldown <= 1) {
          clock.cancel();
          if (mounted) setState(() => _cooldown = 0);
        } else {
          setState(() => _cooldown--);
        }
      });
    } catch (failure) {
      if (mounted) {
        setState(() {
          _smsError = failure is FeatureFailure ? failure.message : '验证码发送失败';
        });
      }
    } finally {
      if (mounted) setState(() => _sendingSms = false);
    }
  }

  Future<void> _submitSms() async {
    if (_smsBusy) return;
    setState(() {
      _smsBusy = true;
      _smsError = null;
    });
    try {
      await flow.loginWithCaptcha(
        _phone.text,
        _code.text,
        countryCode: _country.text,
      );
      if (!mounted) return;
      setState(() => _phase = QrPhase.authorized);
      _completeLogin();
    } catch (failure) {
      if (mounted) {
        setState(() {
          _smsError = failure is FeatureFailure ? failure.message : '短信登录失败';
        });
      }
    } finally {
      if (mounted) setState(() => _smsBusy = false);
    }
  }

  Future<void> _logout() async {
    if (!await confirmFeature(context, '退出登录') || !mounted) return;
    await _runQr(() async {
      FeatureReply(await widget.call(NeteaseEndpoint.logout, {}))
          .requireSuccess();
      widget.onAccountChanged?.call();
      if (mounted) {
        _phase = null;
        _keyValue = null;
        _image = null;
      }
    });
  }

  void _switchMode(int next) {
    if (_mode == next) return;
    setState(() => _mode = next);
    if (next == 0) {
      if (_image == null && _phase != QrPhase.authorized && !_qrBusy) {
        unawaited(startQr());
      } else {
        _schedulePoll();
      }
    } else {
      _pollTimer?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    _cooldownTimer?.cancel();
    _country.dispose();
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  Widget _qrBody(StudioPalette colors) {
    final expired = _phase == QrPhase.expired;
    final loading = _qrBusy && _image == null;
    return Column(
      key: const ValueKey('auth-qr-tab'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 214,
          height: 214,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _image != null
                ? white
                : colors.fill.withValues(alpha: colors.dark ? .55 : .78),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: colors.line.withValues(alpha: .52)),
            boxShadow: _image != null
                ? [
                    BoxShadow(
                      color: const Color(0xff0b0d14).withValues(
                        alpha: colors.dark ? .30 : .08,
                      ),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: softSwap(
              context,
              child: loading
                  ? const SkeletonShimmer(
                      key: ValueKey('qr-loading'),
                      child: SkeletonBone(width: 186, height: 186, radius: 14),
                    )
                  : _image != null
                  ? Image.memory(
                      _image!,
                      key: const ValueKey('account-qr'),
                      width: 190,
                      height: 190,
                      filterQuality: FilterQuality.none,
                      semanticLabel: '网易云登录二维码',
                    )
                  : Column(
                      key: ValueKey(expired ? 'qr-expired' : 'qr-idle'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          expired
                              ? CupertinoIcons.arrow_clockwise_circle
                              : CupertinoIcons.qrcode,
                          size: 56,
                          color: colors.accent,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          expired ? '请重新获取登录码' : '扫码登录网易云',
                          style: type(13, color: colors.muted),
                        ),
                      ],
                    ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        softSwap(
          context,
          child: Text(
            _qrError ??
                (_image != null
                    ? (_phase == QrPhase.scanned
                          ? '请在网易云手机端确认'
                          : '使用网易云音乐 App 扫码登录')
                    : _phase?.label ?? '网易云账号'),
            key: ValueKey(_qrError ?? _phase?.label ?? _image != null),
            textAlign: TextAlign.center,
            style: type(
              15,
              color: _qrError != null ? colors.error : colors.ink,
              weight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            if (_image == null)
              ActionPill(
                expired ? '重新生成' : '获取登录码',
                primary: true,
                key: const ValueKey('qr-start'),
                onTap: _qrBusy ? null : startQr,
              )
            else ...[
              ActionPill(
                '检查状态',
                key: const ValueKey('qr-check'),
                onTap: _qrBusy ? null : checkQr,
              ),
              ActionPill(
                '刷新二维码',
                key: const ValueKey('qr-start'),
                icon: CupertinoIcons.refresh,
                onTap: _qrBusy ? null : startQr,
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _smsBody(StudioPalette colors) => Column(
    key: const ValueKey('auth-sms-tab'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Row(
        children: [
          SizedBox(
            width: 82,
            child: GlassInput(
              key: const ValueKey('sms-country'),
              controller: _country,
              enabled: !_smsBusy && !_sendingSms,
              placeholder: '86',
              prefix: Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Text('+', style: mono(15, color: colors.muted)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
              decoration: fieldDecoration(context),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: GlassInput(
              key: const ValueKey('sms-phone'),
              controller: _phone,
              enabled: !_smsBusy,
              placeholder: '请输入手机号',
              textInputAction: TextInputAction.next,
              decoration: fieldDecoration(context),
              onChanged: (_) {
                if (_smsError != null) setState(() => _smsError = null);
              },
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: GlassInput(
              key: const ValueKey('sms-code'),
              controller: _code,
              enabled: !_smsBusy,
              placeholder: '短信验证码',
              textInputAction: TextInputAction.done,
              decoration: fieldDecoration(context),
              onChanged: (_) {
                if (_smsError != null) setState(() => _smsError = null);
              },
              onSubmitted: (_) => _submitSms(),
            ),
          ),
          const SizedBox(width: 8),
          ActionPill(
            _cooldown > 0
                ? '${_cooldown}s'
                : _sendingSms
                ? '发送中'
                : '获取验证码',
            key: const ValueKey('sms-send'),
            onTap: _sendingSms || _smsBusy || _cooldown > 0 ? null : _sendSms,
          ),
        ],
      ),
      if (_smsError != null) ...[
        const SizedBox(height: 10),
        Text(
          _smsError!,
          style: type(13, color: colors.error),
          textAlign: TextAlign.center,
        ),
      ] else if (_smsNotice != null) ...[
        const SizedBox(height: 10),
        Text(
          _smsNotice!,
          style: type(13, color: colors.accent),
          textAlign: TextAlign.center,
        ),
      ],
      const SizedBox(height: 16),
      ActionPill(
        _smsBusy ? '登录中…' : '登录',
        key: const ValueKey('sms-submit'),
        primary: true,
        onTap: _smsBusy ? null : _submitSms,
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final authorized = _phase == QrPhase.authorized;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Container(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 22),
        decoration: BoxDecoration(
          color: colors.surface.withValues(alpha: colors.dark ? .72 : .88),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: colors.high ? colors.line : colors.rule),
          boxShadow: [
            BoxShadow(
              color: const Color(0xff0b0d14).withValues(
                alpha: colors.dark ? .26 : .07,
              ),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: authorized
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    CupertinoIcons.checkmark_seal_fill,
                    size: 64,
                    color: colors.accent,
                  ),
                  const SizedBox(height: 14),
                  Text('已登录网易云账号', style: type(19, weight: FontWeight.w700)),
                  const SizedBox(height: 18),
                  ActionPill('退出登录', onTap: _qrBusy ? null : _logout),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ModeSelector(
                    const ['扫码登录', '短信登录'],
                    _mode,
                    _switchMode,
                  ),
                  const SizedBox(height: 20),
                  softSwap(
                    context,
                    child: _mode == 0 ? _qrBody(colors) : _smsBody(colors),
                  ),
                ],
              ),
      ),
    );
  }
}
