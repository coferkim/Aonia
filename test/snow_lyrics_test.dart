import 'dart:async';
import 'dart:io';

import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/lyrics.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/full_player.dart';
import 'package:aonia/ui/lyric_view.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';

class _LiveLook extends Appearance {
  @override
  void save() => notifyListeners();
}

const _track = StudioTrack(
  id: 'cloud:42',
  title: '等一场雪',
  artist: '北窗',
  duration: Duration(minutes: 3),
);

Finder _key(String key) => find.byKey(ValueKey(key));
Finder _row(int i) => find.byKey(ValueKey(('snow-row', i)));

Future<(_LiveLook, StudioController)> _open(
  WidgetTester tester, {
  bool calm = false,
  String? source,
  LyricScene scene = LyricScene.snow,
}) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.windows;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1280, 800);
  addTearDown(tester.view.reset);
  final look = _LiveLook()..lyricScene = scene;
  final backend = TestStudio()
    ..readLyrics = (_) async =>
        source ??
        List.generate(
          80,
          (i) => '[${i ~/ 60}:${(i % 60).toString().padLeft(2, '0')}]落雪 $i',
        ).join('\n');
  final studio = StudioController(backend);
  addTearDown(look.dispose);
  addTearDown(studio.dispose);
  await studio.play(_track, [_track]);
  backend.output.positions.add(const Duration(milliseconds: 8200));
  late BuildContext host;
  await tester.pumpWidget(
    AppearanceScope(
      appearance: look,
      child: CupertinoApp(
        theme: const CupertinoThemeData(brightness: Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: calm),
          child: child!,
        ),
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
  return (look, studio);
}

void main() {
  test(
    'snow effects persist independently of the old scene and typeface',
    () async {
      final dir = await Directory.systemTemp.createTemp('aonia-snow-');
      addTearDown(() => dir.delete(recursive: true));
      final stored = File.fromUri(dir.uri.resolve('appearance.json'));
      final original = Appearance(directory: dir);
      addTearDown(original.dispose);
      expect(original.fontId, BuiltInFont.maiyuan.id);
      await stored.writeAsString(
        '{"fontId":"SansSC","lyricScene":"classic","classicTilt":true}',
      );
      await original.restore();
      expect(original.fontName, '荆南麦圆体');
      expect(original.fontFamily, BuiltInFont.maiyuan.family);
      expect(original.lyricScene, LyricScene.classic);
      expect(original.snowBlur && original.snowflakes, isTrue);
      original.setLyricScene(LyricScene.snow);
      original.setSnowEffects(blur: false);
      await original.settled;
      final next = Appearance(directory: dir);
      addTearDown(next.dispose);
      await next.restore();
      expect(next.lyricScene, LyricScene.snow);
      expect(next.snowBlur, isFalse);
      expect(next.snowflakes, isTrue);
      expect(next.classicTilt, isTrue);
      next.setSnowEffects(flakes: false, blur: true);
      await next.settled;
      final restored = Appearance(directory: dir);
      addTearDown(restored.dispose);
      await restored.restore();
      expect(restored.snowBlur, isTrue);
      expect(restored.snowflakes, isFalse);
      expect(restored.orbitBlur, isTrue);
    },
  );

  testWidgets(
    'live snow controls keep the camera separate from flakes and angular blur',
    (tester) async {
      final (look, studio) = await _open(tester, scene: LyricScene.focus);
      await tester.tap(_key('theme-rail-button'));
      await tester.pumpAndSettle();
      await tester.tap(_key('theme-snow'));
      await tester.pumpAndSettle();
      expect(find.byType(SnowStage), findsOneWidget);
      expect(_key('stage-title'), findsNothing);
      expect(_key('snow-field'), findsOneWidget);
      expect(find.text(_track.title).evaluate().length, greaterThan(2));
      await tester.tap(_key('snow-blur'));
      await tester.pumpAndSettle();
      expect(look.snowBlur, isFalse);
      expect(_key('snow-field'), findsOneWidget);
      // One title in the stage and one in the visible transport.
      expect(find.text(_track.title), findsNWidgets(2));
      await tester.tap(_key('snow-flakes'));
      await tester.pumpAndSettle();
      expect(_key('snow-field'), findsNothing);
      await tester.tap(_key('snow-blur'));
      await tester.pumpAndSettle();
      expect(look.snowBlur, isTrue);
      expect(_key('snow-field'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      Matrix4 camera() =>
          tester.widget<Transform>(_key('snow-camera')).transform;
      final before = camera();
      await tester.pump(const Duration(milliseconds: 550));
      expect(camera(), isNot(before));
      await studio.togglePlayback();
      await tester.pumpAndSettle();
      final paused = camera();
      await tester.pump(const Duration(seconds: 2));
      expect(camera(), paused);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'centre credit stays above the rows and follows seeks without a backlog',
    (tester) async {
      final (_, studio) = await _open(tester);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 610));
      expect(
        CupertinoTheme.brightnessOf(tester.element(_key('snow-camera'))),
        Brightness.dark,
      );
      expect(tester.widget<Text>(_key('snow-title')).data, _track.title);
      expect(tester.widget<Text>(_key('snow-artist')).data, _track.artist);
      for (final size in const [
        Size(1536, 960),
        Size(720, 960),
        Size(360, 760),
        Size(568, 320),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        final top = tester.getCenter(_key('snow-title'));
        final artist = tester.getCenter(_key('snow-artist'));
        final current = tester.getCenter(_key('snow-active'));
        expect(top.dy, lessThan(artist.dy));
        expect(artist.dy, lessThan(tester.getCenter(_row(7)).dy));
        expect(current.dx, closeTo(size.width / 2, size.width * .07));
        expect(current.dy, closeTo(size.height * .53, size.height * .09));
        expect(tester.takeException(), isNull);
      }
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getCenter(_row(10)));
      await tester.pumpAndSettle();
      expect(studio.timeline.value.position, const Duration(seconds: 10));
      for (final target in [41, 66, 2, 25, 9]) {
        await studio.seek(Duration(seconds: target));
        await tester.pump();
        expect(
          find.descendant(of: _row(target), matching: _key('snow-active')),
          findsOneWidget,
        );
        final visible = find.byWidgetPredicate(
          (w) => w is Positioned && w.key is ValueKey<(String, int)>,
        );
        expect(visible.evaluate().length, lessThanOrEqualTo(12));
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'reduced motion keeps the text and translation but suppresses moving layers',
    (tester) async {
      final (_, studio) = await _open(
        tester,
        calm: true,
        source: encodeLyricSource(
          '[00:01]Snow\n[00:08]A very long line that needs to wrap without overlapping its neighbours\n[00:13]Home',
          '[00:08]等第一场雪落下',
        ),
      );
      expect(_key('snow-field'), findsNothing);
      expect(
        tester.widget<Transform>(_key('snow-camera')).transform,
        Matrix4.identity(),
      );
      expect(find.text('等第一场雪落下'), findsOneWidget);
      studio.toggleLyricTranslation();
      await tester.pump();
      expect(_key('snow-translation'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('untimed lyrics remain scrollable and retain the credit', (
    tester,
  ) async {
    await _open(tester, source: '没有时间戳的第一句\n没有时间戳的下一句');
    expect(find.byType(SyncedLyrics), findsOneWidget);
    expect(_key('snow-title'), findsOneWidget);
    expect(_key('snow-artist'), findsOneWidget);
    expect(_key('snow-field'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
