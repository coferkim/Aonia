import 'dart:async';
import 'dart:io';

import 'package:aonia/api/netease.dart';
import 'package:aonia/features/service.dart';
import 'package:aonia/studio/backend.dart';
import 'package:aonia/studio/cloud_upload.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/design.dart';
import 'package:aonia/ui/full_player.dart';
import 'package:aonia/ui/listening_shelves_page.dart';
import 'package:aonia/ui/local_music_page.dart';
import 'package:aonia/ui/room_destination.dart';
import 'package:aonia/ui/song_tools.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';

Finder _key(String id) => find.byKey(ValueKey(id));

Json _loggedInAccount() => {
  'status': 200,
  'body': {
    'code': 200,
    'data': {
      'profile': {'userId': 778899, 'nickname': '测试云盘用户'},
    },
  },
};

void main() {
  testWidgets(
    'fullscreen dark lyric tone keeps title and progress text bright inside a light app',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.physicalSize = const Size(1280, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final appearance = Appearance()
        ..brightness = Brightness.light
        ..setLyricTone(Brightness.dark)
        ..setLyricScene(LyricScene.classic)
        ..setFullVinyl(FullVinylStyle.topRight);
      addTearDown(appearance.dispose);

      final studio = StudioController(TestStudio());
      addTearDown(studio.dispose);
      await studio.play(fixtureTracks.first, fixtureTracks);

      late BuildContext host;
      await tester.pumpWidget(
        AppearanceScope(
          appearance: appearance,
          child: CupertinoApp(
            theme: const CupertinoThemeData(brightness: Brightness.light),
            home: Builder(
              builder: (context) {
                host = context;
                return DefaultTextStyle(
                  style: type(16, color: palette(context).ink),
                  child: const SizedBox(),
                );
              },
            ),
          ),
        ),
      );

      unawaited(openFullPlayer(host, studio));
      await tester.pumpAndSettle();

      final titleFinder = find.text(fixtureTracks.first.title);
      expect(titleFinder, findsWidgets);
      for (final element in titleFinder.evaluate()) {
        final widget = element.widget as Text;
        final resolved =
            widget.style?.color ?? DefaultTextStyle.of(element).style.color!;
        expect(
          resolved.computeLuminance(),
          greaterThan(0.5),
          reason: 'Dark-mode fullscreen title must be light ink, got $resolved',
        );
      }

      await tester.tap(_key('exit-fullscreen'));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'all four fullscreen scenes unify top-right controls, bottom-right queue, and floating dock without dual-line box halo',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.physicalSize = const Size(1280, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final appearance = Appearance()
        ..brightness = Brightness.light
        ..setLyricScene(LyricScene.classic);
      addTearDown(appearance.dispose);

      final studio = StudioController(TestStudio());
      addTearDown(studio.dispose);
      await studio.play(fixtureTracks.first, fixtureTracks);

      late BuildContext host;
      await tester.pumpWidget(
        AppearanceScope(
          appearance: appearance,
          child: CupertinoApp(
            theme: const CupertinoThemeData(brightness: Brightness.light),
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

      Rect? referenceTheme;
      Rect? referenceQueue;
      Rect? referenceDock;

      for (final scene in LyricScene.values) {
        appearance.setLyricScene(scene);
        await tester.pumpAndSettle();

        final themeRect = tester.getRect(_key('theme-rail-button'));
        final queueRect = tester.getRect(_key('full-queue'));
        final dockRect = tester.getRect(_key('theatre-glass'));

        expect(
          themeRect.center.dy,
          lessThan(60),
          reason: '${scene.name} places theme toggle in top-right chrome',
        );
        expect(
          queueRect.overlaps(dockRect),
          isFalse,
          reason: '${scene.name} keeps queue button clear of floating dock',
        );

        if (referenceTheme == null) {
          referenceTheme = themeRect;
          referenceQueue = queueRect;
          referenceDock = dockRect;
        } else {
          expect(themeRect.center.dx, closeTo(referenceTheme.center.dx, 2));
          expect(themeRect.center.dy, closeTo(referenceTheme.center.dy, 2));
          expect(queueRect.center.dx, closeTo(referenceQueue!.center.dx, 2));
          expect(queueRect.center.dy, closeTo(referenceQueue.center.dy, 2));
          expect(dockRect.center.dx, closeTo(referenceDock!.center.dx, 2));
          expect(dockRect.bottom, closeTo(referenceDock.bottom, 2));
        }

        if (scene == LyricScene.focus) {
          // Verify Dual-line stage renders no clipped RadialGradient box container.
          final radialBoxes = find.descendant(
            of: _key('stage-content'),
            matching: find.byWidgetPredicate((widget) {
              if (widget is! Container) return false;
              final dec = widget.decoration;
              return dec is BoxDecoration && dec.gradient is RadialGradient;
            }),
          );
          expect(radialBoxes, findsNothing);
        }
      }

      // Wake desktop chrome and verify queue button works in classic mode too.
      appearance.setLyricScene(LyricScene.classic);
      await tester.tapAt(const Offset(10, 10));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(_key('full-queue'));
      await tester.pumpAndSettle();
      expect(find.textContaining('播放队列 · '), findsOneWidget);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();

      await tester.tap(_key('exit-fullscreen'));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Cloud Disk page supports importing audio files and refreshes list after upload',
    (tester) async {
      final cloudSongs = <Map<String, dynamic>>[];
      final uploads = <MusicUpload>[];
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          switch (endpoint) {
            case NeteaseEndpoint.loginStatus:
              return _loggedInAccount();
            case NeteaseEndpoint.userCloud:
              return {
                'status': 200,
                'body': {
                  'code': 200,
                  'count': cloudSongs.length,
                  'hasMore': false,
                  'data': [
                    for (final song in cloudSongs)
                      {'songId': song['id'], 'simpleSong': song},
                  ],
                },
              };
            case NeteaseEndpoint.cloud:
              final file = args['songFile'] as MusicUpload;
              uploads.add(file);
              cloudSongs.add({
                'id': 9000 + uploads.length,
                'name': file.stem,
                'dt': 180000,
              });
              return {
                'status': 200,
                'body': {'code': 200},
              };
            default:
              return fixtureDiscovery(endpoint, args);
          }
        };
      final studio = StudioController(backend);
      addTearDown(studio.dispose);

      final pickedBytes = Uint8List.fromList([0x49, 0x44, 0x33, 1, 2, 3, 4]);
      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(
            child: ListeningShelvesPage(
              destination: RoomDestination.cloud,
              studio: studio,
              onPlaylist: (_) {},
              pickAudio: () async => [
                AudioImport(
                  '星夜物语.mp3',
                  () => Stream<List<int>>.value(pickedBytes),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('音乐云盘里还没有歌曲'), findsOneWidget);
      expect(_key('cloud-import-files'), findsOneWidget);

      await tester.tap(_key('cloud-import-files'));
      await tester.pumpAndSettle();

      expect(uploads, hasLength(1));
      expect(uploads.single.name, '星夜物语.mp3');
      expect(uploads.single.bytes, pickedBytes);
      expect(uploads.single.contentType, 'audio/mpeg');
      expect(find.text('星夜物语'), findsOneWidget);
      expect(find.text('已上传 1 首歌曲到音乐云盘'), findsOneWidget);
    },
  );

  testWidgets(
    'Local Music songs can be uploaded to Cloud Disk from single menu and batch toolbar',
    (tester) async {
      late Directory root;
      late LocalMusicLibrary library;
      late StudioTrack localTrack;
      final payload = Uint8List.fromList([0xff, 0xfb, 0x90, 0x64, 9, 8, 7, 6]);
      await tester.runAsync(() async {
        root = await Directory.systemTemp.createTemp('aonia-local-cloud-');
        library = LocalMusicLibrary(
          Directory.fromUri(root.uri.resolve('music/')),
        );
        final sourceFile = File.fromUri(root.uri.resolve('night_breeze.mp3'));
        await sourceFile.writeAsBytes(payload, flush: true);
        final imported = await library.importFile(
          sourceFile,
          title: '晚风',
          artist: '林间',
          album: '夏夜',
          lyrics: '[00:00]晚风轻吹',
          duration: const Duration(seconds: 120),
        );
        localTrack = StudioTrack.fromCloud(imported.song)!;
      });
      addTearDown(() async {
        await tester.runAsync(() async {
          if (await root.exists()) await root.delete(recursive: true);
        });
      });

      final uploadedArgs = <Json>[];
      final backend = _LocalBackedCloudStudio(
        root: root,
        library: library,
        onFeature: (endpoint, args) async {
          if (endpoint == NeteaseEndpoint.loginStatus) {
            return _loggedInAccount();
          }
          if (endpoint == NeteaseEndpoint.cloud) {
            uploadedArgs.add(args);
            return {
              'status': 200,
              'body': {'code': 200},
            };
          }
          return fixtureDiscovery(endpoint, args);
        },
      );
      addTearDown(backend.close);
      final studio = StudioController(backend);
      addTearDown(studio.dispose);

      Future<void> waitUntil(bool Function() condition) async {
        for (var i = 0; i < 60 && !condition(); i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
        }
      }

      // 1. Single-song upload via songTools menu.
      await tester.pumpWidget(
        CupertinoApp(
          home: Builder(
            builder: (context) => Center(
              child: ActionPill(
                'tools',
                onTap: () => songTools(
                  context,
                  studio,
                  localTrack,
                  const Rect.fromLTWH(200, 200, 40, 40),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('tools'));
      await tester.pumpAndSettle();
      expect(_key('tool-upload-cloud'), findsOneWidget);
      await tester.tap(_key('tool-upload-cloud'));
      await tester.pump();
      await waitUntil(() => uploadedArgs.isNotEmpty);
      await tester.pumpAndSettle();

      expect(uploadedArgs, hasLength(1));
      expect((uploadedArgs.single['songFile'] as MusicUpload).bytes, payload);
      expect(uploadedArgs.single['song'], '晚风');
      expect(uploadedArgs.single['artist'], '林间');
      expect(uploadedArgs.single['album'], '夏夜');

      // 2. Batch upload via LocalMusicPage batch toolbar.
      uploadedArgs.clear();
      await tester.pumpWidget(
        CupertinoApp(
          home: LocalMusicPage(studio: studio, embedded: false),
        ),
      );
      await waitUntil(() => find.text('晚风').evaluate().isNotEmpty);

      await tester.tap(_key('local-batch-toggle'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(_key('local-batch-select-all'));
      await tester.pump();
      expect(find.text('已选 1'), findsOneWidget);

      await tester.tap(_key('local-batch-cloud-upload'));
      await tester.pump();
      await waitUntil(
        () =>
            uploadedArgs.isNotEmpty &&
            find.text('已上传 1 首歌曲到音乐云盘').evaluate().isNotEmpty,
      );

      expect(uploadedArgs, hasLength(1));
      expect(uploadedArgs.single['song'], '晚风');
      expect(find.text('已上传 1 首歌曲到音乐云盘'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  test('uploadLocalTrackToCloud rejects guests cleanly without uploading', () async {
    final backend = TestStudio();
    final studio = StudioController(backend);
    addTearDown(studio.dispose);
    final fakeLocal = StudioTrack.fromCloud(const {
      'id': 'local:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
      'name': '离线曲',
      'local': true,
      'dt': 60000,
    })!;
    await expectLater(
      uploadLocalTrackToCloud(studio, fakeLocal),
      throwsA(
        isA<FeatureFailure>().having(
          (e) => e.message,
          'message',
          contains('登录'),
        ),
      ),
    );
  });
}

class _LocalBackedCloudStudio extends NativeStudio {
  _LocalBackedCloudStudio({
    required Directory root,
    required LocalMusicLibrary library,
    required this.onFeature,
  }) : super(root, TestAudio(), library: library);

  final Future<Json> Function(NeteaseEndpoint endpoint, Json parameters)
  onFeature;

  @override
  Future<Json> runFeature(
    NeteaseEndpoint endpoint,
    Json parameters, {
    String? verification,
  }) => onFeature(endpoint, parameters);
}
