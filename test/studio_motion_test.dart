import 'dart:io';

import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/design.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';
import 'widget_test.dart' show launch, tapKey, keyed;

void main() {
  test(
    'studio preferences round trip without modifying other options',
    () async {
      final storage = await Directory.systemTemp.createTemp('studio-motion-');
      addTearDown(() async => storage.delete(recursive: true));
      final first = Appearance(directory: storage);
      first.setFocusLyrics(true);
      first.setReduceMotion(true);
      first.setRgb(0x345aaa);
      await first.settled;
      first.dispose();
      final second = Appearance(directory: storage);
      addTearDown(second.dispose);
      await second.restore();
      expect(second.focusLyrics, isTrue);
      expect(second.reduceMotion, isTrue);
      expect(second.rgb, 0x345aaa);
    },
  );

  testWidgets('desktop keyboard opens search directly from the workspace', (
    tester,
  ) async {
    await launch(tester, TestStudio(), size: const Size(1180, 760));
    await tester.sendKeyEvent(LogicalKeyboardKey.f3);
    await tester.pumpAndSettle();
    expect(keyed('search-input').hitTestable(), findsOneWidget);
    await tapKey(tester, 'nav-0');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(keyed('search-input').hitTestable(), findsOneWidget);
    await tester.enterText(keyed('search-input'), '海岸');
    expect(find.text('海岸'), findsOneWidget);
  });

  testWidgets(
    'motion override can be changed live, with no delayed sheet entry',
    (tester) async {
      await launch(tester, TestStudio(), size: const Size(1180, 800));
      await tapKey(tester, 'app-settings');
      await tester.ensureVisible(keyed('reduce-motion'));
      await tapKey(tester, 'reduce-motion');
      expect(quiet(tester.element(keyed('reduce-motion'))), isTrue);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tapKey(tester, 'track-cloud:101');
      await tester.tap(keyed('open-player'));
      await tester.pump();
      await tester.pump();
      final transform = tester.widget<Transform>(keyed('player-arrival'));
      expect(transform.transform.getTranslation().y, 0);
      expect(keyed('close-sheet').hitTestable(), findsOneWidget);
    },
  );

  testWidgets('interrupting the sheet restores exactly one live dock', (
    tester,
  ) async {
    await launch(tester, TestStudio(), size: const Size(1180, 760));
    await tapKey(tester, 'track-cloud:101');
    await tester.tap(keyed('open-player'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final transform = tester.widget<Transform>(keyed('player-arrival'));
    expect(transform.transform.getTranslation().y, greaterThan(0));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(keyed('mini-glass'), findsOneWidget);
    await tapKey(tester, 'open-player');
    expect(keyed('close-sheet').hitTestable(), findsOneWidget);
    await tapKey(tester, 'close-sheet');
    expect(keyed('mini-play').hitTestable(), findsOneWidget);
  });
}
