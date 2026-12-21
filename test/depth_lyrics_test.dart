import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/full_player.dart';
import 'package:aonia/ui/record_widgets.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';

const _lrc = '''
[00:00]夜色中
[00:03]我们穿过星河
[00:06]向着远方
[00:09]风吹过耳边
[00:12]把心事都吹散
[00:15]月光落在肩上
''';

const _longLine = '穿过寂静回廊听见你呼唤在三维夜色里向我走来';
const _longLrc = '''
[00:00]$_longLine
[00:05]夜色中
[00:08]我们穿过星河
''';

/// A word-timed line whose seven glyphs filled the row exactly.
const _wordTimedLrc =
    '[0,3000](0,600,0)曾(600,600,0)经(1200,300,0)受(1500,300,0)'
    '过(1800,200,0)一(2000,200,0)些(2200,400,0)伤\n'
    '[00:03]曾经有些看不开\n'
    '[00:06]却也勇敢地走过来\n';

const double _tilt = -.60;
// 3D歌词·左倾/右倾 hinge each half of the stage on the centre line and turn
// it _bookYaw about it, plunging _bookDepth into the fold
// (persp · flankWidth · sin(yaw) = _bookDepth). Nothing is drawn as a book.
const double _bookYaw = .62, _bookDepth = .26;

Matrix4 poseMatrix(double yaw, double roll, double persp) =>
    Matrix4.identity()
      ..setEntry(3, 2, persp)
      ..rotateZ(roll)
      ..rotateY(yaw)
      ..rotateX(_tilt);

void main() {
  test(
    '纸面歌词 and its leaning 3D siblings persist as immersive scenes',
    () async {
      final root = await Directory.systemTemp.createTemp('aonia-depth-');
      addTearDown(() => root.delete(recursive: true));
      final look = Appearance(directory: root);
      addTearDown(look.dispose);
      for (final scene in [
        LyricScene.paper,
        LyricScene.depthLeft,
        LyricScene.depthRight,
      ]) {
        look.setLyricScene(scene);
        await look.settled;
        final restored = Appearance(directory: root);
        addTearDown(restored.dispose);
        await restored.restore();
        expect(restored.lyricScene, scene);
        expect(scene.depth, isTrue);
        expect(scene.immersive, isTrue);
        expect(scene.isDynamic, isFalse);
        expect(scene.background, isNull);
      }
      expect(LyricScene.paper.label, '纸面歌词');
      expect(LyricScene.depthLeft.label, '3D歌词·左倾');
      expect(LyricScene.depthRight.label, '3D歌词·右倾');
      expect(
        LyricScene.values.where((scene) => scene.immersive),
        [
          LyricScene.orbit,
          LyricScene.chat,
          LyricScene.paper,
          LyricScene.depthLeft,
          LyricScene.depthRight,
        ],
      );
      // Appended after the original four so their persisted indices stay put.
      expect(LyricScene.classic.index, 0);
      expect(LyricScene.focus.index, 1);
      expect(LyricScene.orbit.index, 2);
      expect(LyricScene.chat.index, 3);
      expect(LyricScene.paper.index, 4);
      expect(LyricScene.depthLeft.index, 5);
      expect(LyricScene.depthRight.index, 6);

      // A saved appearance from the first 3D歌词 drop (`depth3d`) opens as 纸面歌词.
      final legacy = await Directory.systemTemp.createTemp('aonia-legacy-');
      addTearDown(() => legacy.delete(recursive: true));
      await File.fromUri(
        legacy.uri.resolve('appearance.json'),
      ).writeAsString('{"lyricScene":"depth3d","focusLyrics":true}');
      final migrated = Appearance(directory: legacy);
      addTearDown(migrated.dispose);
      await migrated.restore();
      expect(migrated.lyricScene, LyricScene.paper);
    },
  );

  /// Opens the full player at 1120x720, picks [scene] in the theme panel and
  /// closes the panel again, leaving the clock at 4.2s (line 1 of [_lrc]).
  Future<(StudioController, TestStudio)> launch(
    WidgetTester tester, {
    LyricScene scene = LyricScene.paper,
  }) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1120, 720);
    addTearDown(tester.view.reset);
    final backend = TestStudio()..readLyrics = (_) async => _lrc;
    final studio = StudioController(backend);
    await studio.play(fixtureTracks.first, fixtureTracks);
    late BuildContext host;
    await tester.pumpWidget(
      CupertinoApp(
        home: Builder(
          builder: (context) {
            host = context;
            return const SizedBox();
          },
        ),
      ),
    );
    unawaited(openFullPlayer(host, studio));
    await tester.pumpAndSettle();
    Finder key(String id) => find.byKey(ValueKey(id));
    await tester.tap(key('theme-rail-button').hitTestable());
    await tester.pumpAndSettle();
    final card = key('theme-${scene.name}');
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card.hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(key('theme-close').hitTestable());
    await tester.pumpAndSettle();
    backend.output.positions.add(const Duration(milliseconds: 4200));
    await tester.pumpAndSettle();
    return (studio, backend);
  }

  /// Opens the full player straight into [scene] with the clock parked at
  /// [position].
  Future<StudioController> openScene(
    WidgetTester tester, {
    required LyricScene scene,
    String lrc = _lrc,
    Duration position = const Duration(milliseconds: 4200),
    Size size = const Size(1120, 720),
    StudioTrack? track,
    TargetPlatform platform = TargetPlatform.windows,
  }) async {
    debugDefaultTargetPlatformOverride = platform;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final look = Appearance()..lyricScene = scene;
    addTearDown(look.dispose);
    final backend = TestStudio()..readLyrics = (_) async => lrc;
    final studio = StudioController(backend);
    final song = track ?? fixtureTracks.first;
    await studio.play(song, track == null ? fixtureTracks : [song, ...fixtureTracks]);
    late BuildContext host;
    await tester.pumpWidget(
      AppearanceScope(
        appearance: look,
        child: CupertinoApp(
          home: Builder(
            builder: (context) {
              host = context;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    unawaited(openFullPlayer(host, studio));
    await tester.pumpAndSettle();
    backend.output.positions.add(position);
    await tester.pumpAndSettle();
    return studio;
  }

  Finder slot(int i) => find.byKey(ValueKey(('depth-slot', i)));

  bool blurred(WidgetTester tester, int i) => tester
      .widget<ImageFiltered>(
        find.descendant(of: slot(i), matching: find.byType(ImageFiltered)).first,
      )
      .enabled;

  double opacityOf(WidgetTester tester, int i) => tester
      .widget<Opacity>(
        find.descendant(of: slot(i), matching: find.byType(Opacity)).first,
      )
      .opacity;

  Matrix4 planeMatrix(WidgetTester tester) {
    final plane = tester
        .widgetList<Transform>(
          find.ancestor(of: slot(1), matching: find.byType(Transform)),
        )
        .where((t) => t.transform.storage[11] != 0)
        .toList();
    expect(plane, hasLength(1));
    return plane.single.transform;
  }

  /// Bounding box of [finder] after every perspective transform above it.
  Rect projectedBounds(WidgetTester tester, Finder finder) {
    final box = tester.renderObject<RenderBox>(finder);
    final w = box.size.width, h = box.size.height;
    final points = [
      Offset.zero,
      Offset(w, 0),
      Offset(0, h),
      Offset(w, h),
    ].map(box.localToGlobal).toList();
    return Rect.fromLTRB(
      points.map((p) => p.dx).reduce(math.min),
      points.map((p) => p.dy).reduce(math.min),
      points.map((p) => p.dx).reduce(math.max),
      points.map((p) => p.dy).reduce(math.max),
    );
  }

  testWidgets(
    '纸面歌词: perspective stack, near/far blur and upward glide per line',
    (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures();
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final (studio, backend) = await launch(tester, scene: LyricScene.paper);
      addTearDown(studio.dispose);

      final stage = find.byKey(const ValueKey('depth-stage'));
      expect(stage, findsOneWidget);
      expect(find.byKey(const ValueKey('orbit-stage')), findsNothing);
      expect(find.byKey(const ValueKey('lyrics-lines')), findsNothing);
      expect(find.byKey(const ValueKey('lyric-theme-panel')), findsNothing);
      // The plain paper sheet keeps every glyph crisp-edged: no side veil and
      // no placard — the cover and info flank belongs to the leaning scenes.
      expect(find.byKey(const ValueKey('depth-veil')), findsNothing);
      expect(find.byKey(const ValueKey('depth-info')), findsNothing);

      // Line 1 ("我们穿过星河") is focused; its sheen adds a halo twin.
      expect(find.text('我们穿过星河'), findsWidgets);
      expect(find.text('夜色中'), findsOneWidget);
      expect(find.text('向着远方'), findsOneWidget);
      expect(find.text('风吹过耳边'), findsOneWidget);

      double y(String text) => tester.getCenter(find.text(text).first).dy;
      double height(String text) => tester.getRect(find.text(text).first).height;
      final middle = tester.getRect(stage).center.dy;

      // Earlier lines sit above the focus, later lines below it, and the sung
      // line stays pinned to the vertical middle of the stage.
      expect(y('夜色中'), lessThan(y('我们穿过星河')));
      expect(y('我们穿过星河'), lessThan(y('向着远方')));
      expect(y('向着远方'), lessThan(y('风吹过耳边')));
      expect(y('我们穿过星河'), closeTo(middle, 2.5));

      // Near/far scaling: past lines shrink, upcoming lines swell toward the
      // lens; the focused line is the sharp optical centre.
      expect(height('夜色中'), lessThan(height('我们穿过星河')));
      expect(height('风吹过耳边'), greaterThan(height('我们穿过星河')));

      // Depth of field: only the focus band stays crisp; both directions blur
      // and fade with distance.
      expect(blurred(tester, 1), isFalse);
      expect(blurred(tester, 0), isTrue);
      expect(blurred(tester, 2), isTrue);
      expect(blurred(tester, 3), isTrue);
      expect(opacityOf(tester, 1), 1);
      expect(opacityOf(tester, 0), lessThan(1));
      expect(opacityOf(tester, 0), greaterThan(opacityOf(tester, 3)));
      expect(opacityOf(tester, 3), greaterThan(opacityOf(tester, 4)));

      // The whole column lives on a tilted perspective plane.
      final matrix = planeMatrix(tester).storage;
      // The tilt folds the lens strength into the projected (3,2) entry.
      expect(
        matrix[11],
        closeTo((1.32 / 720) * math.cos(.6), 5e-4),
      );
      expect(matrix[5], closeTo(math.cos(.6), .03));

      // The next line change glides the column upward instead of cutting.
      final before = tester.getTopLeft(find.text('我们穿过星河').first).dy;
      backend.output.positions.add(const Duration(milliseconds: 6300));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 70));
      final early = tester.getTopLeft(find.text('我们穿过星河').first).dy;
      await tester.pump(const Duration(milliseconds: 120));
      final mid = tester.getTopLeft(find.text('我们穿过星河').first).dy;
      await tester.pumpAndSettle();
      final settled = tester.getTopLeft(find.text('我们穿过星河').first).dy;
      expect(early, lessThan(before - 1));
      expect(mid, lessThan(early - 1));
      expect(settled, lessThan(mid - 1));
      expect(before - settled, greaterThan(30));
      // The newly sung line parks in the centre of the stage.
      expect(tester.getCenter(slot(2)).dy, closeTo(middle, 2.5));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    '纸面歌词 snap and drop the blur when animations are disabled',
    (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final (studio, backend) = await launch(tester, scene: LyricScene.paper);
      addTearDown(studio.dispose);
      final stage = find.byKey(const ValueKey('depth-stage'));
      final middle = tester.getRect(stage).center.dy;

      for (final i in [0, 1, 2, 3]) {
        expect(blurred(tester, i), isFalse);
      }
      expect(tester.getCenter(slot(1)).dy, closeTo(middle, .6));

      // Reduced motion jumps straight to the next line on the first frame.
      backend.output.positions.add(const Duration(milliseconds: 6300));
      await tester.pump();
      await tester.pump();
      expect(tester.getCenter(slot(2)).dy, closeTo(middle, .6));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'leaning 3D lyrics open like a book spread hinged on the centre spine',
    (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      // Opened wide: the two flanks meet at this dihedral angle, squarely
      // inside the 90°–120° spread (a book opened almost flat, not a narrow
      // wedge).
      final dihedral = math.pi - 2 * _bookYaw;
      expect(dihedral, inInclusiveRange(math.pi / 2, 2 * math.pi / 3));

      Future<
        ({
          Matrix4 matrix,
          Rect stage,
          Rect bounds,
          Offset center,
          double leftSpan,
          double rightSpan,
          BlendMode? veil,
          Rect coverBounds,
          Rect sleeveBounds,
          Offset sleeveCenter,
          Offset titleCenter,
          Offset creditCenter,
          double coverLeftSpan,
          double coverRightSpan,
        })
      >
      probe(LyricScene scene) async {
        final studio = await openScene(tester, scene: scene);
        addTearDown(studio.dispose);
        final stage = tester.getRect(
          find.byKey(const ValueKey('depth-stage')),
        );
        final line = find.text('我们穿过星河');
        expect(line, findsOneWidget);
        final box = tester.renderObject<RenderBox>(line);
        double edgeSpan(RenderBox b, double x) {
          final top = b.localToGlobal(Offset(x, 0));
          final bottom = b.localToGlobal(Offset(x, b.size.height));
          return (bottom.dy - top.dy).abs();
        }

        final veil = find.byKey(const ValueKey('depth-veil'));
        final info = find.byKey(const ValueKey('depth-info'));
        expect(info, findsOneWidget);
        final cover = find.descendant(
          of: info,
          matching: find.byType(RecordArt),
        );
        expect(cover, findsOneWidget);
        final sleeve = find.descendant(
          of: info,
          matching: find.byKey(const ValueKey('depth-info-sleeve')),
        );
        expect(sleeve, findsOneWidget);
        final title = find.descendant(
          of: info,
          matching: find.byKey(const ValueKey('depth-info-title')),
        );
        final credit = find.descendant(
          of: info,
          matching: find.byKey(const ValueKey('depth-info-credit')),
        );
        expect(title, findsOneWidget);
        expect(credit, findsOneWidget);
        final coverBox = tester.renderObject<RenderBox>(cover);
        final result = (
          matrix: planeMatrix(tester).clone(),
          stage: stage,
          bounds: projectedBounds(tester, line),
          center: tester.getCenter(slot(1)),
          leftSpan: edgeSpan(box, 0),
          rightSpan: edgeSpan(box, box.size.width),
          veil: veil.evaluate().isEmpty
              ? null
              : tester.widget<ShaderMask>(veil).blendMode,
          coverBounds: projectedBounds(tester, cover),
          sleeveBounds: projectedBounds(tester, sleeve),
          sleeveCenter: tester.getCenter(sleeve),
          titleCenter: tester.getCenter(title),
          creditCenter: tester.getCenter(credit),
          coverLeftSpan: edgeSpan(coverBox, 0),
          coverRightSpan: edgeSpan(coverBox, coverBox.size.width),
        );
        await tester.pumpWidget(const SizedBox());
        return result;
      }

      final left = await probe(LyricScene.depthLeft);
      final right = await probe(LyricScene.depthRight);
      // Each page of the spread takes half of the stage.
      final page = left.stage.width * .5;
      final fold = left.stage.center.dx;

      // Both scenes veil the spine flank of the lyric page.
      expect(left.veil, BlendMode.dstIn);
      expect(right.veil, BlendMode.dstIn);

      // 左倾: lyric page on the LEFT half, sleeve page on the RIGHT half —
      // neither page crosses the centre spine. 右倾 swaps and mirrors them.
      expect(left.center.dx, lessThan(fold));
      expect(right.center.dx, greaterThan(fold));
      expect(left.bounds.right, lessThanOrEqualTo(fold + .5));
      expect(right.bounds.left, greaterThanOrEqualTo(fold - .5));
      expect(left.sleeveCenter.dx, greaterThan(fold));
      expect(right.sleeveCenter.dx, lessThan(fold));
      expect(left.sleeveBounds.left, greaterThanOrEqualTo(fold - .5));
      expect(right.sleeveBounds.right, lessThanOrEqualTo(fold + .5));

      // Each page hinges on the spine and is yawed about it: the slot centre
      // lands at the perspective projection of its padded local centre —
      // pulled toward the fold, with the outer flank nearer and larger.
      // The padded slot centre sits (.13 fold pad + .87 outer edge) / 2 of
      // the flank width away from the hinge — .515 of the flank width.
      const uShare = .515;
      final persp = _bookDepth / (page * math.sin(_bookYaw));
      final centreOffset =
          uShare * page * math.cos(_bookYaw) / (1 - _bookDepth * uShare);
      expect(left.center.dx, closeTo(fold - centreOffset, 1.5));
      expect(right.center.dx, closeTo(fold + centreOffset, 1.5));
      expect(left.center.dy, closeTo(left.stage.center.dy, 1.5));
      expect(right.center.dy, closeTo(right.stage.center.dy, 1.5));
      // Mirror symmetry of the whole spread, point for point.
      expect(
        left.center.dx - left.stage.left,
        closeTo(right.stage.right - right.center.dx, 1),
      );
      expect(
        left.sleeveCenter.dx - left.stage.left,
        closeTo(right.stage.right - right.sleeveCenter.dx, 1),
      );
      expect(
        left.titleCenter.dx - left.stage.left,
        closeTo(right.stage.right - right.titleCenter.dx, 1),
      );
      expect(
        left.creditCenter.dx - left.stage.left,
        closeTo(right.stage.right - right.creditCenter.dx, 1),
      );

      // Depth taper: on each flank the outer edge is taller (nearer) and the
      // fold edge is shorter (deeper). Both the lyric lines and the sleeve
      // show the same taper, mirrored between the two scenes.
      expect(left.leftSpan, greaterThan(left.rightSpan * 1.08));
      expect(right.rightSpan, greaterThan(right.leftSpan * 1.08));
      expect(left.coverRightSpan, greaterThan(left.coverLeftSpan * 1.08));
      expect(right.coverLeftSpan, greaterThan(right.coverRightSpan * 1.08));
      // The focused line's projected box shifts toward its near/outer flank.
      expect(left.bounds.center.dx, lessThan(left.center.dx - 3));
      expect(right.bounds.center.dx, greaterThan(right.center.dx + 3));

      // The sleeve stays square in flank space and foreshortens with the flank
      // turn (narrower than tall on screen), same size in both scenes.
      expect(left.coverBounds.width, lessThan(left.coverBounds.height * .95));
      expect(left.coverBounds.width, greaterThan(140));
      expect(
        right.coverBounds.width,
        closeTo(left.coverBounds.width, .5),
      );
      expect(
        right.coverBounds.height,
        closeTo(left.coverBounds.height, .5),
      );

      // Sleeve on top, then the title, then the artist credit — all centred on
      // the sleeve axis.
      expect(left.titleCenter.dy, greaterThan(left.sleeveCenter.dy));
      expect(left.creditCenter.dy, greaterThan(left.titleCenter.dy));
      expect(left.titleCenter.dx, closeTo(left.sleeveCenter.dx, 1.5));
      expect(left.creditCenter.dx, closeTo(left.sleeveCenter.dx, 1.5));
      expect(right.titleCenter.dx, closeTo(right.sleeveCenter.dx, 1.5));
      expect(right.creditCenter.dx, closeTo(right.sleeveCenter.dx, 1.5));
      expect(
        right.titleCenter.dy,
        closeTo(left.titleCenter.dy, .5),
      );

      // Reduced motion freezes the hover sway, so the plane matrix is the
      // pure pose: lens entry + a single yaw about the spine.
      final expectedLeft = Matrix4.identity()
        ..setEntry(3, 2, persp)
        ..rotateY(-_bookYaw);
      final expectedRight = Matrix4.identity()
        ..setEntry(3, 2, persp)
        ..rotateY(_bookYaw);
      for (var i = 0; i < 16; i++) {
        expect(left.matrix.storage[i], closeTo(expectedLeft.storage[i], 1e-6));
        expect(
          right.matrix.storage[i],
          closeTo(expectedRight.storage[i], 1e-6),
        );
      }
      // Mirror symmetry across the vertical axis: entries touching exactly
      // one horizontal (row/column 0) flip sign, every other entry matches.
      for (var col = 0; col < 4; col++) {
        for (var row = 0; row < 4; row++) {
          final index = col * 4 + row;
          final flip = (row == 0) != (col == 0);
          expect(
            right.matrix.storage[index],
            closeTo(
              flip ? -left.matrix.storage[index] : left.matrix.storage[index],
              1e-6,
            ),
          );
        }
      }
    },
  );

  for (final scene in [
    LyricScene.paper,
    LyricScene.depthLeft,
    LyricScene.depthRight,
  ]) {
    testWidgets(
      '${scene.name}: an over-long lyric stays on one row inside the stage',
      (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final studio = await openScene(
          tester,
          scene: scene,
          lrc: _longLrc,
          position: const Duration(milliseconds: 1000),
        );
        addTearDown(studio.dispose);
        final stage = tester.getRect(
          find.byKey(const ValueKey('depth-stage')),
        );
        final line = find.text(_longLine);
        expect(line, findsOneWidget);
        final bounds = projectedBounds(tester, line);
        expect(
          bounds.left,
          greaterThanOrEqualTo(stage.left - .5),
          reason: '${scene.name} clips the long line on the left',
        );
        expect(
          bounds.right,
          lessThanOrEqualTo(stage.right + .5),
          reason: '${scene.name} clips the long line on the right',
        );
        expect(
          bounds.top,
          greaterThanOrEqualTo(stage.top - .5),
          reason: '${scene.name} clips the long line on the top',
        );
        expect(
          bounds.bottom,
          lessThanOrEqualTo(stage.bottom + .5),
          reason: '${scene.name} clips the long line on the bottom',
        );
        if (scene == LyricScene.paper) {
          expect(find.byKey(const ValueKey('depth-info')), findsNothing);
        } else {
          // The book pages split the stage at the centre spine: the long line
          // stays on the lyric page, the sleeve page stays on the other half.
          final fold = stage.center.dx;
          final infoBounds = projectedBounds(
            tester,
            find.byKey(const ValueKey('depth-info')),
          );
          if (scene == LyricScene.depthLeft) {
            expect(
              bounds.right,
              lessThanOrEqualTo(fold + .5),
              reason: '左倾 long line runs across the spine onto the sleeve',
            );
            expect(infoBounds.left, greaterThanOrEqualTo(fold - .5));
            expect(infoBounds.right, lessThanOrEqualTo(stage.right + .5));
          } else {
            expect(
              bounds.left,
              greaterThanOrEqualTo(fold - .5),
              reason: '右倾 long line runs across the spine onto the sleeve',
            );
            expect(infoBounds.left, greaterThanOrEqualTo(stage.left - .5));
            expect(infoBounds.right, lessThanOrEqualTo(fold + .5));
          }
        }
        // Still a single row — never wrapped into a second visual line.
        expect(tester.getSize(line).height, lessThan(stage.height * .2));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets('纸面歌词 sits inside the screen and yields the panel column', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1120, 720);
    addTearDown(tester.view.reset);
    final look = Appearance()..lyricScene = LyricScene.paper;
    addTearDown(look.dispose);
    final backend = TestStudio()..readLyrics = (_) async => _lrc;
    final studio = StudioController(backend);
    addTearDown(studio.dispose);
    await studio.play(fixtureTracks.first, fixtureTracks);
    late BuildContext host;
    await tester.pumpWidget(
      AppearanceScope(
        appearance: look,
        child: CupertinoApp(
          home: Builder(
            builder: (context) {
              host = context;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    unawaited(openFullPlayer(host, studio));
    await tester.pumpAndSettle();
    final stage = find.byKey(const ValueKey('depth-stage'));
    expect(stage, findsOneWidget);
    // Full-bleed while the panel is closed.
    expect(tester.getSize(stage).width, 1120);
    await tester.tap(
      find.byKey(const ValueKey('theme-rail-button')).hitTestable(),
    );
    await tester.pumpAndSettle();
    final bounds = tester.getRect(stage);
    final card = tester.getRect(find.byKey(const ValueKey('theme-paper')));
    expect(bounds.right, lessThan(card.left - 12));
    // The panel lists the paper sheet and its two leaning siblings.
    for (final id in ['theme-paper', 'theme-depthLeft', 'theme-depthRight']) {
      expect(find.byKey(ValueKey(id)), findsOneWidget);
    }
    // The split-layout scene thumbnails paint without a hitch.
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'leaning placard lists the album line under the artist when the track has one',
    (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      const track = StudioTrack(
        id: 'cloud:301',
        title: '天下',
        artist: '张杰',
        album: '最接近天堂的地方',
      );
      final studio = await openScene(
        tester,
        scene: LyricScene.depthLeft,
        track: track,
      );
      addTearDown(studio.dispose);
      final info = find.byKey(const ValueKey('depth-info'));
      expect(info, findsOneWidget);
      Finder text(String key) =>
          find.descendant(of: info, matching: find.byKey(ValueKey(key)));
      expect(tester.widget<Text>(text('depth-info-title')).data, '天下');
      expect(tester.widget<Text>(text('depth-info-credit')).data, '张杰');
      expect(
        tester.widget<Text>(text('depth-info-album')).data,
        '最接近天堂的地方',
      );
      final sleeve = find.descendant(
        of: info,
        matching: find.byKey(const ValueKey('depth-info-sleeve')),
      );
      final cover = find.descendant(of: info, matching: find.byType(RecordArt));
      expect(cover, findsOneWidget);
      final sleeveCentre = tester.getCenter(sleeve);
      final titleCentre = tester.getCenter(text('depth-info-title'));
      final creditCentre = tester.getCenter(text('depth-info-credit'));
      final albumCentre = tester.getCenter(text('depth-info-album'));
      expect(titleCentre.dy, greaterThan(sleeveCentre.dy));
      expect(creditCentre.dy, greaterThan(titleCentre.dy));
      expect(albumCentre.dy, greaterThan(creditCentre.dy));
      expect(titleCentre.dx, closeTo(sleeveCentre.dx, 1.5));
      expect(creditCentre.dx, closeTo(sleeveCentre.dx, 1.5));
      expect(albumCentre.dx, closeTo(sleeveCentre.dx, 1.5));
      final stage = tester.getRect(find.byKey(const ValueKey('depth-stage')));
      expect(
        projectedBounds(tester, text('depth-info-album')).bottom,
        lessThanOrEqualTo(stage.bottom),
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('book spread stays tidy on a phone portrait screen', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    // 右倾 on a phone: sleeve page on the left half, lyric page on the right
    // half; the long near line below the focus must still fit its page.
    const phoneLrc = '''
[00:00]夜色中
[00:03]风吹过耳边把心事都吹散
[00:06]月光落在肩上
''';
    final studio = await openScene(
      tester,
      scene: LyricScene.depthRight,
      lrc: phoneLrc,
      position: const Duration(milliseconds: 1500),
      size: const Size(390, 844),
      platform: TargetPlatform.android,
    );
    addTearDown(studio.dispose);
    final stage = tester.getRect(find.byKey(const ValueKey('depth-stage')));
    expect(stage.size, const Size(390, 844));
    final info = find.byKey(const ValueKey('depth-info'));
    expect(info, findsOneWidget);
    final fold = stage.center.dx;
    // 右倾: the sleeve page fills the left half, ending at the centre spine.
    final infoBounds = projectedBounds(tester, info);
    expect(infoBounds.left, greaterThanOrEqualTo(stage.left - 1));
    expect(infoBounds.right, lessThanOrEqualTo(fold + 1));
    final cover = find.descendant(of: info, matching: find.byType(RecordArt));
    final coverBounds = projectedBounds(tester, cover);
    expect(coverBounds.width, greaterThan(80));
    expect(coverBounds.left, greaterThanOrEqualTo(stage.left - 1));
    expect(coverBounds.right, lessThanOrEqualTo(fold + 1));
    expect(coverBounds.width, lessThan(coverBounds.height));
    final title = find.descendant(
      of: info,
      matching: find.byKey(const ValueKey('depth-info-title')),
    );
    final credit = find.descendant(
      of: info,
      matching: find.byKey(const ValueKey('depth-info-credit')),
    );
    expect(tester.getCenter(cover).dx, lessThan(fold));
    expect(tester.getCenter(title).dx, lessThan(fold));
    expect(tester.getCenter(credit).dx, lessThan(fold));
    expect(
      tester.getCenter(credit).dy,
      greaterThan(tester.getCenter(title).dy),
    );
    // The focused line pivots about the right flank's centre edge: its padded
    // slot centre lands at the perspective projection of that local point.
    const uShare = .515;
    final lw = stage.width * .5;
    final centreOffset =
        uShare * lw * math.cos(_bookYaw) / (1 - _bookDepth * uShare);
    expect(tester.getCenter(slot(0)).dx, closeTo(fold + centreOffset, 1.5));
    // The long near line below the focus (d = +1) stays inside the right
    // page — never clipped at the spine nor spilling onto the sleeve page.
    final nearLine = find.text('风吹过耳边把心事都吹散');
    expect(nearLine, findsOneWidget);
    final nearBounds = projectedBounds(tester, nearLine);
    expect(
      nearBounds.left,
      greaterThanOrEqualTo(fold - 2),
      reason: 'near line is clipped at the spine',
    );
    expect(nearBounds.right, lessThanOrEqualTo(stage.right + .5));
    expect(nearBounds.top, greaterThanOrEqualTo(stage.top - .5));
    expect(nearBounds.bottom, lessThanOrEqualTo(stage.bottom + .5));
    expect(nearBounds.right - nearBounds.left, lessThan(lw));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a word-timed lyric keeps one karaoke band instead of wrapping a ghost glyph',
    (tester) async {
      final previousFont = Appearance.activeFont;
      addTearDown(() => Appearance.activeFont = previousFont);
      if (Platform.isWindows) {
        // Real glyph advances reproduce the sub-pixel width rounding of the
        // original ghost: 426.71994 laid out against a 426.72-wide paragraph.
        Appearance.activeFont = 'Microsoft YaHei';
        await tester.runAsync(() async {
          final fonts = '${Platform.environment['SystemRoot']}\\Fonts';
          final loader = FontLoader('Microsoft YaHei');
          for (final name in ['msyh.ttc', 'msyhbd.ttc']) {
            final file = File('$fonts/$name');
            if (file.existsSync()) {
              loader.addFont(file.readAsBytes().then(ByteData.sublistView));
            }
          }
          await loader.load();
        });
      }
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures();
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final studio = await openScene(
        tester,
        scene: LyricScene.paper,
        lrc: _wordTimedLrc,
        position: const Duration(milliseconds: 1300),
        size: const Size(1280, 800),
      );
      addTearDown(studio.dispose);

      final sweep = find.byKey(const ValueKey('karaoke-sweep-paint'));
      expect(sweep, findsOneWidget);
      expect(find.byKey(const ValueKey('word-timed-lyric')), findsOneWidget);
      final dynamic painter = tester.widget<CustomPaint>(sweep).painter;
      final dynamic cache = painter.cache;
      final layout = tester.getSize(sweep);
      // The old exact-width layout wrapped the last glyph ("伤") into a
      // second, centred band that painted as a ghost over the row below.
      expect((cache.bands as List).length, 1);
      expect(cache.logicalHeight, closeTo(layout.height, .5));
      // The final glyph's lit box stays on the single row.
      final dynamic lastSeg =
          ((cache.bands as List).single.segments as List).last;
      expect(lastSeg.right, lessThanOrEqualTo(layout.width + .5));
      expect(lastSeg.bottom, lessThanOrEqualTo(layout.height + .5));
      await tester.pumpWidget(const SizedBox());
    },
  );
}