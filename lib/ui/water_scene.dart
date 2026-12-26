import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'refresh_rate.dart';

class WaterSceneLink extends ChangeNotifier {
  WaterSceneLink() : this._(Platform.isAndroid);

  @visibleForTesting
  WaterSceneLink.withAsyncSnapshots() : this._(true);

  WaterSceneLink._(this._asyncSnapshots) {
    if (_asyncSnapshots) {
      _lifecycle = AppLifecycleListener(
        onStateChange: (state) {
          _surfaceEpoch++;
          if (state == AppLifecycleState.resumed && _source != null) {
            notifyChanged();
            WidgetsBinding.instance.ensureVisualUpdate();
          }
        },
      );
    }
  }

  int get _syncIntervalUs =>
      DisplayRefresh.instance.syncInterval.inMicroseconds;

  final bool _asyncSnapshots;
  final _pending = <GlobalKey>{};
  final _clock = Stopwatch()..start();
  final _lastSampleUs = <GlobalKey, int>{};
  final _cooldownTimers = <GlobalKey, Timer>{};
  AppLifecycleListener? _lifecycle;
  _SceneBoundary? _source;
  bool _sampling = false, _disposed = false;
  int _surfaceEpoch = 0;

  void notifyChanged() => notifyListeners();

  bool get _canSample =>
      !_disposed &&
      (!_asyncSnapshots ||
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed);

  void captureSoon({
    required GlobalKey target,
    required double padding,
    required double Function(Size) ratio,
    required bool Function() isCurrent,
    required ValueNotifier<ui.Image?> pixels,
  }) {
    if (!_canSample || _pending.contains(target)) return;
    if (!_asyncSnapshots && pixels.value != null) {
      final lastUs = _lastSampleUs[target];
      if (lastUs != null) {
        final elapsedUs = _clock.elapsedMicroseconds - lastUs;
        final minIntervalUs = _syncIntervalUs;
        if (elapsedUs < minIntervalUs) {
          _cooldownTimers[target]?.cancel();
          _cooldownTimers[target] = Timer(
            Duration(microseconds: minIntervalUs - elapsedUs),
            () {
              _cooldownTimers.remove(target);
              if (!_canSample || !isCurrent()) return;
              _queueCapture(
                target: target,
                padding: padding,
                ratio: ratio,
                isCurrent: isCurrent,
                pixels: pixels,
              );
              WidgetsBinding.instance.ensureVisualUpdate();
            },
          );
          return;
        }
      }
    }
    _cooldownTimers.remove(target)?.cancel();
    _queueCapture(
      target: target,
      padding: padding,
      ratio: ratio,
      isCurrent: isCurrent,
      pixels: pixels,
    );
  }

  void _queueCapture({
    required GlobalKey target,
    required double padding,
    required double Function(Size) ratio,
    required bool Function() isCurrent,
    required ValueNotifier<ui.Image?> pixels,
  }) {
    if (!_canSample || !_pending.add(target)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_canSample || !isCurrent()) {
        _pending.remove(target);
        _lastSampleUs.remove(target);
        return;
      }
      final box = target.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.hasSize) {
        _pending.remove(target);
        return;
      }

      final epoch = _surfaceEpoch, source = _source;
      void finish(ui.Image? image) {
        _pending.remove(target);
        if (!_canSample || !isCurrent()) {
          image?.dispose();
          _lastSampleUs.remove(target);
          return;
        }
        if (epoch != _surfaceEpoch || source != _source) {
          image?.dispose();
          _queueCapture(
            target: target,
            padding: padding,
            ratio: ratio,
            isCurrent: isCurrent,
            pixels: pixels,
          );
          WidgetsBinding.instance.ensureVisualUpdate();
          return;
        }
        if (image == null) return;
        _lastSampleUs[target] = _clock.elapsedMicroseconds;
        final old = pixels.value;
        pixels.value = image;
        old?.dispose();
      }

      final result = _sample(box, padding, ratio(box.size));
      if (result is Future<ui.Image?>) {
        // Android can lose its GL context on lock. The async engine path
        // defers snapshots while the GPU is unavailable; the sync path cannot.
        unawaited(result.then(finish, onError: (Object _) => finish(null)));
      } else {
        finish(result);
      }
    });
  }

  FutureOr<ui.Image?> _sample(RenderBox target, double padding, double ratio) {
    final source = _source;
    if (source == null ||
        !source.attached ||
        !target.attached ||
        !target.hasSize ||
        target.size.isEmpty) {
      return null;
    }
    final rect = Offset.zero & target.size;
    final region = Rect.fromPoints(
      source.globalToLocal(target.localToGlobal(rect.topLeft)),
      source.globalToLocal(target.localToGlobal(rect.bottomRight)),
    ).inflate(padding);
    if (region.isEmpty || !region.isFinite) return null;
    _sampling = true;
    try {
      return source.sample(region, ratio, asynchronous: _asyncSnapshots);
    } finally {
      _sampling = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _lifecycle?.dispose();
    for (final timer in _cooldownTimers.values) {
      timer.cancel();
    }
    _cooldownTimers.clear();
    _lastSampleUs.clear();
    _pending.clear();
    super.dispose();
  }
}

class SceneScope extends InheritedWidget {
  const SceneScope({super.key, required this.link, required super.child});
  final WaterSceneLink link;
  static WaterSceneLink? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SceneScope>()?.link;
  @override
  bool updateShouldNotify(SceneScope oldWidget) => oldWidget.link != link;
}

class RouteScene extends StatefulWidget {
  const RouteScene({super.key, required this.child});
  final Widget child;
  @override
  State<RouteScene> createState() => _RouteSceneState();
}

class _RouteSceneState extends State<RouteScene> {
  final link = WaterSceneLink();
  @override
  Widget build(BuildContext context) => SceneScope(
    link: link,
    child: WaterScene(link: link, child: widget.child),
  );
  @override
  void dispose() {
    link.dispose();
    super.dispose();
  }
}

class WaterScene extends SingleChildRenderObjectWidget {
  const WaterScene({super.key, required this.link, required super.child});
  final WaterSceneLink link;
  @override
  RenderObject createRenderObject(BuildContext context) => _SceneBoundary(link);
  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderRepaintBoundary renderObject,
  ) => (renderObject as _SceneBoundary).link = link;
}

class _SceneBoundary extends RenderRepaintBoundary {
  _SceneBoundary(this._link);
  WaterSceneLink _link;
  set link(WaterSceneLink value) {
    if (identical(value, _link)) return;
    _link._source = null;
    _link = value;
    if (attached) value._source = this;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _link._source = this;
  }

  @override
  void detach() {
    _link._source = null;
    super.detach();
  }

  FutureOr<ui.Image?> sample(
    Rect region,
    double ratio, {
    required bool asynchronous,
  }) => asynchronous
      ? (layer as OffsetLayer?)?.toImage(region, pixelRatio: ratio)
      : (layer as OffsetLayer?)?.toImageSync(region, pixelRatio: ratio);

  @override
  OffsetLayer updateCompositedLayer({
    required covariant OffsetLayer? oldLayer,
  }) =>
      oldLayer ??
      _WaterLayer(() {
        if (attached && !_link._sampling) _link.notifyChanged();
      });
}

class _WaterLayer extends OffsetLayer {
  _WaterLayer(this.changed);
  final VoidCallback changed;
  @override
  void addToScene(ui.SceneBuilder builder) {
    super.addToScene(builder);
    changed();
  }
}
