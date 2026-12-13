part of 'lyric_view.dart';

// World units use a focal length of one. Each lyric has a fixed position
// on a rising, winding path. The camera, captions and particles all use
// the same coordinate system, including the roll around the viewing axis.
typedef _Point3 = ({double x, double y, double z});

class _OrbitFrame {
  _OrbitFrame(this.size, this.distance, this.time) {
    aspect = size.height / math.max(1, size.width);
    // Constrain the vertical separation on portrait displays.
    rise = .51 * math.min(1.16, aspect);
    final a = distance * 1.48;
    eyeX = path(distance) + .032 * math.sin(a + time * 2);
    eyeY = -distance * rise + aspect * .029 * math.cos(time * 3 + a);
    eyeZ = distance * spacing - 1.13 + .028 * math.sin(time * 3 - a);
    final yaw = .032 * math.sin(time * 2 + a) - .019 * math.cos(a);
    final pitch = aspect.clamp(.28, 1) * (.034 * math.cos(time * 3 + a) - .043);
    final roll =
        (.14 * math.sin(a + .6) + .041 * math.cos(time * 2 + a)) *
        math.min(1, aspect * 1.78);
    cy = math.cos(yaw);
    sy = math.sin(yaw);
    cp = math.cos(pitch);
    sp = math.sin(pitch);
    cr = math.cos(roll);
    sr = math.sin(roll);
  }

  final Size size;
  final double distance, time;
  static const spacing = 1.53;
  late final double aspect, rise, eyeX, eyeY, eyeZ;
  late final double cy, sy, cp, sp, cr, sr;

  static double path(double t) =>
      .24 * math.sin(t * 1.48) + .085 * math.sin(t * .69);

  _Point3 _rotate(double x, double y, double z) {
    final u = cy * x - sy * z, v = sy * x + cy * z;
    final s = cp * y - sp * v;
    return (x: cr * u - sr * s, y: sr * u + cr * s, z: sp * y + cp * v);
  }

  _Point3 view(double x, double y, double z) =>
      _rotate(x - eyeX, y - eyeY, z - eyeZ);

  // Construct a homogeneous projection of the actual lyric plane. Its
  // left and right edges may be at different distances from the lens.
  (Matrix4, double) plane(
    int index, {
    double foreground = 0,
    double width = .775,
  }) {
    final n = index.toDouble();
    final gap = n - distance;
    if (gap > 3.3) return (Matrix4.identity(), 0);
    final side = index.isEven ? 1.0 : -1.0;
    final yaw = .215 * math.cos(n * 1.83 + .9) + side * .31 * foreground;
    final roll = .045 * math.sin(n * 1.12) - side * .14 * foreground;
    final u = _rotate(
      math.cos(yaw) * math.cos(roll),
      math.sin(roll),
      math.sin(yaw) * math.cos(roll),
    );
    final v = _rotate(
      -math.cos(yaw) * math.sin(roll),
      math.cos(roll),
      -math.sin(yaw) * math.sin(roll),
    );
    final w = math.max(1.0, size.width);

    // Keep world-space type size constant. Beyond the next line, let
    // the path rise a little more to separate two distant baselines.
    final depth = math.max(0.0, gap);
    final lift = Curves.easeInOutSine.transform(
      ((depth - .98) / 1.08).clamp(0.0, 1.0),
    );
    final trail = view(path(n), -n * rise - lift * aspect * .27, spacing * n);
    if (trail.z < .40) return (Matrix4.identity(), 0);
    var x = trail.x, y = trail.y, z = trail.z;
    if (foreground > 0) {
      // Travel away from the lens, independently of the advancing camera.
      // Join the path only as the camera reaches the lyric. Interpolating
      // directly to the moving far plane would reverse direction mid-flight.
      final lock = Curves.easeInOutSine.transform(
        (1 - foreground * 4).clamp(0, 1),
      );
      final target = 1.10 + (trail.z - 1.10) * lock;
      z = .54 + (target - .54) * (1 - foreground);
      // The first sung glyph must enter before the tail of a long line.
      // Account for the near edge of a yawed plane at the left margin.
      final half = width * .5;
      final lead = (half * u.x - .46 * (z - half * u.z)).clamp(0.0, .25);
      x = trail.x * lock + math.max(lead, .038 * foreground);
      y = trail.y * lock + aspect * .105 * foreground;
    }
    final transform = Matrix4(
      u.x,
      u.y,
      0,
      u.z / w,
      v.x,
      v.y,
      0,
      v.z / w,
      0,
      0,
      1,
      0,
      x * w,
      y * w,
      0,
      z,
    );
    transform.leftTranslateByDouble(0, -size.height * .035, 0, 1);
    final near = foreground > 0
        ? 1.0
        : Curves.easeInOutSine.transform(((z - .40) / .57).clamp(0, 1));
    final far = math.exp(-math.max(0, depth - .1) * .535);
    final horizon =
        1 - Curves.easeInOutSine.transform(((depth - 2.05) / .70).clamp(0, 1));
    return (transform, near * far * horizon);
  }
}

class _OrbitMesh extends CustomPainter {
  _OrbitMesh(this.frame, this.dark, this.tint);
  final _OrbitFrame frame;
  final bool dark;
  final Color tint;

  static final _models = List.generate(4, (kind) {
    final vertices = <_Point3>[];
    for (var i = 0; i < 28; i++) {
      final a = i * math.pi / 14;
      for (var j = 0; j < 12; j++) {
        final b = j * math.pi / 6;
        final r = .74 + .235 * math.cos(b);
        vertices.add(switch (kind) {
          0 => (x: r * math.cos(a), y: r * math.sin(a), z: .235 * math.sin(b)),
          1 => (x: .53 * math.cos(a), y: j * .15 - .825, z: .53 * math.sin(a)),
          2 => (
            x: i / 14 - 1,
            y: j * .13 - .715,
            z: .31 * math.sin(a + b * .42),
          ),
          _ => (
            x: math.cos(a) * math.sin(b),
            y: math.cos(b),
            z: math.sin(a) * math.sin(b),
          ),
        });
      }
    }
    return vertices;
  });

  // One buffer reused for the visible models in a frame.
  final _points = Float32List(28 * 12 * 2);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final pen = Paint()..strokeCap = StrokeCap.round;
    final ink = dark ? Color.lerp(tint, white, .42)! : tint;
    final time = frame.time;
    final w = size.width;
    final start = frame.distance.floor();
    for (var i = (start - 1) * 6; i < (start + 5) * 6; i++) {
      final depth = i / 6;
      final side = i.isEven ? 1.0 : -1.0;
      final x =
          _OrbitFrame.path(depth) +
          side *
              (.36 + .18 * math.cos(i * 2.4 + time) + .11 * math.sin(i * .68));
      final y =
          -depth * frame.rise +
          frame.aspect *
              (.46 * math.sin(i * 4.1 + time) + .13 * math.cos(i * .21));
      final z = depth * _OrbitFrame.spacing;
      final center = frame.view(x, y, z);
      if (center.z < .33 || center.z > 5.65) continue;
      final cx = w * center.x / center.z;
      final cy = w * center.y / center.z;
      final radius =
          size.shortestSide * (.065 + .048 * (1 + math.sin(i * .81)));
      final edge = radius * 1.5 / center.z;
      if (cx.abs() > w / 2 + edge ||
          cy < -size.height * .465 - edge ||
          cy > size.height * .535 + edge) {
        continue;
      }
      final tilt = time * 2 + i, spin = time * 3 - i;
      final cs = math.cos(spin),
          ss = math.sin(spin),
          ct = math.cos(tilt),
          st = math.sin(tilt);
      var k = 0;
      for (final p in _models[i % 4]) {
        final u = p.x * cs - p.z * ss, v = p.z * cs + p.x * ss;
        final sample = frame._rotate(u, p.y * ct - v * st, v * ct + p.y * st);
        final scale = 1.0 / (center.z + sample.z * radius / w);
        _points[k++] =
            size.width / 2 + (center.x * w + sample.x * radius) * scale;
        _points[k++] =
            size.height * .465 + (center.y * w + sample.y * radius) * scale;
      }
      final edgeFade =
          ((center.z - .33) * 2.7).clamp(0.0, 1.0) *
          ((5.65 - center.z) / 2).clamp(0, 1);
      final gap = math.max(cx.abs() / w, cy.abs() / size.height * 2.2);
      // Keep the transport rail legible in portrait as well.
      final lower = Curves.easeInOutSine.transform(
        ((cy / size.height - .17) / .17).clamp(0, 1),
      );
      final middle =
          1 -
          Curves.easeInOutSine.transform(
            ((cx.abs() / w - .24) / .18).clamp(0, 1),
          );
      final reduce =
          (.2 +
              .8 *
                  Curves.easeInOutSine.transform(
                    ((gap - .18) / .26).clamp(0, 1),
                  )) *
          (1 - .96 * lower * middle);
      pen
        ..color = ink.withValues(
          alpha: (.81 / center.z).clamp(.09, .75) * edgeFade * reduce,
        )
        ..strokeWidth = (size.shortestSide / 345 / center.z).clamp(.75, 3.2);
      canvas.drawRawPoints(PointMode.points, _points, pen);
    }
  }

  @override
  bool shouldRepaint(_OrbitMesh old) =>
      old.tint != tint || old.dark != dark || old.frame != frame;
}
