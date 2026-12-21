import 'dart:io';

import 'package:aonia/api/netease.dart';
import 'package:aonia/studio/backend.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/lyrics.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/appearance_page.dart';
import 'package:aonia/ui/design.dart';
import 'package:aonia/ui/frosted.dart';
import 'package:aonia/ui/local_music_page.dart';
import 'package:aonia/ui/lyric_view.dart';
import 'package:aonia/ui/profile_card.dart';
import 'package:aonia/ui/social_profile.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';

Finder _key(String name) => find.byKey(ValueKey(name));

void main() {
  testWidgets(
    'mobile orbit translation subtitle sits lower and animates down when UI hides',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.physicalSize = const Size(844, 390);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final backend = TestStudio();
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.play(fixtureTracks[1], fixtureTracks);

      final rows = parseLyrics(
        encodeLyricSource(
          '[00:00.00]Got a devil on my left',
          '[00:00.00]天使与恶魔正分立左右',
        ),
      );
      Widget build(bool visible) => CupertinoApp(
        home: LyricView(
          lines: rows,
          studio: studio,
          density: LyricDensity.orbit,
          chromeVisible: visible,
        ),
      );

      await tester.pumpWidget(build(true));
      backend.output.positions.add(const Duration(milliseconds: 500));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final shown = tester.widget<AnimatedPositioned>(
        _key('kinetic-translation'),
      );
      expect(shown.bottom, 64.0);

      await tester.pumpWidget(build(false));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      final hidden = tester.widget<AnimatedPositioned>(
        _key('kinetic-translation'),
      );
      expect(hidden.bottom, 16.0);
      expect(hidden.bottom!, lessThan(shown.bottom!));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'orbit sways gently during song intro and instrumental interludes',
    (tester) async {
      final backend = TestStudio();
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.play(fixtureTracks[1], fixtureTracks);

      final rows = parseLyrics(
        '[10000,14000](10000,400,0)First (10400,400,0)line\n'
        '[24000,4000](24000,400,0)Next (24400,400,0)line\n',
      );
      await tester.pumpWidget(
        CupertinoApp(
          home: LyricView(
            lines: rows,
            studio: studio,
            density: LyricDensity.orbit,
          ),
        ),
      );

      // Intro phase (before first lyric at 10000ms): plane(0) should gently sway.
      backend.output.positions.add(const Duration(milliseconds: 1000));
      await tester.pump();
      Matrix4 plane0() => tester
          .widget<Transform>(find.byKey(const ValueKey(('orbit-plane', 0))))
          .transform;
      final introStart = plane0();
      await tester.pump(const Duration(seconds: 2));
      final introSwayed = plane0();
      expect(
        (introSwayed[12] / introSwayed[15] - introStart[12] / introStart[15])
                .abs() +
            (introSwayed[13] / introSwayed[15] -
                    introStart[13] / introStart[15])
                .abs(),
        greaterThan(.5),
      );

      // Interlude phase (line 0 words ended at 10800ms; at 14000ms it is an interlude).
      backend.output.positions.add(const Duration(milliseconds: 14000));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1200));
      final interludeStart = plane0();
      await tester.pump(const Duration(seconds: 2));
      final interludeSwayed = plane0();
      expect(
        (interludeSwayed[12] / interludeSwayed[15] -
                    interludeStart[12] / interludeStart[15])
                .abs() +
            (interludeSwayed[13] / interludeSwayed[15] -
                    interludeStart[13] / interludeStart[15])
                .abs(),
        greaterThan(.5),
      );

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'local music folder tab groups disk & custom folders and uploads whole folder to cloud disk',
    (tester) async {
      final root = Directory.systemTemp.createTempSync('aonia-folders-');
      final libDir = Directory('${root.path}/lib')..createSync();
      final musicDir = Directory('${root.path}/AnimeOST')..createSync();
      addTearDown(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        try {
          if (root.existsSync()) root.deleteSync(recursive: true);
        } catch (_) {}
      });

      final f1 = File('${musicDir.path}/track1.mp3')
        ..writeAsBytesSync(List<int>.filled(64, 1));
      final f2 = File('${musicDir.path}/track2.mp3')
        ..writeAsBytesSync(List<int>.filled(64, 2));

      final library = LocalMusicLibrary(libDir);
      await tester.runAsync(() async {
        await library.scanDirectory(musicDir, workers: 1);
        final created = await library.createFolder('待传精选');
        final all = await library.tracks();
        await library.addTracksToFolder(created.fid, all.map((t) => t.id));
      });

      final uploadedNames = <String>[];
      final backend = _FolderTestStudio(
        root: root,
        library: library,
        onFeature: (endpoint, args) async {
          if (endpoint == NeteaseEndpoint.loginStatus) {
            return {
              'status': 200,
              'body': {
                'code': 200,
                'data': {
                  'profile': {'userId': 101, 'nickname': 'FerKim'},
                },
              },
            };
          }
          if (endpoint == NeteaseEndpoint.cloud) {
            final upload = args['songFile'] as MusicUpload;
            uploadedNames.add(upload.name);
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
      await tester.runAsync(studio.initialize);

      tester.view.physicalSize = const Size(900, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      Future<void> waitUntil(bool Function() cond) async {
        for (var i = 0; i < 80 && !cond(); i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump();
        }
      }

      await tester.pumpWidget(
        CupertinoApp(home: LocalMusicPage(studio: studio, embedded: false)),
      );
      await waitUntil(() => find.text('track1').evaluate().isNotEmpty);

      // Switch to 文件夹 tab.
      expect(find.text('文件夹'), findsOneWidget);
      await tester.tap(find.text('文件夹'));
      await tester.pump();
      await waitUntil(() => find.text('待传精选').evaluate().isNotEmpty);

      expect(find.text('待传精选'), findsOneWidget);
      expect(find.text('AnimeOST'), findsOneWidget);

      // Tap whole-folder cloud upload on the AnimeOST disk folder.
      final diskUploadBtn = find.byKey(
        ValueKey('local-folder-upload-folder:dir:${musicDir.path}'),
      );
      expect(diskUploadBtn, findsOneWidget);
      await tester.tap(diskUploadBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('上传全部'), findsOneWidget);
      await tester.tap(find.text('上传全部'));
      await tester.pump();
      await waitUntil(() => uploadedNames.length == 2);
      await tester.pump();

      expect(uploadedNames.length, 2);
      expect(
        uploadedNames,
        containsAll([f1.uri.pathSegments.last, f2.uri.pathSegments.last]),
      );
    },
  );

  testWidgets(
    'musician entry lives inside ProfileCard so quick-action bar stays at 3 spacious slots',
    (tester) async {
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.loginStatus => {
            'status': 200,
            'body': {
              'code': 200,
              'data': {
                'profile': {
                  'userId': 101,
                  'nickname': 'FerKim',
                  'artistId': 8899,
                },
              },
            },
          },
          NeteaseEndpoint.userDetail => {
            'status': 200,
            'body': {
              'code': 200,
              'level': 7,
              'profile': {
                'userId': 101,
                'nickname': 'FerKim',
                'signature': '我的心仍为你停留',
                'follows': 32,
                'followeds': 11,
                'artistId': 8899,
              },
            },
          },
          NeteaseEndpoint.userDetailNew => {
            'status': 200,
            'body': {
              'code': 200,
              'profile': {
                'userId': 101,
                'nickname': 'FerKim',
                'signature': '我的心仍为你停留',
                'follows': 32,
                'followeds': 11,
                'artistId': 8899,
              },
            },
          },
          NeteaseEndpoint.vipInfo => {
            'status': 200,
            'body': {'code': 200, 'data': const {}},
          },
          NeteaseEndpoint.listenDataTotal => {
            'status': 200,
            'body': {
              'code': 200,
              'data': {'totalDuration': 36000},
            },
          },
          _ => fixtureDiscovery(endpoint, args),
        };
      final studio = StudioController(backend);
      addTearDown(studio.dispose);

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        CupertinoApp(home: ProfilePage(studio: studio, embedded: true)),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(ProfileCard),
          matching: _key('profile-artist'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: _key('profile-action-bar'),
          matching: _key('profile-artist'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: _key('profile-action-bar'),
          matching: _key('profile-account-manager'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: _key('profile-action-bar'),
          matching: _key('profile-cloud-disk'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Android anti-ghosting uses ClampingScrollPhysics, lifts dark floor, and disables blur when enabled',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      final dir = Directory.systemTemp.createTempSync('aonia-antighost-');
      addTearDown(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        try {
          if (dir.existsSync()) dir.deleteSync(recursive: true);
        } catch (_) {}
      });

      final look = Appearance(directory: dir);
      addTearDown(look.dispose);

      // Baseline Android scroll physics & lifted dark floor.
      expect(studioScrollPhysics(always: false), isA<ClampingScrollPhysics>());
      final baselineDark = const StudioPalette(true, false);
      expect(baselineDark.paper, const Color(0xff171a22));

      // Toggle anti-ghosting via AppearancePage switch and verify persistence & FrostedSurface bypass.
      await tester.pumpWidget(
        AppearanceScope(
          appearance: look,
          child: CupertinoApp(
            theme: const CupertinoThemeData(brightness: Brightness.dark),
            home: Builder(
              builder: (context) => Column(
                children: [
                  const Expanded(child: AppearancePage()),
                  const FrostedSurface(child: SizedBox(width: 40, height: 20)),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(BackdropFilter), findsWidgets);
      final toggle = _key('anti-ghosting');
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();

      expect(look.antiGhosting, isTrue);
      expect(
        find.descendant(
          of: find.byType(FrostedSurface),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );

      // Verify persistence in a real async zone (avoids FakeAsync/runAsync file I/O deadlock).
      final persistDir = Directory.systemTemp.createTempSync('aonia-ag-save-');
      addTearDown(() async {
        try {
          if (persistDir.existsSync()) persistDir.deleteSync(recursive: true);
        } catch (_) {}
      });
      await tester.runAsync(() async {
        final saver = Appearance(directory: persistDir);
        saver.setAntiGhosting(true);
        await saver.settled;
        saver.dispose();
        final restored = Appearance(directory: persistDir);
        await restored.restore();
        expect(restored.antiGhosting, isTrue);
        restored.dispose();
      });
    },
  );

  testWidgets(
    'RoundTool optically centers play triangle without shifting pause icon',
    (tester) async {
      await tester.pumpWidget(
        CupertinoApp(
          home: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                RoundTool(
                  key: const ValueKey('opt-play'),
                  label: '播放',
                  icon: CupertinoIcons.play_fill,
                  size: 54,
                  iconSize: 24,
                  onTap: () {},
                ),
                RoundTool(
                  key: const ValueKey('opt-pause'),
                  label: '暂停',
                  icon: CupertinoIcons.pause_fill,
                  size: 54,
                  iconSize: 24,
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final playBtn = tester.getCenter(_key('opt-play'));
      final playGlyph = tester.getCenter(find.byIcon(CupertinoIcons.play_fill));
      expect(playGlyph.dx - playBtn.dx, closeTo(24 * .085, .25));
      expect(playGlyph.dy - playBtn.dy, closeTo(-24 * .015, .25));

      final pauseBtn = tester.getCenter(_key('opt-pause'));
      final pauseGlyph = tester.getCenter(
        find.byIcon(CupertinoIcons.pause_fill),
      );
      expect(pauseGlyph.dx, closeTo(pauseBtn.dx, .01));
      expect(pauseGlyph.dy, closeTo(pauseBtn.dy, .01));
    },
  );

  testWidgets(
    'SyncedLyrics keeps smooth constant weight, decoupled foreground shadow, and gentler depth blur',
    (tester) async {
      final lines = parseLyrics(
        '[00:00]远上第一行\n'
        '[00:02]较远第二行\n'
        '[00:04]近上第三行\n'
        '[00:06]当前高亮句\n'
        '[00:08]近下第五行\n'
        '[00:10]较远第六行\n'
        '[00:12]远下第七行',
      );
      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(
            child: SyncedLyrics(
              lines: lines,
              active: 3,
              density: LyricDensity.standard,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      AnimatedDefaultTextStyle animStyle(String text) =>
          tester.widget<AnimatedDefaultTextStyle>(
            find.ancestor(
              of: find.text(text),
              matching: find.byType(AnimatedDefaultTextStyle),
            ),
          );
      // Constant fontWeight avoids mid-transition glyph width snaps.
      expect(
        animStyle('当前高亮句').style.fontWeight,
        animStyle('近下第五行').style.fontWeight,
      );
      // A small text-shadow stack keeps the active line crisp while adding glow.
      final activeHalo = animStyle('当前高亮句').style.shadows!;
      expect(activeHalo, hasLength(3));
      expect(activeHalo.last.blurRadius, 38);

      // Gentle depth-of-field blur keeps nearby lines readable and caps max sigma.
      ImageFiltered blurFor(String text) => tester.widget<ImageFiltered>(
        find
            .ancestor(of: find.text(text), matching: find.byType(ImageFiltered))
            .first,
      );
      expect(blurFor('当前高亮句').enabled, isFalse);
      expect(blurFor('近下第五行').enabled, isTrue);
      final nearFilter = blurFor('近下第五行').imageFilter.toString();
      final farFilter = blurFor('远下第七行').imageFilter.toString();
      expect(nearFilter, contains('0.625'));
      expect(farFilter, contains('2.125'));
    },
  );
}

class _FolderTestStudio extends NativeStudio {
  _FolderTestStudio({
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
