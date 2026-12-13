import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/design.dart';
import 'package:aonia/ui/record_widgets.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';

const _tracks = [
  StudioTrack(id: 'cloud:201', title: '沿着海岸线', artist: '潮汐录音室'),
  StudioTrack(
    id: 'cloud:202',
    title: '夏日散步 · 不远处的灯塔和听得见潮汐的房间 (Acoustic Session 2026)',
    artist: '青蓝与海岸乐队 / 城市的另一边',
    mvId: '902',
    duration: Duration(minutes: 3, seconds: 21),
  ),
  StudioTrack(id: 'cloud:203', title: '风的旅人', artist: '山海'),
];

Finder _key(String name) => find.byKey(ValueKey(name));
Finder _at(int index, String child) =>
    find.descendant(of: _key('row-$index'), matching: _key(child));

Future<StudioController> _start(
  WidgetTester tester, {
  double width = 1040,
  bool compact = false,
  bool reduced = false,
}) async {
  final studio = StudioController(TestStudio());
  addTearDown(studio.dispose);
  await studio.play(_tracks.first, _tracks);
  await tester.binding.setSurfaceSize(Size(width, 510));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    CupertinoApp(
      theme: CupertinoThemeData(
        brightness: compact ? Brightness.dark : Brightness.light,
      ),
      home: MediaQuery(
        data: MediaQueryData(
          disableAnimations: reduced,
          textScaler: TextScaler.linear(compact ? 1.45 : 1),
        ),
        child: ListenableBuilder(
          listenable: studio,
          builder: (_, _) => Column(
            children: [
              for (final (i, track) in _tracks.indexed)
                TrackRow(
                  key: ValueKey('row-$i'),
                  track: track,
                  studio: studio,
                  order: i,
                  numbered: true,
                  compact: compact,
                  playlist: _tracks,
                ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return studio;
}

void main() {
  for (final compact in [false, true]) {
    testWidgets('active and hover fills stay separate, compact=$compact', (
      tester,
    ) async {
      final studio = await _start(
        tester,
        width: compact ? 340 : 1040,
        compact: compact,
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      final title = find.text(_tracks[1].title);
      final titleStart = tester.getRect(title);
      Color? titleColor() =>
          DefaultTextStyle.of(tester.element(title)).style.color;
      final normalColor = titleColor();
      Transform cover() => tester.widget<Transform>(_at(1, 'track-cover'));
      expect(cover().transform.isIdentity(), isTrue);
      final tool = _key('heart-cloud:202');
      final toolStart = tester.getRect(tool);
      final active = _at(0, 'track-surface');
      final hovered = _at(1, 'track-surface');
      List<Color> colors(Finder target) {
        final decoration =
            tester.widget<AnimatedContainer>(target).decoration!
                as BoxDecoration;
        return (decoration.gradient! as LinearGradient).colors;
      }

      for (final i in [1, 0, 2, 1, 2, 0, 1]) {
        await mouse.moveTo(tester.getCenter(_key('track-${_tracks[i].id}')));
        await tester.pump(const Duration(milliseconds: 23));
        expect(tester.getRect(title), titleStart);
        expect(tester.getRect(tool), toolStart);
        expect(
          tester.getRect(hovered).top - tester.getRect(active).bottom,
          greaterThanOrEqualTo(compact ? 4 : 6),
        );
      }
      await tester.pumpAndSettle();
      final paletteHere = palette(tester.element(hovered));
      expect(colors(active).first.withValues(alpha: 1), paletteHere.accent);
      expect(colors(hovered).first.withValues(alpha: 1), paletteHere.ink);
      expect(colors(hovered).first.a, greaterThan(0));
      expect(cover().transform.getMaxScaleOnAxis(), greaterThan(1.06));
      expect(cover().transform.getTranslation().y, lessThan(0));
      expect(cover().transformHitTests, isFalse);
      expect(tester.widget<RoundTool>(tool).color, paletteHere.ink);
      expect(titleColor(), isNot(normalColor));
      expect(tester.getSize(_at(0, 'track-marker')).height, greaterThan(0));
      expect(tester.getSize(_at(1, 'track-marker')).height, 0);
      expect(_at(0, 'playing-meter'), findsOneWidget);
      expect(_at(1, 'number-play'), findsOneWidget);
      expect(tester.widget<Text>(title).overflow, TextOverflow.ellipsis);
      await mouse.moveTo(tester.getCenter(tool));
      await tester.pumpAndSettle();
      expect(_at(1, 'number-play'), findsOneWidget);
      await mouse.moveTo(const Offset(20, 475));
      await tester.pumpAndSettle();
      expect(colors(hovered).first.a, 0);
      expect(cover().transform.isIdentity(), isTrue);
      expect(tester.widget<RoundTool>(tool).color, paletteHere.muted);
      expect(titleColor(), normalColor);
      expect(colors(active).first.a, greaterThan(0));
      expect(_key('number-play'), findsNothing);
      expect(studio.current?.id, _tracks.first.id);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('selection transfers on playback and respects reduced motion', (
    tester,
  ) async {
    final studio = await _start(tester, reduced: true);
    final next = _key('track-cloud:202');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(next));
    addTearDown(mouse.removePointer);
    await tester.pumpAndSettle();
    expect(
      tester.widget<AnimatedContainer>(_at(1, 'track-surface')).duration,
      Duration.zero,
    );
    expect(
      tester.widget<Transform>(_at(1, 'track-cover')).transform.isIdentity(),
      isTrue,
    );
    await tester.tapAt(tester.getTopLeft(next) + const Offset(73, 30));
    await tester.pumpAndSettle();
    expect(studio.current?.id, _tracks[1].id);
    expect(tester.getSize(_at(0, 'track-marker')).height, 0);
    expect(tester.getSize(_at(1, 'track-marker')).height, greaterThan(0));
    expect(
      tester.widget<Icon>(_at(1, 'number-play')).icon,
      CupertinoIcons.pause_fill,
    );
    await studio.togglePlayback();
    await tester.pumpAndSettle();
    expect(
      tester.widget<Icon>(_at(1, 'number-play')).icon,
      CupertinoIcons.play_fill,
    );
    expect(tester.takeException(), isNull);
  });
}
