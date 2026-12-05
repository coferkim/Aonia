import 'package:aonia/studio/lyrics.dart';
import 'package:aonia/ui/lyric_view.dart';
import 'package:aonia/ui/player_ambience.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'ambience is subtle, does not move hit targets and stops when hidden',
    (tester) async {
      final lines = [
        for (var index = 0; index < 12; index++)
          LyricLine(Duration(seconds: index), '歌词 $index'),
      ];
      int? sought;
      Widget view({
        bool playing = true,
        bool quiet = false,
        bool visible = true,
      }) => CupertinoApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: quiet),
          child: TickerMode(
            enabled: visible,
            child: Center(
              child: SizedBox(
                width: 420,
                height: 360,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PlayerAmbience(playing: playing),
                    SyncedLyrics(
                      lines: lines,
                      active: 3,
                      playing: playing,
                      onSeek: (index) => sought = index,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      final drift = find.byKey(const ValueKey('lyrics-ambient-drift'));
      final wave = find.byKey(const ValueKey(('player-wave', 0)));
      final topWave = find.byKey(const ValueKey(('player-wave-top', 0)));
      Offset offset(Finder finder) {
        final matrix = tester.widget<Transform>(finder).transform;
        return Offset(matrix.entry(0, 3), matrix.entry(1, 3));
      }

      await tester.pumpWidget(view());
      await tester.pump(const Duration(seconds: 3));
      final moving = offset(drift);
      expect(moving.distance, inExclusiveRange(.2, 1.1));
      final water = offset(wave);
      expect(water.dx, inExclusiveRange(8.0, 14.0));
      expect(topWave, findsOneWidget);
      for (final index in [1, 2]) {
        expect(find.byKey(ValueKey(('player-wave', index))), findsOneWidget);
        expect(
          find.byKey(ValueKey(('player-wave-top', index))),
          findsOneWidget,
        );
      }
      expect(tester.widget<Transform>(drift).transformHitTests, isFalse);

      final cursor = await tester.createGesture(kind: PointerDeviceKind.mouse);
      final line = find.byKey(const ValueKey('lyric-3'));
      await cursor.addPointer(location: tester.getCenter(line));
      await tester.pump();
      final hovered = offset(drift);
      await tester.pump(const Duration(milliseconds: 720));
      expect(offset(drift), hovered);
      expect(offset(wave), isNot(water));
      await tester.tap(line);
      expect(sought, 3);

      await cursor.removePointer();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(offset(drift), isNot(hovered));
      await tester.pumpWidget(view(visible: false));
      final hidden = (offset(drift), offset(wave));
      await tester.pump(const Duration(seconds: 4));
      expect((offset(drift), offset(wave)), hidden);
      await tester.pumpWidget(view(playing: false));
      await tester.pump(const Duration(seconds: 3));
      expect((offset(drift), offset(wave)), hidden);
      await tester.pumpWidget(view(quiet: true));
      final reduced = (offset(drift), offset(wave));
      expect(reduced.$1, Offset.zero);
      await tester.pump(const Duration(seconds: 3));
      expect((offset(drift), offset(wave)), reduced);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    },
  );
}
