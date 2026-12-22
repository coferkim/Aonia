import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/full_player.dart';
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
const _longLrc =
    '''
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

Matrix4 poseMatrix(double yaw, double roll, double persp) => Matrix4.identity()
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
      for (final scene in [LyricScene.paper]) {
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
      expect(look.classicTilt, isFalse);
      look.setClassicTilt(true);
      await look.settled;
      final restoredTilt = Appearance(directory: root);
      addTearDown(restoredTilt.dispose);
      await restoredTilt.restore();
      expect(restoredTilt.classicTilt, isTrue);

      expect(LyricScene.paper.label, '纸面歌词');
      expect(LyricScene.values.where((scene) => scene.immersive), [
        LyricScene.orbit,
        LyricScene.chat,
        LyricScene.paper,
        LyricScene.snow,
      ]);
      expect(LyricScene.classic.index, 0);
      expect(LyricScene.focus.index, 1);
      expect(LyricScene.orbit.index, 2);
      expect(LyricScene.chat.index, 3);
      expect(LyricScene.paper.index, 4);

      // Legacy `depth3d` opens as 纸面歌词; retired `depthLeft`/`depthRight` migrate to 逐行.
      final legacy = await Directory.systemTemp.createTemp('aonia-legacy-');
      addTearDown(() => legacy.delete(recursive: true));
      await File.fromUri(legacy.uri.resolve('appearance.json'))
          .writeAsString('{"lyricScene":"depth3d","focusLyrics":true}');
      final migrated = Appearance(directory: legacy);
      addTearDown(migrated.dispose);
      await migrated.restore();
      expect(migrated.lyricScene, LyricScene.paper);

      for (final retired in ['depthLeft', 'depthRight']) {
        await File.fromUri(legacy.uri.resolve('appearance.json'))
            .writeAsString('{"lyricScene":"$retired"}');
        final migratedClassic = Appearance(directory: legacy);
        addTearDown(migratedClassic.dispose);
        await migratedClassic.restore();
        expect(migratedClassic.lyricScene, LyricScene.classic);
        expect(migratedClassic.classicTilt, isFalse);
      }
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
    Appearance? appearance,
  }) async {
    debugDefaultTargetPlatformOverride = platform;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final look = (appearance ?? Appearance())..lyricScene = scene;
    addTearDown(look.dispose);
    final backend = TestStudio()..readLyrics = (_) async => lrc;
    final studio = StudioController(backend);
    final song = track ?? fixtureTracks.first;
    await studio.play(
      song,
      track == null ? fixtureTracks : [song, ...fixtureTracks],
    );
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
        find
            .descendant(of: slot(i), matching: find.byType(ImageFiltered))
            .first,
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
      double height(String text) =>
          tester.getRect(find.text(text).first).height;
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
      final frozen = matrix.toList();
      backend.output.positions.add(const Duration(milliseconds: 5390));
      await tester.pump(const Duration(milliseconds: 100));
      expect(planeMatrix(tester).storage, orderedEquals(frozen));
      // The tilt folds the lens strength into the projected (3,2) entry.
      expect(matrix[11], closeTo((1.32 / 720) * math.cos(.6), 5e-4));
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

  testWidgets('纸面歌词 snap and drop the blur when animations are disabled', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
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
  });

  test(
    'classic glow and margin survive restart independently of orbit',
    () async {
      final root = await Directory.systemTemp.createTemp('aonia-insets-');
      addTearDown(() => root.delete(recursive: true));
      final look = Appearance(directory: root);
      addTearDown(look.dispose);
      expect(look.classicGlow, isTrue);
      expect(look.classicMargin, 0);
      look.setClassicMargin(64, persist: false);
      look.setClassicMargin(64);
      look.setClassicGlow(false);
      look.setClassicTilt(true);
      await look.settled;
      final next = Appearance(directory: root);
      addTearDown(next.dispose);
      await next.restore();
      expect(next.classicMargin, 64);
      expect(next.classicGlow, isFalse);
      expect(next.orbitGlow, isTrue);
      expect(next.classicTilt, isTrue);
    },
  );

  for (final size in const [
    Size(320, 650),
    Size(568, 320),
    Size(844, 390),
    Size(1280, 800),
  ]) {
    testWidgets(
      'classic 3D keeps the whole line inside the right margin at $size',
      (tester) async {
        final look = Appearance()
          ..classicTilt = true
          ..classicMargin = 38
          ..classicGlow = false;
        final studio = await openScene(
          tester,
          scene: LyricScene.classic,
          size: size,
          appearance: look,
          platform: TargetPlatform.android,
          lrc: _longLrc,
          position: const Duration(milliseconds: 500),
        );
        addTearDown(studio.dispose);
        final lane = tester.getRect(
          find.byKey(const ValueKey('classic-lyric-lane')),
        );
        final title = find.text(_longLine);
        expect(title, findsOneWidget);
        final actual = projectedBounds(tester, title);
        expect(actual.right, lessThanOrEqualTo(lane.right - 38 + .5));
        expect(actual.left, greaterThanOrEqualTo(lane.left - .5));
        final style = DefaultTextStyle.of(tester.element(title)).style;
        expect(style.shadows, isEmpty);
        final sleeve = find.byKey(const ValueKey('classic-tilt-cover'));
        expect(sleeve, findsOneWidget);
        final cover = tester.widget<Transform>(
          find.descendant(of: sleeve, matching: find.byType(Transform)).first,
        );
        final lyrics = tester.widget<Transform>(
          find
              .descendant(
                of: find.byKey(const ValueKey('classic-tilt-3d')),
                matching: find.byType(Transform),
              )
              .first,
        );
        // Left cover recedes towards the right. Lyrics recede towards the left.
        expect(cover.transform.entry(3, 0), greaterThan(0));
        expect(lyrics.transform.entry(3, 0), lessThan(0));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'the glow toggle invalidates a paused word sweep without changing its color',
    (tester) async {
      final look = Appearance();
      final studio = await openScene(
        tester,
        scene: LyricScene.classic,
        appearance: look,
        lrc: _wordTimedLrc,
        position: const Duration(milliseconds: 1000),
      );
      addTearDown(studio.dispose);
      dynamic sweep() => tester
          .widget<CustomPaint>(
            find.byKey(const ValueKey('karaoke-sweep-paint')),
          )
          .painter;
      await studio.backend.output.pause();
      await tester.pumpAndSettle();
      final dynamic old = sweep();
      expect(old.litShadows, isNotEmpty);
      look.setClassicGlow(false);
      await tester.pumpAndSettle();
      final dynamic current = sweep();
      expect(current.litShadows, isEmpty);
      expect(current.litColor, old.litColor);
      expect(current.shouldRepaint(old), isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    '逐行 exposes optional 3D倾斜 toggle (off by default) without replacing SyncedLyrics',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1120, 720);
      addTearDown(tester.view.reset);

      final look = Appearance();
      addTearDown(look.dispose);
      expect(look.lyricScene, LyricScene.classic);
      expect(look.classicTilt, isFalse);

      final backend = TestStudio();
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.play(fixtureTracks[1], fixtureTracks);

      late BuildContext host;
      await tester.pumpWidget(
        AppearanceScope(
          appearance: look,
          child: CupertinoApp(
            home: Builder(
              builder: (context) {
                host = context;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      unawaited(openFullPlayer(host, studio));
      await tester.pumpAndSettle();

      // Default off: classic lyrics render flat with no 3D tilt wrapper.
      expect(find.byKey(const ValueKey('lyrics-lines')), findsOneWidget);
      expect(find.byKey(const ValueKey('classic-tilt-3d')), findsNothing);

      // Open theme panel and enable 3D倾斜 chip directly inside 逐行 options.
      await tester.tap(
        find.byKey(const ValueKey('theme-rail-button')).hitTestable(),
      );
      await tester.pumpAndSettle();
      final tiltChip = find.byKey(const ValueKey('classic-tilt'));
      expect(tiltChip, findsOneWidget);
      await tester.tap(tiltChip);
      await tester.pumpAndSettle();

      expect(look.classicTilt, isTrue);
      await tester.tap(find.byKey(const ValueKey('classic-glow')));
      await tester.pumpAndSettle();
      expect(look.classicGlow, isFalse);
      await tester.tap(find.byKey(const ValueKey('classic-margin')));
      await tester.pumpAndSettle();
      final slider = find.byKey(const ValueKey('classic-margin-slider'));
      await tester.ensureVisible(slider);
      await tester.pumpAndSettle();
      await tester.tap(slider);
      await tester.pumpAndSettle();
      expect(look.classicMargin, 60);
      await tester.drag(slider, const Offset(45, 0));
      await tester.pumpAndSettle();
      expect(look.classicMargin, greaterThan(60));
      await tester.tap(find.byKey(const ValueKey('classic-margin-reset')));
      await tester.pumpAndSettle();
      expect(look.classicMargin, 0);
      expect(find.byKey(const ValueKey('classic-tilt-3d')), findsOneWidget);
      expect(find.byKey(const ValueKey('classic-tilt-cover')), findsOneWidget);
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey('classic-tilt-3d')),
          matching: find.byType(ClipRect),
        ),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('lyrics-lines')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final scene in [LyricScene.paper]) {
    testWidgets(
      '${scene.name}: an over-long lyric stays cleanly inside the stage',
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
        final stage = tester.getRect(find.byKey(const ValueKey('depth-stage')));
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
          final fold = stage.center.dx;
          final infoBounds = projectedBounds(
            tester,
            find.byKey(const ValueKey('depth-info')),
          );
          expect(
            bounds.left,
            greaterThanOrEqualTo(fold - .5),
            reason: '右倾 long line runs across the spine onto the sleeve',
          );
          expect(infoBounds.left, greaterThanOrEqualTo(stage.left - .5));
          expect(infoBounds.right, lessThanOrEqualTo(fold + .5));
        }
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
    // The panel shows the 5 active themes with equal card widths.
    for (final id in [
      'theme-classic',
      'theme-focus',
      'theme-orbit',
      'theme-chat',
      'theme-paper',
    ]) {
      expect(find.byKey(ValueKey(id)), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('theme-depthLeft')), findsNothing);
    expect(find.byKey(const ValueKey('theme-depthRight')), findsNothing);
    expect(
      tester.getSize(find.byKey(const ValueKey('theme-paper'))).width,
      closeTo(
        tester.getSize(find.byKey(const ValueKey('theme-classic'))).width,
        .5,
      ),
    );
    // The split-layout scene thumbnails paint without a hitch.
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
