import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import 'window_chrome.dart' show windowChannel;

const displayChannel = MethodChannel('aonia/display');

/// Frame-rate pacer that caps rendering to a lower target refresh rate (such as
/// the default 60Hz) on higher-refresh displays while passing native max-Hz
/// frames straight through with zero overhead.
class FrameRatePacer {
  int targetHz = 60;
  int displayHz = 60;
  int? _nextFrameUs;

  bool get isCapping =>
      targetHz > 0 && displayHz > 60 && targetHz < displayHz - 1;

  /// Returns microseconds to wait before scheduling the next frame, or `0` to
  /// schedule immediately.
  int delayMicros(int nowUs, int? lastFrameUs) {
    if (!isCapping || lastFrameUs == null) return 0;
    final periodUs = (1000000 / targetHz).round();
    final halfVsyncUs = (500000 / displayHz).round();
    final minGapUs = periodUs - halfVsyncUs;
    if (minGapUs <= 0) return 0;
    final elapsedUs = nowUs - lastFrameUs;
    if (elapsedUs < 0 || elapsedUs >= minGapUs) return 0;
    return minGapUs - elapsedUs;
  }

  bool shouldSkip(Duration rawTimeStamp) {
    if (!isCapping) {
      _nextFrameUs = null;
      return false;
    }
    final nowUs = rawTimeStamp.inMicroseconds;
    final periodUs = (1000000 / targetHz).round();
    final halfVsyncUs = (500000 / displayHz).round();
    final scheduled = _nextFrameUs;
    if (scheduled == null || nowUs - scheduled > periodUs * 2) {
      _nextFrameUs = nowUs + periodUs;
      return false;
    }
    if (nowUs + halfVsyncUs >= scheduled) {
      _nextFrameUs = scheduled + periodUs;
      return false;
    }
    return true;
  }

  void reset() => _nextFrameUs = null;
}

/// Custom binding that paces [scheduleFrame] cleanly instead of aborting
/// in-flight frames inside [handleBeginFrame]/[handleDrawFrame], keeping
/// [SchedulerBinding] and the platform compositor strictly in sync.
class AoniaWidgetsBinding extends WidgetsFlutterBinding {
  static AoniaWidgetsBinding? _instance;
  final Stopwatch _clock = Stopwatch()..start();
  int? _lastFrameUs;
  Timer? _paceTimer;

  static WidgetsBinding ensureInitialized() {
    if (_instance == null) AoniaWidgetsBinding();
    return WidgetsBinding.instance;
  }

  static void flushPacer() => _instance?._flushPacer();

  void _flushPacer() {
    if (_paceTimer == null) return;
    _paceTimer!.cancel();
    _paceTimer = null;
    if (!hasScheduledFrame && framesEnabled) {
      super.scheduleFrame();
    }
  }

  @override
  void initInstances() {
    super.initInstances();
    _instance = this;
  }

  @override
  void scheduleFrame() {
    if (hasScheduledFrame || !framesEnabled) return;
    // On Android, hardware display mode switching (preferredDisplayModeId /
    // preferredRefreshRate) paces Choreographer VSync 1:1; avoid Dart Timer
    // software frame skipping which causes uneven cadence & ghosting on slower panels.
    if (Platform.isAndroid) {
      _paceTimer?.cancel();
      _paceTimer = null;
      super.scheduleFrame();
      return;
    }
    final rawDelayUs = DisplayRefresh.instance.pacer.delayMicros(
      _clock.elapsedMicroseconds,
      _lastFrameUs,
    );
    // Account for OS timer wakeup slack on Windows so the timer lands just
    // before the target DWM vsync instead of overshooting and dropping frames,
    // clamped proportionally so high-refresh caps (e.g. 144->120Hz) stay steady.
    final delayUs = Platform.isWindows
        ? rawDelayUs - math.min<int>(1500, rawDelayUs ~/ 3)
        : rawDelayUs;
    if (delayUs <= 0) {
      _paceTimer?.cancel();
      _paceTimer = null;
      super.scheduleFrame();
      return;
    }
    _paceTimer ??= Timer(Duration(microseconds: delayUs), () {
      _paceTimer = null;
      if (!hasScheduledFrame && framesEnabled) {
        super.scheduleFrame();
      }
    });
  }

  @override
  void handleBeginFrame(Duration? rawTimeStamp) {
    _paceTimer?.cancel();
    _paceTimer = null;
    _lastFrameUs = _clock.elapsedMicroseconds;
    super.handleBeginFrame(rawTimeStamp);
  }
}

class DisplayRefresh extends ChangeNotifier {
  DisplayRefresh._();
  static final DisplayRefresh instance = DisplayRefresh._();

  final pacer = FrameRatePacer();
  int _maxHz = 60;
  int _targetHz = 60;
  List<int>? _hardwareModes;
  bool _listenerAttached = false;

  int get maxHz => _maxHz;
  int get targetHz => _targetHz;
  int get effectiveHz => _targetHz.clamp(60, _maxHz);

  Duration get syncInterval => Duration(
    microseconds: (1000000 / effectiveHz).round().clamp(4000, 16667),
  );

  Duration get ambientInterval => syncInterval;

  List<int> get options => optionsFor(_maxHz, hardwareModes: _hardwareModes);

  static List<int> optionsFor(int maxHz, {List<int>? hardwareModes}) {
    final cap = maxHz < 60 ? 60 : maxHz;
    if (cap <= 60) return const [60];
    if (hardwareModes != null && hardwareModes.isNotEmpty) {
      final valid = hardwareModes
          .where((hz) => hz >= 60 && hz <= cap)
          .toSet()
        ..add(60)
        ..add(cap);
      final sorted = valid.toList()..sort();
      if (sorted.length <= 4) return sorted;
      final picks = <int>[60];
      for (final tier in const [90, 120, 144]) {
        if (sorted.contains(tier) && tier < cap && picks.length < 3) {
          picks.add(tier);
        }
      }
      if (picks.last != cap) picks.add(cap);
      return picks;
    }
    final tiers = <int>[60];
    if (cap > 90 && cap <= 144) tiers.add(90);
    if (cap > 120) tiers.add(120);
    if (cap > 144) tiers.add(144);
    if (tiers.last != cap) tiers.add(cap);
    return tiers;
  }

  static int activeOption(int selectedHz, List<int> options) {
    if (options.isEmpty) return 60;
    var best = options.first;
    for (final hz in options) {
      if (hz <= selectedHz) best = hz;
    }
    return best;
  }

  void attachNativeListener() {
    if (_listenerAttached || !Platform.isWindows) return;
    _listenerAttached = true;
    displayChannel.setMethodCallHandler((call) async {
      if (call.method == 'displayChanged' && call.arguments is num) {
        _applyDetected((call.arguments as num).round());
      }
    });
  }

  void _applyDetected(int detectedMax, {List<int>? modes}) {
    if (detectedMax < 60) return;
    final nextMax = detectedMax.clamp(60, 480);
    final modesChanged = modes?.join(',') != _hardwareModes?.join(',');
    if (nextMax == _maxHz && !modesChanged) return;
    _maxHz = nextMax;
    _hardwareModes = modes;
    pacer
      ..displayHz = _maxHz
      ..targetHz = effectiveHz
      ..reset();
    AoniaWidgetsBinding.flushPacer();
    if (Platform.isAndroid) {
      unawaited(_applyAndroid(effectiveHz));
    }
    notifyListeners();
  }

  Future<void> refreshCapabilities() async {
    attachNativeListener();
    var detectedMax = 0;
    List<int>? modes;

    try {
      final displays = WidgetsBinding.instance.platformDispatcher.displays;
      for (final display in displays) {
        final hz = display.refreshRate.round();
        if (hz > detectedMax) detectedMax = hz;
      }
    } catch (_) {}

    if (Platform.isWindows) {
      try {
        final hz = await windowChannel.invokeMethod<int>('refreshRate');
        if (hz != null && hz > 0) detectedMax = hz;
      } on MissingPluginException {
        try {
          final hz = await displayChannel.invokeMethod<int>('refreshRate');
          if (hz != null && hz > 0) detectedMax = hz;
        } on MissingPluginException {
          // Test or non-native environment; keep existing capability.
        } on PlatformException {
          // Fallback to PlatformDispatcher display refresh rate.
        }
      } on PlatformException {
        // Fallback to PlatformDispatcher display refresh rate.
      }
    } else if (Platform.isAndroid) {
      try {
        final raw = await displayChannel.invokeMethod<Map<Object?, Object?>>(
          'info',
        );
        if (raw != null) {
          final maxVal = raw['maxHz'];
          if (maxVal is int && maxVal > 0) detectedMax = maxVal;
          final rawModes = raw['modes'];
          if (rawModes is List) {
            final parsed = rawModes
                .whereType<num>()
                .map((value) => value.round())
                .where((hz) => hz >= 60)
                .toSet()
                .toList()
              ..sort();
            if (parsed.isNotEmpty) modes = parsed;
          }
        }
      } on MissingPluginException {
        // Test or headless environment.
      } on PlatformException {
        // Fallback to PlatformDispatcher display refresh rate.
      }
    }

    _applyDetected(detectedMax, modes: modes);
  }

  Future<void> apply(int hz) async {
    final next = hz.clamp(60, 480);
    final nextEffective = next.clamp(60, _maxHz);
    final unchanged =
        _targetHz == next &&
        pacer.displayHz == _maxHz &&
        pacer.targetHz == nextEffective;
    _targetHz = next;
    pacer
      ..displayHz = _maxHz
      ..targetHz = effectiveHz
      ..reset();
    AoniaWidgetsBinding.flushPacer();
    if (!unchanged) notifyListeners();
    if (Platform.isAndroid) {
      await _applyAndroid(effectiveHz);
    }
  }

  Future<void> _applyAndroid(int hz) async {
    try {
      await displayChannel.invokeMethod<void>('setRefreshRate', hz);
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  @visibleForTesting
  void debugSetCapabilities({
    required int maxHz,
    List<int>? modes,
    int? targetHz,
  }) {
    _maxHz = maxHz.clamp(60, 480);
    _hardwareModes = modes;
    if (targetHz != null) _targetHz = targetHz.clamp(60, 480);
    pacer
      ..displayHz = _maxHz
      ..targetHz = effectiveHz
      ..reset();
    AoniaWidgetsBinding.flushPacer();
    notifyListeners();
  }
}
