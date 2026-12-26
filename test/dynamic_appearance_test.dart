import 'dart:ui' as ui;

import 'package:aonia/ui/album_backdrop.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/design.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dynamic scenes share the same playback and backdrop policy', () {
    expect(LyricScene.values.where((s) => s.isDynamic), [
      LyricScene.orbit,
      LyricScene.chat,
    ]);
    for (final scene in LyricScene.values) {
      expect(scene.background != null, scene.isDynamic);
    }
  });

  testWidgets(
    'artwork drifts gently even while paused without snapping on toggle or calm mode',
    (tester) async {
      const key = ValueKey('dynamic-backdrop-motion');
      Widget app({
        bool playing = true,
        bool calm = false,
        bool dynamicScene = true,
      }) => CupertinoApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: calm),
          child: AlbumBackdrop(
            art: null,
            focus: true,
            playing: playing,
            illustrated: dynamicScene,
            artwork: const ColoredBox(color: Color(0xff456789)),
          ),
        ),
      );
      Offset location() =>
          tester.widget<FractionalTranslation>(find.byKey(key)).translation;
      await tester.pumpWidget(app());
      final start = location();
      await tester.pump(const Duration(seconds: 3));
      final shifted = location();
      expect(shifted, isNot(start));
      expect(shifted.dx.abs(), lessThan(.02));
      expect(shifted.dy.abs(), lessThan(.02));
      await tester.pumpWidget(app(playing: false));
      // Pausing keeps the ambient backdrop alive without snapping back to origin.
      expect(location(), shifted);
      await tester.pump(const Duration(seconds: 4));
      final pausedDrift = location();
      expect(pausedDrift, isNot(shifted));
      await tester.pumpWidget(app());
      expect(location(), pausedDrift);
      await tester.pump(const Duration(seconds: 2));
      expect(location(), isNot(pausedDrift));
      await tester.pumpWidget(app(calm: true));
      expect(find.byKey(key), findsNothing);
      await tester.pumpWidget(app(dynamicScene: false));
      expect(find.byKey(key), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'classic and dual-line lyric backdrops use a softly blurred cover',
    (tester) async {
      await tester.pumpWidget(
        const CupertinoApp(
          home: AlbumBackdrop(
            art: null,
            focus: true,
            illustrated: true,
            blurArtwork: true,
            artwork: ColoredBox(color: Color(0xff456789)),
          ),
        ),
      );
      await tester.pump();
      final blur = tester.widget<ImageFiltered>(
        find.byKey(const ValueKey('lyric-cover-backdrop-blur')),
      );
      expect(blur.enabled, isTrue);
      expect(blur.imageFilter, isA<ui.ImageFilter>());
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'body fits the actual pane on phones, desktops and ultrawide displays',
    (tester) async {
      const item = ValueKey('pane');
      for (final width in [360.0, 920.0, 1024.0, 1320.0, 1668.0, 3200.0]) {
        await tester.binding.setSurfaceSize(Size(width + 252, 800));
        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: Padding(
              padding: EdgeInsets.only(left: 252),
              child: Align(
                alignment: Alignment.topCenter,
                child: PageBody(child: SizedBox.expand(key: item)),
              ),
            ),
          ),
        );
        final rect = tester.getRect(find.byKey(item));
        expect(rect.center.dx, closeTo(252 + width / 2, .01));
        if (width <= 920) {
          expect(rect.width, width);
        } else if (width <= 1126) {
          expect(rect.width, closeTo(920, .01));
        } else {
          // Include the 32 logical pixels inside the toolbar / list.
          expect((rect.left - 252 + 32) / width, closeTo(.12, .001));
          expect((width + 252 - rect.right + 32) / width, closeTo(.12, .001));
        }
      }
      await tester.binding.setSurfaceSize(null);
    },
  );

  test('selected tab labels stay legible with extreme custom colors', () {
    for (final dark in [true, false]) {
      for (final high in [true, false]) {
        for (final rgb in [
          0,
          0xffffff,
          0xf40000,
          0x00ffaa,
          0x777777,
          0x163c89,
        ]) {
          final c = StudioPalette(dark, high, StudioTint.rose, rgb);
          final lum = [
            c.tabFill.computeLuminance(),
            c.tabLabel.computeLuminance(),
          ]..sort();
          expect(
            (lum.last + .05) / (lum.first + .05),
            greaterThanOrEqualTo(4.5),
          );
        }
      }
    }
  });
}
