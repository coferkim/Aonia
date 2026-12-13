import 'dart:async';

import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/glass_popover.dart';
import 'package:aonia/ui/queue_modes.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

Future<BuildContext> _host(WidgetTester tester, {double textScale = 1}) async {
  late BuildContext context;
  await tester.pumpWidget(
    CupertinoApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Builder(
        builder: (c) {
          context = c;
          return const SizedBox.expand();
        },
      ),
    ),
  );
  return context;
}

void main() {
  testWidgets(
    'long queues open at current, support locating and keyboard selection',
    (tester) async {
      final studio = StudioController(TestStudio());
      addTearDown(studio.dispose);
      studio.queue = List.generate(
        120,
        (index) => StudioTrack(
          id: 'cloud:$index',
          title: '曲目 $index',
          artist: '歌手 $index',
          duration: const Duration(seconds: 210),
        ),
      );
      studio.current = studio.queue[88];
      final host = await _host(tester);
      unawaited(
        openQueuePopover(host, const Rect.fromLTWH(707, 521, 40, 40), studio),
      );
      await tester.pumpAndSettle();
      final list = _key('queue-popover-list');
      final current = _key('queue-entry-cloud:88');
      expect(
        tester.getCenter(current).dy,
        closeTo(tester.getCenter(list).dy, 1),
      );
      expect(tester.widget<MenuLine>(current).selected, isTrue);
      expect(find.text('歌手 88'), findsOneWidget);
      expect(find.text('3:30'), findsWidgets);
      await tester.drag(list, const Offset(0, 560));
      await tester.pumpAndSettle();
      expect(current.hitTestable(), findsNothing);
      await tester.tap(_key('queue-locate'));
      await tester.pumpAndSettle();
      expect(current.hitTestable(), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(list, findsNothing);

      unawaited(
        openQueuePopover(host, const Rect.fromLTWH(707, 521, 40, 40), studio),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();
      expect(find.text('歌曲评论'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(list, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(studio.current?.id, 'cloud:89');
      expect(list, findsNothing);
    },
  );

  testWidgets('queue accommodates larger text and opens touch actions', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 530));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = StudioController(TestStudio());
    addTearDown(studio.dispose);
    studio.queue = fixtureTracks;
    studio.current = fixtureTracks.last;
    final host = await _host(tester, textScale: 2);
    unawaited(
      openQueuePopover(host, const Rect.fromLTWH(289, 460, 24, 24), studio),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final bounds = tester.getRect(_key('glass-popover-card'));
    expect(bounds.right, lessThanOrEqualTo(310));
    expect(bounds.bottom, lessThanOrEqualTo(452));
    await tester.longPress(_key('queue-entry-cloud:101'));
    await tester.pumpAndSettle();
    expect(find.text('下一首播放'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_key('queue-popover-list'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('menu skips disabled choices and accepts keyboard input', (
    tester,
  ) async {
    final host = await _host(tester);
    final result = glassPopover<int>(
      host,
      const Rect.fromLTWH(5, 10, 50, 44),
      title: '排序',
      builder: (c) => Column(
        children: [
          const MenuLine('不可用', CupertinoIcons.stop, null),
          MenuLine('按日期', CupertinoIcons.time, () => Navigator.pop(c, 1)),
          MenuLine('按名称', CupertinoIcons.music_note, () => Navigator.pop(c, 2)),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_key('glass-popover-card'), findsNothing);
    expect(await result, 1);
  });
}
