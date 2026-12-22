import 'dart:convert';
import 'dart:io';

import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/appearance_page.dart';
import 'package:aonia/ui/design.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Directory> scratch() async {
    final directory = await Directory.systemTemp.createTemp('aonia-fonts-');
    addTearDown(() => directory.delete(recursive: true));
    return directory;
  }

  test('packaged families are present, licensed and restored without importing', () async {
    final folder = await scratch();
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final font in BuiltInFont.values) {
      final entry = manifest.singleWhere(
        (entry) => entry['family'] == font.family,
      );
      final asset = entry['fonts'].single['asset'] as String;
      final bytes = await rootBundle.load(asset);
      expect(bytes.getUint32(0), 0x00010000);
      final license = await rootBundle.loadString(
        'assets/fonts/OFL-${font == BuiltInFont.maiyuan ? 'Maiyuan' : 'Serif'}.txt',
      );
      expect(license, contains('SIL OPEN FONT LICENSE'));
      final before = Appearance(directory: folder)..selectFont(font);
      await before.settled;
      before.dispose();
      final after = Appearance(directory: folder);
      await after.restore();
      expect(after.fontId, font.id);
      expect(after.fontName, font.label);
      expect(after.fontFamily, font.family);
      expect(await Appearance.loadFont(font.id), font.family);
      expect(
        await Directory.fromUri(folder.uri.resolve('fonts/')).exists(),
        isFalse,
      );
      after.dispose();
    }
  });

  test(
    'system default replaces auto-saved Maiyuan once and honors later choices',
    () async {
      final folder = await scratch();
      final store = File.fromUri(folder.uri.resolve('appearance.json'));
      final look = Appearance(directory: folder);
      addTearDown(look.dispose);
      expect(look.fontFamily, isNull);
      await store.writeAsString(jsonEncode({'fontId': 'Maiyuan'}));
      await look.restore();
      expect(look.fontFamily, isNull);
      look.selectFont(BuiltInFont.maiyuan);
      await look.settled;
      final restored = Appearance(directory: folder);
      addTearDown(restored.dispose);
      await restored.restore();
      expect(restored.fontFamily, BuiltInFont.maiyuan.family);
    },
  );

  test(
    'a legacy import remains selectable across a switch and restart',
    () async {
      final folder = await scratch();
      final store = File.fromUri(folder.uri.resolve('appearance.json'));
      final before = Appearance(directory: folder);
      final font = await rootBundle.load(
        'packages/cupertino_icons/assets/CupertinoIcons.ttf',
      );
      await before.importFont(
        font.buffer.asUint8List(font.offsetInBytes, font.lengthInBytes),
        'mine.ttf',
      );
      final id = before.fontId;
      await before.settled;
      before.dispose();
      await store.writeAsString(
        jsonEncode({'fontId': id, 'fontName': 'mine.ttf'}),
      );
      final look = Appearance(directory: folder);
      await look.restore();
      expect(look.usingImportedFont, isTrue);
      look.selectFont(BuiltInFont.serif);
      expect(look.usingImportedFont, isFalse);
      await look.settled;
      look.dispose();
      final next = Appearance(directory: folder);
      await next.restore();
      expect(next.fontId, BuiltInFont.serif.id);
      expect(next.importedFontName, 'mine.ttf');
      await next.selectImportedFont();
      expect(next.fontId, id);
      next.resetFont();
      expect(next.fontFamily, isNull);
      await next.settled;
      next.dispose();
    },
  );

  for (final width in [320.0, 1240.0]) {
    testWidgets('preview and select each typeface at $width', (tester) async {
      tester.view.physicalSize = Size(width, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final before = Appearance.activeFont;
      addTearDown(() => Appearance.activeFont = before);
      final model = Appearance()..fontScale = width < 500 ? 1.3 : 1;
      addTearDown(model.dispose);
      await tester.pumpWidget(
        AppearanceScope(
          appearance: model,
          child: CupertinoApp(
            builder: (_, child) => ListenableBuilder(
              listenable: model,
              builder: (_, _) => ThemeTypography(model, child: child!),
            ),
            home: const AppearancePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final fonts = find.byKey(const ValueKey('font-maiyuan'));
      await tester.scrollUntilVisible(
        fonts,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('听见春天'), findsNWidgets(3));
      for (final font in [...BuiltInFont.values, null]) {
        final option = find.byKey(ValueKey('font-${font?.name ?? 'system'}'));
        final sample = find.descendant(of: option, matching: find.text('听见春天'));
        expect(
          tester.widget<Text>(sample).style!.fontFamily,
          font?.family ?? systemFace,
        );
        await tester.ensureVisible(option);
        await tester.pumpAndSettle();
        await tester.tap(option);
        await tester.pumpAndSettle();
        expect(model.fontId, font?.id);
        expect(Appearance.activeFont, font?.family);
        expect(tester.widget<SpringTap>(option).selected, isTrue);
        expect(tester.takeException(), isNull);
      }
    });
  }
}
