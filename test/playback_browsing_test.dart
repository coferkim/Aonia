import 'dart:convert';

import 'package:aonia/api/netease.dart';
import 'package:aonia/features/social.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/lyrics.dart';
import 'package:aonia/ui/design.dart';
import 'package:aonia/ui/lyric_view.dart';
import 'package:aonia/ui/share_song.dart';
import 'package:aonia/ui/social_messages.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

import 'social_test.dart' show viewer, peer, login, ok;
import 'support/studio_fixture.dart';
import 'widget_test.dart' show keyed;

void main() {
  for (final wheel in [false, true]) {
    testWidgets(
      'manual ${wheel ? 'wheel' : 'drag'} holds across ticks and follows the newest line after two idle seconds',
      (tester) async {
        final lines = List.generate(
          45,
          (index) => LyricLine(Duration(seconds: index), '歌词 $index'),
        );
        Widget view(int active) => CupertinoApp(
          home: Center(
            child: SizedBox(
              width: 440,
              height: 340,
              child: SyncedLyrics(
                lines: lines,
                active: active,
                density: LyricDensity.spacious,
                onSeek: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpWidget(view(8));
        await tester.pumpAndSettle();
        final pane = keyed('lyrics-lines');
        final controller = tester.widget<ListView>(pane).controller!;
        final position = controller.position;
        double opacity(int index) => tester
            .widget<Opacity>(
              find
                  .ancestor(
                    of: find.text('歌词 $index', skipOffstage: false),
                    matching: find.byType(Opacity, skipOffstage: false),
                  )
                  .first,
            )
            .opacity;
        expect(opacity(8), 1);
        expect(opacity(9), greaterThan(opacity(10)));
        const distantOpacity = .24;
        expect(opacity(13), closeTo(distantOpacity, .001));
        expect(opacity(14), opacity(13));
        final initial = controller.offset;
        if (wheel) {
          await tester.sendEventToBinding(
            PointerScrollEvent(
              position: tester.getCenter(pane),
              scrollDelta: const Offset(0, 360),
            ),
          );
        } else {
          await tester.drag(pane, const Offset(0, -180));
        }
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(controller.position, same(position));
        expect(opacity(13), inExclusiveRange(distantOpacity, 1));
        await tester.pumpAndSettle();
        expect(opacity(13), 1);
        final held = controller.offset;
        expect(held, greaterThan(initial));
        for (final index in [9, 10, 11]) {
          await tester.pumpWidget(view(index));
          await tester.pump(const Duration(milliseconds: 100));
          expect(controller.offset, closeTo(held, .01));
        }
        final hold = await tester.startGesture(tester.getCenter(pane));
        await tester.pump(const Duration(seconds: 3));
        expect(controller.offset, closeTo(held, .01));
        await hold.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1999));
        expect(keyed('lyrics-follow'), findsOneWidget);
        expect(controller.offset, closeTo(held, .01));
        await tester.pump(const Duration(milliseconds: 1));
        await tester.pumpAndSettle();
        expect(keyed('lyrics-follow'), findsNothing);
        expect(controller.position, same(position));
        expect(
          tester.getRect(pane).contains(tester.getCenter(keyed('lyric-11'))),
          isTrue,
        );
        expect(opacity(16), closeTo(distantOpacity, .001));
      },
    );
  }

  testWidgets('classic tilt leaves the follow control level', (tester) async {
    final lines = List.generate(
      36,
      (index) => LyricLine(Duration(seconds: index), '歌词 $index'),
    );
    await tester.pumpWidget(
      CupertinoApp(
        home: Center(
          child: SizedBox(
            width: 440,
            height: 340,
            child: SyncedLyrics(
              lines: lines,
              active: 8,
              density: LyricDensity.spacious,
              classicTilt: true,
              onSeek: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final pane = keyed('lyrics-lines');
    await tester.drag(pane, const Offset(0, -180));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(keyed('lyrics-follow'), findsOneWidget);
    expect(
      find.ancestor(
        of: keyed('lyrics-follow'),
        matching: find.byType(Transform),
      ),
      findsNothing,
    );
  });

  testWidgets(
    'long wrapped lyrics mount a window of rows and follow interrupted seeks to both ends',
    (tester) async {
      final lines = List.generate(
        320,
        (index) => LyricLine(
          Duration(seconds: index),
          '测量行 $index · ${'一段歌词 ' * (1 + index % 8)}',
        ),
      );
      Widget view(int active, {bool reduced = false}) => CupertinoApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: Center(
            child: SizedBox(
              width: 510,
              height: 390,
              child: SyncedLyrics(
                lines: lines,
                active: active,
                centered: true,
                onSeek: (_) {},
              ),
            ),
          ),
        ),
      );
      final pane = keyed('lyrics-lines');
      await tester.pumpWidget(view(159));
      await tester.pumpAndSettle();
      final controller = tester.widget<ListView>(pane).controller!;
      void centered(int index) {
        final viewport = tester.getRect(pane),
            line = tester.getRect(keyed('lyric-$index'));
        expect(
          line.top,
          closeTo(viewport.top + (viewport.height - line.height) * .45, 1),
        );
        expect(
          find.textContaining('测量行', skipOffstage: false).evaluate().length,
          lessThan(40),
        );
      }

      centered(159);
      final initial = controller.offset;
      await tester.pumpWidget(view(160));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 64));
      final midway = controller.offset;
      expect(midway, greaterThan(initial));
      await tester.pumpWidget(view(161));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(controller.offset, greaterThan(midway));
      await tester.pumpAndSettle();
      centered(161);
      await tester.pumpWidget(view(319));
      await tester.pumpAndSettle();
      centered(319);
      await tester.pumpWidget(view(0, reduced: true));
      await tester.pump();
      centered(0);
      expect(controller.offset, 0);
    },
  );

  testWidgets(
    'wheel scroll moves over time and reverses from the visible position',
    (tester) async {
      final lines = List.generate(
        70,
        (index) => LyricLine(Duration(seconds: index), '第 $index 句'),
      );
      await tester.pumpWidget(
        CupertinoApp(home: SyncedLyrics(lines: lines, active: 27)),
      );
      await tester.pumpAndSettle();
      final pane = keyed('lyrics-lines'),
          controller = tester
              .widget<ListView>(keyed('lyrics-lines'))
              .controller!;
      Future<void> wheel(double delta) => tester.sendEventToBinding(
        PointerScrollEvent(
          position: tester.getCenter(pane),
          scrollDelta: Offset(0, delta),
        ),
      );
      final start = controller.offset;
      await wheel(240);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 32));
      final forward = controller.offset;
      expect(forward, inExclusiveRange(start, start + 240));
      await wheel(-160);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 32));
      expect(controller.offset, inExclusiveRange(forward - 160, forward));
      await tester.pumpAndSettle();
      expect(controller.offset, closeTo(forward - 160, .3));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'private song share confirms exactly one recipient and never sends on cancel',
    (tester) async {
      final sent = <Json>[];
      final song = fixtureTracks.first;
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(viewer),
          NeteaseEndpoint.msgPrivate => ok({
            'msgs': [
              {'fromUser': peer, 'toUser': viewer, 'lastMsg': 'hi'},
            ],
          }),
          NeteaseEndpoint.sendSong => () {
            sent.add(args);
            return ok({});
          }(),
          _ => ok({}),
        };
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await tester.pumpWidget(
        CupertinoApp(
          home: Builder(
            builder: (context) =>
                ActionPill('分享', onTap: () => shareSong(context, studio, song)),
          ),
        ),
      );
      Future<void> choose() async {
        await tester.tap(find.text('分享'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(peer['nickname'] as String));
        await tester.pumpAndSettle();
        expect(sent, isEmpty);
      }

      await choose();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await choose();
      await tester.tap(keyed('feature-confirm'));
      await tester.pumpAndSettle();
      expect(sent.single, {'id': song.remoteId, 'user_ids': '21', 'msg': ''});
    },
  );

  testWidgets(
    'received private song keeps the caption and plays from its card',
    (tester) async {
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(viewer),
          NeteaseEndpoint.msgPrivateHistory => ok({
            'msgs': [
              {
                'id': 43,
                'fromUser': peer,
                'msg': jsonEncode({'song': fixtureRecords[1], 'msg': '这首歌'}),
              },
            ],
          }),
          _ => ok({}),
        };
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await tester.pumpWidget(
        CupertinoApp(
          home: ConversationPage(studio: studio, peer: SocialUser.parse(peer)!),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('这首歌'), findsOneWidget);
      await tester.tap(keyed('message-song-43'));
      await tester.pumpAndSettle();
      expect(studio.current!.id, fixtureTracks[1].id);
    },
  );
}
