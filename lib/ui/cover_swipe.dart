import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';

import '../studio/controller.dart';
import '../studio/track.dart';
import 'design.dart';

class CoverSwipe extends StatefulWidget {
  const CoverSwipe({
    super.key,
    required this.trackId,
    required this.child,
    this.previous,
    this.next,
    this.preview,
    this.pageExtent = 1,
  });

  factory CoverSwipe.forStudio(
    StudioController studio, {
    required Widget child,
    Widget Function(StudioTrack track)? preview,
    double pageExtent = 1,
  }) => CoverSwipe(
    trackId: studio.current?.id ?? '',
    pageExtent: pageExtent,
    previous: studio.canSkip(-1) ? () => studio.skip(-1) : null,
    next: studio.canSkip(1) ? () => studio.skip(1) : null,
    preview: preview == null
        ? null
        : (int direction) {
            final target = studio.peekSkip(direction);
            return target == null ? null : (target.id, preview(target));
          },
    child: child,
  );

  final String trackId;
  // Distance between two covers in multiples of the square artwork width.
  final double pageExtent;
  final Widget child;
  final (String, Widget)? Function(int direction)? preview;
  // The detached player acknowledges by publishing a new trackId instead of
  // completing a local command. Its synchronous callbacks return null.
  final Future<void>? Function()? previous, next;

  @override
  State<CoverSwipe> createState() => _CoverSwipeState();
}

class _CoverSwipeState extends State<CoverSwipe> with TickerProviderStateMixin {
  static final _returnSpring = SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 500),
    bounce: .2,
  );
  late final _slide = AnimationController.unbounded(vsync: this);
  late final _handoff = AnimationController(vsync: this, value: 1)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed && _exit != null) {
        setState(() => _exit = null);
      }
    });
  late final _motion = Listenable.merge([_slide, _handoff]);
  final _pointers = <int>{};
  String? _pointerTrack, _dragTrack;
  bool _multiTouch = false, _reduced = false;
  double _distance = 0, _origin = 0, _travel = 0, _entry = 0;
  Key _coverKey = UniqueKey();
  _CoverExit? _exit;
  (String, Widget)? _neighbor;
  Key _neighborKey = UniqueKey();
  double _page = 0;
  // Once the backend acknowledges, the incoming image owns the active
  // element. Both images continue moving on the original release animation.
  bool _confirmed = false;
  Object? _pending;
  Timer? _remoteDeadline;

  double get _progress => cleanEase.transform(_handoff.value);
  double get _entryOffset => _entry * (1 - _progress) + _slide.value;
  double get _entryFade => stateEase.transform(_handoff.value);
  double get _exitFade => 1 - _entryFade;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = quiet(context);
    if (_reduced) {
      _resetPage();
      _exit = null;
      _entry = 0;
      _slide.value = 0;
      _handoff.value = 1;
    }
  }

  @override
  void didUpdateWidget(CoverSwipe oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trackId == widget.trackId) return;
    if (_pending != null && _neighbor?.$1 == widget.trackId && !_reduced) {
      _clearPending();
      _confirmed = true;
      _neighbor = (oldWidget.trackId, oldWidget.child);
      final outgoing = _coverKey;
      _coverKey = _neighborKey;
      _neighborKey = outgoing;
      if (!_slide.isAnimating) _resetPage();
      return;
    }
    if (_neighbor != null) _resetPage();
    final travel = _pending == null ? 0.0 : _travel;
    _clearPending();
    _dragTrack = null;
    final currentExit = _exit;
    final entryOpacity = currentExit == null ? 1.0 : _entryFade;
    final previous =
        currentExit != null && currentExit.opacity * _exitFade > entryOpacity
        ? _CoverExit(
            currentExit.key,
            currentExit.child,
            currentExit.at(_progress),
            0,
            currentExit.opacity * _exitFade,
          )
        : _CoverExit(_coverKey, oldWidget.child, _entryOffset, 0, entryOpacity);
    _coverKey = UniqueKey();
    _slide.value = 0;
    if (oldWidget.trackId.isEmpty || widget.trackId.isEmpty) {
      _exit = null;
      _entry = 0;
      _handoff.value = 1;
      return;
    }
    final reduced = quiet(context);
    // Both layers leave the release frame in the same direction. The outgoing
    // widget keeps its element (and decoded image) until the handoff completes.
    _exit = _CoverExit(
      previous.key,
      previous.child,
      previous.offset,
      reduced ? 0 : travel,
      previous.opacity,
    );
    _entry = reduced ? 0 : -travel;
    _handoff.duration = Duration(
      milliseconds: reduced
          ? 120
          : travel == 0
          ? 160
          : 240,
    );
    _handoff.forward(from: 0);
  }

  Future<void>? Function()? _command(double direction) => direction < 0
      ? widget.next
      : direction > 0
      ? widget.previous
      : null;

  void _start(DragStartDetails _) {
    if (_pending != null || _multiTouch || _pointerTrack != widget.trackId) {
      return;
    }
    if (widget.preview != null && _exit != null) {
      _handoff.value = 1;
    }
    if (_confirmed) {
      // Rebase the partial slide onto the newly selected page on re-grab.
      _slide.value -= _page;
      _page = -_page;
      _confirmed = false;
    }
    _dragTrack = widget.trackId;
    _origin = _slide.value;
    _distance = 0;
    _slide.stop();
  }

  void _update(DragUpdateDetails details) {
    if (_dragTrack != widget.trackId) return;
    _distance += details.primaryDelta ?? 0;
    if (_reduced) return;
    final width = context.size!.width;
    final offset = _origin + _distance;
    if (widget.preview != null && width > 0) {
      final side = offset.sign;
      if (side != _page.sign) {
        final target = side == 0 ? null : widget.preview!(-side.toInt());
        if (target != null || _neighbor != null) {
          setState(() {
            _neighbor = target;
            _neighborKey = UniqueKey();
            _page = target == null ? 0 : side * width * widget.pageExtent;
          });
        }
      }
      if (_neighbor != null) {
        _slide.value = offset.clamp(-_page.abs(), _page.abs());
        return;
      }
    }
    final range = (width * .20).clamp(8.0, 40.0);
    final available = _command(_distance) != null;
    final fraction = _distance / (_distance.abs() + 70);
    _slide.value =
        _origin * (1 - fraction.abs()) +
        fraction * range * (available ? 1 : .35);
  }

  void _end(DragEndDetails details) {
    final stillCurrent = _dragTrack == widget.trackId;
    final velocity = details.primaryVelocity ?? 0;
    final width = context.size!.width;
    final threshold = (width * .22).clamp(26.0, 72.0);
    final drag = _neighbor == null ? _distance : _slide.value;
    final flick =
        drag.abs() >= 16 && velocity.abs() >= 650 && velocity.sign == drag.sign;
    final reversing = velocity.abs() >= 650 && velocity.sign != drag.sign;
    final action =
        stillCurrent && !reversing && (drag.abs() >= threshold || flick)
        ? _command(drag)
        : null;
    _dragTrack = null;
    if (action == null) {
      if (_pending == null && !_confirmed) _settle(velocity);
      return;
    }
    final pending = _pending = Object();
    _travel = _distance.sign * (width * .20).clamp(10.0, 44.0);
    if (_neighbor != null) {
      final remaining = (_page - _slide.value).abs();
      final millis =
          (remaining * 1000 / velocity.abs().clamp(width * 3.4, width * 7))
              .round()
              .clamp(110, 280);
      _slide
          .animateTo(
            _page,
            duration: Duration(milliseconds: millis),
            curve: Curves.easeOutCubic,
          )
          .then((_) {
            if (mounted && _confirmed) setState(_resetPage);
          });
    }
    try {
      final completion = action();
      if (completion == null) {
        _remoteDeadline = Timer(
          const Duration(seconds: 5),
          () => _fail(pending),
        );
      } else {
        unawaited(_wait(completion, pending));
      }
    } catch (_) {
      _fail(pending);
    }
  }

  Future<void> _wait(Future<void> completion, Object pending) async {
    try {
      await completion;
    } catch (_) {
      // An unconfirmed preview rolls back to the playing track.
    }
    if (!mounted || _pending != pending) return;
    await SchedulerBinding.instance.endOfFrame;
    _fail(pending);
  }

  void _fail(Object pending) {
    if (!mounted || _pending != pending) return;
    _clearPending();
    _settle();
  }

  void _clearPending() {
    _pending = null;
    _remoteDeadline?.cancel();
    _remoteDeadline = null;
  }

  void _cancel() {
    _dragTrack = null;
    if (_pending == null && !_confirmed) _settle();
  }

  void _resetPage() {
    _confirmed = false;
    _neighbor = null;
    _page = 0;
    _slide.value = 0;
  }

  void _settle([double velocity = 0]) {
    if (_reduced || _slide.value == 0) {
      _slide.value = 0;
      if (_neighbor != null) setState(_resetPage);
      return;
    }
    if (_neighbor != null) {
      _slide
          .animateTo(
            0,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
          )
          .then((_) {
            if (mounted) setState(_resetPage);
          });
      return;
    }
    _slide.animateWith(
      SpringSimulation(
        _returnSpring,
        _slide.value,
        0,
        (velocity * .08).clamp(-100.0, 100.0),
        tolerance: const Tolerance(distance: .25, velocity: 5),
        snapToEnd: true,
      ),
    );
  }

  @override
  void dispose() {
    _clearPending();
    _slide.dispose();
    _handoff.dispose();
    super.dispose();
  }

  Widget _layer(
    Key key,
    Widget child, {
    _CoverExit? leaving,
    bool neighbor = false,
  }) => AnimatedBuilder(
    key: key,
    animation: _motion,
    child: IgnorePointer(
      ignoring: leaving != null || neighbor,
      child: ExcludeSemantics(
        excluding: leaving != null || neighbor,
        child: RepaintBoundary(child: child),
      ),
    ),
    builder: (_, child) {
      final dx = _reduced
          ? 0.0
          : leaving?.at(_progress) ??
                _entryOffset - (neighbor != _confirmed ? _page : 0);
      // A page can paint outside its square (vinyl, shadows and hover tilt).
      // Fade the complete outgoing page rather than slicing it at that edge.
      final distance = _page == 0 ? 0.0 : (dx / _page).abs().clamp(0.0, 1.0);
      final alpha = leaving != null ? leaving.opacity * _exitFade : _entryFade;
      return Transform.translate(
        offset: Offset(dx, 0),
        transformHitTests: false,
        child: Opacity(
          opacity: alpha * (1 - Curves.easeInOut.transform(distance)),
          child: child,
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final enabled = widget.previous != null || widget.next != null;
    return Listener(
      onPointerPanZoomStart: (_) {
        _pointerTrack = widget.trackId;
        _multiTouch = false;
      },
      onPointerDown: (event) {
        if (_pointers.isEmpty) {
          _multiTouch = false;
          _pointerTrack = widget.trackId;
        }
        _pointers.add(event.pointer);
        if (_pointers.length > 1) {
          _multiTouch = true;
          _cancel();
        }
      },
      onPointerUp: (event) => _pointers.remove(event.pointer),
      onPointerCancel: (event) => _pointers.remove(event.pointer),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: enabled ? _start : null,
        onHorizontalDragUpdate: enabled ? _update : null,
        onHorizontalDragEnd: enabled ? _end : null,
        onHorizontalDragCancel: enabled ? _cancel : null,
        child: Stack(
          fit: StackFit.passthrough,
          clipBehavior: Clip.none,
          children: [
            if (_exit case final leaving?)
              _layer(leaving.key, leaving.child, leaving: leaving),
            _layer(_coverKey, widget.child),
            if (_neighbor case final neighbor?)
              _layer(_neighborKey, neighbor.$2, neighbor: true),
          ],
        ),
      ),
    );
  }
}

class _CoverExit {
  const _CoverExit(
    this.key,
    this.child,
    this.offset,
    this.travel,
    this.opacity,
  );
  final Key key;
  final Widget child;
  final double offset, travel, opacity;
  double at(double progress) => offset + travel * progress;
}
