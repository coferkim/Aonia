import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import 'design.dart';

const windowChannel = MethodChannel('aonia/window');

class WindowBrand extends StatelessWidget {
  const WindowBrand({super.key, this.compact = false});
  final bool compact;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Image.asset(
        'assets/brand/aonia.png',
        width: compact ? 20 : 28,
        height: compact ? 20 : 28,
        filterQuality: FilterQuality.high,
        excludeFromSemantics: true,
      ),
      const SizedBox(width: 7),
      Text('Aonia', style: type(compact ? 16 : 22, weight: FontWeight.w700)),
    ],
  );
}

class BrandInCaption extends InheritedWidget {
  const BrandInCaption({super.key, required this.shown, required super.child});
  final bool shown;
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BrandInCaption>()?.shown ??
      false;
  @override
  bool updateShouldNotify(BrandInCaption oldWidget) => shown != oldWidget.shown;
}

class _ScrimSignal extends ChangeNotifier {
  void ping() => notifyListeners();
}

class WindowScrim extends NavigatorObserver {
  final _notifier = _ScrimSignal();
  final _routes = <Route<dynamic>>[];
  final _popped = <Route<dynamic>>{};
  final _listeners = <Route<dynamic>, VoidCallback>{};
  final _statusListeners = <Route<dynamic>, AnimationStatusListener>{};
  bool _disposed = false;

  Listenable get repaint => _notifier;

  BuildContext? get currentPageContext {
    for (final route in _routes.reversed) {
      if (route is ModalRoute<dynamic> && route.isCurrent) {
        return route.subtreeContext;
      }
    }
    return null;
  }

  Color get color {
    var result = clear;
    for (final route in _routes) {
      if (route is! ModalRoute<dynamic>) continue;
      final progress = (route.animation?.value ?? 1.0).clamp(0.0, 1.0);
      if (route.opaque) {
        if (result.a > 0) {
          result = result.withValues(alpha: result.a * (1 - progress));
        }
        continue;
      }
      final barrier = route.barrierColor;
      if (barrier != null && barrier.a > 0 && progress > 0) {
        final factor = route.barrierCurve.transform(progress);
        if (factor > 0) {
          final layer = factor >= 1
              ? barrier
              : barrier.withValues(alpha: barrier.a * factor);
          result = result.a <= 0 ? layer : Color.alphaBlend(layer, result);
        }
      }
    }
    return result;
  }

  void _ping() {
    if (!_disposed) _notifier.ping();
  }

  void _attach(Route<dynamic> route) {
    if (route is! ModalRoute<dynamic> || _listeners.containsKey(route)) return;
    final animation = route.animation;
    if (animation == null) return;
    void changed() => _ping();
    void statusChanged(AnimationStatus status) {
      if (status == AnimationStatus.dismissed && _popped.remove(route)) {
        _detach(route);
        _routes.remove(route);
      }
      _ping();
    }

    _listeners[route] = changed;
    _statusListeners[route] = statusChanged;
    animation.addListener(changed);
    animation.addStatusListener(statusChanged);
  }

  void _detach(Route<dynamic> route) {
    final changed = _listeners.remove(route);
    final statusChanged = _statusListeners.remove(route);
    if (route is ModalRoute<dynamic>) {
      final animation = route.animation;
      if (changed != null) animation?.removeListener(changed);
      if (statusChanged != null) animation?.removeStatusListener(statusChanged);
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _popped.remove(route);
    _routes.remove(route);
    final index = previousRoute == null ? -1 : _routes.indexOf(previousRoute);
    if (index >= 0) {
      _routes.insert(index + 1, route);
    } else {
      _routes.add(route);
    }
    _attach(route);
    _ping();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    final animation = route is ModalRoute<dynamic> ? route.animation : null;
    if (animation == null || animation.status == AnimationStatus.dismissed) {
      _popped.remove(route);
      _detach(route);
      _routes.remove(route);
    } else {
      _popped.add(route);
    }
    _ping();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _popped.remove(route);
    _detach(route);
    _routes.remove(route);
    _ping();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (oldRoute != null) {
      _popped.remove(oldRoute);
      _detach(oldRoute);
      _routes.remove(oldRoute);
    }
    if (newRoute != null) {
      _popped.remove(newRoute);
      _routes.remove(newRoute);
      if (index >= 0 && index <= _routes.length) {
        _routes.insert(index, newRoute);
      } else {
        _routes.add(newRoute);
      }
      _attach(newRoute);
    }
    _ping();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final route in List<Route<dynamic>>.of(_routes)) {
      _detach(route);
    }
    _routes.clear();
    _popped.clear();
    _notifier.dispose();
  }
}

class _WindowScrimPaint extends CustomPainter {
  _WindowScrimPaint(this.scrim) : super(repaint: scrim.repaint);
  final WindowScrim scrim;
  @override
  void paint(Canvas canvas, Size size) {
    final tint = scrim.color;
    if (size.isEmpty || tint.a <= 0) return;
    canvas.drawRect(Offset.zero & size, Paint()..color = tint);
  }

  @override
  bool shouldRepaint(_WindowScrimPaint oldDelegate) =>
      oldDelegate.scrim != scrim;
}

class WindowChrome extends StatefulWidget {
  const WindowChrome({super.key, required this.child, this.scrim});
  final Widget child;
  final WindowScrim? scrim;
  static final _refreshSignal = _ScrimSignal();
  static void syncState() => _refreshSignal.ping();
  @override
  State<WindowChrome> createState() => _WindowChromeState();
}

class _WindowChromeState extends State<WindowChrome>
    with WidgetsBindingObserver {
  bool available = false, maximized = false, fullscreen = false;
  @override
  void initState() {
    super.initState();
    if (Platform.isWindows) {
      WidgetsBinding.instance.addObserver(this);
      WindowChrome._refreshSignal.addListener(refresh);
      refresh();
    }
  }

  Future<void> refresh() async {
    try {
      final state = await windowChannel.invokeMethod<int>('state');
      if (mounted &&
          state != null &&
          (!available ||
              maximized != (state == 1) ||
              fullscreen != (state == 2))) {
        setState(() {
          available = true;
          maximized = state == 1;
          fullscreen = state == 2;
        });
      }
    } on MissingPluginException {
      return;
    }
  }

  @override
  void didChangeMetrics() => refresh();
  @override
  void dispose() {
    WindowChrome._refreshSignal.removeListener(refresh);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return AnimatedContainer(
      duration: motionTime(context, 260),
      decoration: BoxDecoration(gradient: colors.background),
      child: Column(
        children: [
          AnimatedContainer(
            duration: motionTime(context, 180),
            curve: cleanEase,
            clipBehavior: Clip.hardEdge,
            decoration: const BoxDecoration(),
            height: available && !fullscreen ? 36 : 0,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onPanStart: (_) => windowChannel.invokeMethod('drag'),
                        onDoubleTap: () =>
                            windowChannel.invokeMethod('maximize'),
                        child: const Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: EdgeInsets.only(left: 17),
                            child: WindowBrand(compact: true),
                          ),
                        ),
                      ),
                    ),
                    for (final tool in [
                      ('最小化', CupertinoIcons.minus, 'minimize'),
                      (
                        maximized ? '还原' : '最大化',
                        maximized
                            ? CupertinoIcons.square_on_square
                            : CupertinoIcons.square,
                        'maximize',
                      ),
                      ('关闭到托盘', CupertinoIcons.xmark, 'close'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: RoundTool(
                          hint: false,
                          label: tool.$1,
                          icon: tool.$2,
                          iconSize: 14,
                          size: 34,
                          onTap: () => windowChannel.invokeMethod(tool.$3),
                        ),
                      ),
                    const SizedBox(width: 8),
                  ],
                ),
                if (widget.scrim case final scrim?)
                  IgnorePointer(
                    child: CustomPaint(
                      key: const ValueKey('window-caption-scrim'),
                      painter: _WindowScrimPaint(scrim),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            key: const ValueKey('window-content'),
            child: BrandInCaption(shown: available, child: widget.child),
          ),
        ],
      ),
    );
  }
}
