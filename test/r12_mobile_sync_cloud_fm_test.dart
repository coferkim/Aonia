import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:aonia/api/netease.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/full_player.dart';
import 'package:aonia/ui/listening_shelves_page.dart';
import 'package:aonia/ui/lyric_artwork.dart';
import 'package:aonia/ui/room_destination.dart';
import 'package:aonia/ui/social_profile.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, Uint8List, debugDefaultTargetPlatformOverride;
import 'package:flutter_test/flutter_test.dart';

import 'social_test.dart' show login, ok, viewer;
import 'support/studio_fixture.dart';

Finder _key(String value) => find.byKey(ValueKey(value));

Future<Uint8List> _solidPng(int r, int g, int b) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, 16, 16),
    Paint()..color = Color.fromARGB(255, r, g, b),
  );
  final image = await recorder.endRecording().toImage(16, 16);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  testWidgets(
    'mobile landscape fullscreen dock is compact, semi-transparent, and clear of queue',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.physicalSize = const Size(844, 390);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final look = Appearance()..setLyricScene(LyricScene.orbit);
      addTearDown(look.dispose);
      final studio = StudioController(TestStudio());
      addTearDown(studio.dispose);
      await studio.play(fixtureTracks.first, fixtureTracks);

      late BuildContext host;
      await tester.pumpWidget(
        AppearanceScope(
          appearance: look,
          child: CupertinoApp(
            theme: const CupertinoThemeData(brightness: Brightness.dark),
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

      final dock = _key('theatre-glass');
      final queue = _key('full-queue');
      expect(dock, findsOneWidget);
      expect(queue, findsOneWidget);

      final dockRect = tester.getRect(dock);
      final queueRect = tester.getRect(queue);
      // Sleek, compact floating bar on mobile landscape (does not eat the screen).
      expect(dockRect.height, lessThanOrEqualTo(46));
      expect(dockRect.width, lessThanOrEqualTo(420));
      expect(dockRect.overlaps(queueRect), isFalse);

      // Uses a real frosted BackdropFilter and translucent gradient fill.
      expect(
        find.descendant(of: dock, matching: find.byType(BackdropFilter)),
        findsOneWidget,
      );
      final translucentBox = find.descendant(
        of: dock,
        matching: find.byWidgetPredicate((widget) {
          if (widget is! DecoratedBox) return false;
          final dec = widget.decoration;
          if (dec is! BoxDecoration || dec.gradient is! LinearGradient) {
            return false;
          }
          final colors = (dec.gradient! as LinearGradient).colors;
          return colors.every((color) => color.a <= .48);
        }),
      );
      expect(translucentBox, findsOneWidget);

      await tester.tap(_key('exit-fullscreen'));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'orbit and dialogue can sync with app background only when app background is not song cover',
    (tester) async {
      final root = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('aonia-sync-bg-'),
      ))!;
      addTearDown(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (root.existsSync()) {
          try {
            root.deleteSync(recursive: true);
          } catch (_) {}
        }
      });

      final png = (await tester.runAsync(() => _solidPng(64, 128, 220)))!;
      final look = Appearance(directory: root);
      addTearDown(look.dispose);

      // Default app background is none (not song cover) -> sync option visible.
      expect(look.canSyncLyricWithAppBackground, isTrue);

      await tester.pumpWidget(
        AppearanceScope(
          appearance: look,
          child: ListenableBuilder(
            listenable: look,
            builder: (_, _) => CupertinoApp(
              home: CupertinoPageScaffold(
                child: Column(
                  children: [
                    LyricArtworkEditor(scene: LyricScene.orbit),
                    LyricArtworkEditor(scene: LyricScene.chat),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(_key('lyric-sync-app-bg-orbitBackground'), findsOneWidget);
      expect(_key('lyric-sync-app-bg-chatBackground'), findsOneWidget);

      // Enable sync on both Orbit and Dialogue and import a custom software bg.
      await tester.tap(_key('lyric-sync-app-bg-orbitBackground'));
      await tester.tap(_key('lyric-sync-app-bg-chatBackground'));
      await tester.pumpAndSettle();
      expect(look.orbitSyncAppBackground, isTrue);
      expect(look.chatSyncAppBackground, isTrue);

      await tester.runAsync(() => look.importAppBackground(png));
      await tester.pumpAndSettle();
      expect(look.appBackgroundMode, AppBackgroundMode.custom);
      expect(look.appBackground, isNotNull);
      expect(_key('lyric-sync-app-bg-orbitBackground'), findsOneWidget);
      expect(find.text('跟随自定义背景'), findsNWidgets(2));

      // Persists across reload.
      final reloaded = Appearance(directory: root);
      addTearDown(reloaded.dispose);
      await tester.runAsync(reloaded.restore);
      expect(reloaded.orbitSyncAppBackground, isTrue);
      expect(reloaded.chatSyncAppBackground, isTrue);
      expect(reloaded.finish, GlassFinish.balanced);

      // Switching app background to song cover hides the sync toggle.
      look.setAppBackgroundMode(AppBackgroundMode.cover);
      await tester.pumpAndSettle();
      expect(look.canSyncLyricWithAppBackground, isFalse);
      expect(_key('lyric-sync-app-bg-orbitBackground'), findsNothing);
      expect(_key('lyric-sync-app-bg-chatBackground'), findsNothing);

      // Importing a dedicated orbit background automatically turns off sync.
      look.setAppBackgroundMode(AppBackgroundMode.custom);
      await tester.runAsync(
        () => look.importLyricArt(LyricArt.orbitBackground, png),
      );
      await tester.pumpAndSettle();
      expect(look.orbitSyncAppBackground, isFalse);
      expect(look.chatSyncAppBackground, isTrue);
    },
  );

  testWidgets(
    'profile action bar includes 云盘歌曲 and opens 我的音乐云盘',
    (tester) async {
      final artistUser = {
        ...viewer,
        'nickname': 'FerKim',
        'signature': '我的心仍为你停留',
        'artistId': 99001,
      };
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(artistUser),
          NeteaseEndpoint.userDetail => ok({
            'level': 7,
            'listenSongs': 4200,
            'profile': artistUser,
          }),
          NeteaseEndpoint.userDetailNew => ok({'profile': artistUser}),
          NeteaseEndpoint.userPlaylist => ok({'playlist': const []}),
          NeteaseEndpoint.vipInfo => ok({'data': const {}}),
          NeteaseEndpoint.listenDataTotal => ok({
            'data': {'totalDuration': 36000},
          }),
          NeteaseEndpoint.likelist => ok({'ids': const []}),
          NeteaseEndpoint.userCloud => ok({
            'count': 1,
            'hasMore': false,
            'data': [
              {
                'songId': 778899,
                'songName': '云端示例曲',
                'artist': 'FerKim',
                'simpleSong': {
                  'id': 778899,
                  'name': '云端示例曲',
                  'dt': 210000,
                  'ar': [
                    {'id': 1, 'name': 'FerKim'},
                  ],
                },
              },
            ],
          }),
          _ => fixtureDiscovery(endpoint, args),
        };
      final studio = StudioController(backend);
      addTearDown(studio.dispose);

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        CupertinoApp(home: ProfilePage(studio: studio, embedded: true)),
      );
      await tester.pumpAndSettle();

      expect(_key('profile-account-manager'), findsOneWidget);
      expect(_key('profile-cloud-disk'), findsOneWidget);
      expect(_key('profile-artist'), findsOneWidget);
      expect(find.text('云盘歌曲'), findsOneWidget);

      final barRect = tester.getRect(_key('profile-action-bar'));
      final cloudRect = tester.getRect(_key('profile-cloud-disk'));
      expect(barRect.height, lessThanOrEqualTo(48));
      expect(cloudRect.left, greaterThanOrEqualTo(barRect.left));
      expect(cloudRect.right, lessThanOrEqualTo(barRect.right));

      await tester.tap(_key('profile-cloud-disk'));
      await tester.pumpAndSettle();
      expect(find.text('我的音乐云盘'), findsOneWidget);
      expect(find.text('云端示例曲'), findsOneWidget);
    },
  );

  testWidgets(
    'personal FM cards on narrow mobile are opaque with zero bleed-through',
    (tester) async {
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(viewer),
          NeteaseEndpoint.personalFm => ok({
            'data': [
              {
                'id': 101,
                'name': 'Улеталиптицамигордыми',
                'duration': 185000,
                'artists': [
                  {'id': 1, 'name': 'Double X'},
                ],
                'album': {'id': 1, 'name': 'Single', 'picUrl': ''},
              },
              {
                'id': 102,
                'name': 'Psycho, Pt. 2',
                'duration': 190000,
                'artists': [
                  {'id': 2, 'name': 'Russ'},
                ],
                'album': {'id': 2, 'name': 'Single', 'picUrl': ''},
              },
              {
                'id': 103,
                'name': '记忆中的风',
                'duration': 200000,
                'artists': [
                  {'id': 3, 'name': '梶'},
                ],
                'album': {'id': 3, 'name': 'Single', 'picUrl': ''},
              },
            ],
          }),
          _ => fixtureDiscovery(endpoint, args),
        };
      final studio = StudioController(backend);
      addTearDown(studio.dispose);

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(
            child: ListeningShelvesPage(
              destination: RoomDestination.fm,
              studio: studio,
              onPlaylist: (_) {},
              showHeading: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final centerCard = _key('fm-card');
      expect(centerCard, findsOneWidget);
      final centerContainer = tester.widget<AnimatedContainer>(
        find
            .descendant(
              of: centerCard,
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      final dec = centerContainer.decoration! as BoxDecoration;
      // Opaque surface prevents back FM cards from bleeding through text.
      expect(dec.color!.a, 1.0);

      // Side cards hide partially clipped text on narrow phones.
      for (final sideKey in ['fm-card-left', 'fm-card-right']) {
        final vis = tester.widget<Visibility>(
          find.descendant(
            of: _key(sideKey),
            matching: find.byType(Visibility),
          ),
        );
        expect(vis.visible, isFalse);
      }
    },
  );
}
