import 'dart:async';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import 'window_chrome.dart' show windowChannel;

const displayChannel = MethodChannel('aonia/display');

/// Phase-accumulating frame pacer that enforces a lower refresh rate cap
/// (such as the default 60Hz) on higher-refresh displays without adding idle
/// input latency.
class FrameRatePacer {
  int targetHz = 60;
  int displayHz = 60;
  int? _nextFrameUs;

  bool shouldSkip(Duration rawTimeStamp) {
    if (targetHz <= 0 || displayHz <= 60 || targetHz >= displayHz - 1) {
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

class AoniaWidgetsBinding extends WidgetsFlutterBinding {
  static AoniaWidgetsBinding? _instance;
  bool _skipped = false;

  static WidgetsBinding ensureInitialized() {
    if (_instance == null) AoniaWidgetsBinding();
    return WidgetsBinding.instance;
  }

  @override
  void initInstances() {
    super.initInstances();
    _instance = this;
  }

  @override
  void handleBeginFrame(Duration? rawTimeStamp) {
    if (rawTimeStamp != null &&
        DisplayRefresh.instance.pacer.shouldSkip(rawTimeStamp)) {
      _skipped = true;
      platformDispatcher.scheduleFrame();
      return;
    }
    _skipped = false;
    super.handleBeginFrame(rawTimeStamp);
  }

  @override
  void handleDrawFrame() {
    if (_skipped) {
      _skipped = false;
      return;
    }
    super.handleDrawFrame();
  }
}

class DisplayRefresh extends ChangeNotifier {
  DisplayRefresh._();
  static final DisplayRefresh instance = DisplayRefresh._();

  final pacer = FrameRatePacer();
  int _maxHz = 60;
  int _targetHz = 60;
  List<int>? _hardwareModes;

  int get maxHz => _maxHz;
  int get targetHz => _targetHz;
  int get effectiveHz => _targetHz.clamp(60, _maxHz);

  /// Ambient wave refresh interval: 16ms at default 60Hz, scaling smoothly up
  /// with higher refresh rates.
  Duration get ambientInterval =>
      Duration(microseconds: (1000000 / effectiveHz).round().clamp(4000, 16000));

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

  Future<void> refreshCapabilities() async {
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
        // Test or non-native environment; keep existing capability.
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

    if (detectedMax < 60) return;
    final nextMax = detectedMax.clamp(60, 480);
    final modesChanged =
        modes?.join(',') != _hardwareModes?.join(',');
    if (nextMax == _maxHz && !modesChanged) return;
    _maxHz = nextMax;
    _hardwareModes = modes;
    pacer
      ..displayHz = _maxHz
      ..targetHz = effectiveHz
      ..reset();
    if (Platform.isAndroid) {
      unawaited(_applyAndroid(effectiveHz));
    }
    notifyListeners();
  }

  Future<void> apply(int hz) async {
    final next = hz.clamp(60, 480);
    _targetHz = next;
    pacer
      ..displayHz = _maxHz
      ..targetHz = effectiveHz
      ..reset();
    notifyListeners();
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
    notifyListeners();
  }
}
