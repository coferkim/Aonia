import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:aonia/api/netease.dart';
import 'package:aonia/features/ad_rewards.dart';
import 'package:aonia/features/social.dart';
import 'package:aonia/library/fx_audio.dart';
import 'package:aonia/library/native_audio.dart';
import 'package:aonia/main.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/lyrics.dart';
import 'package:aonia/studio/media_cache.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/ad_rewards.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/appearance_page.dart';
import 'package:aonia/ui/artist_page.dart';
import 'package:aonia/ui/cloud_pages.dart';
import 'package:aonia/ui/cover_shelf.dart';
import 'package:aonia/ui/design.dart';
import 'package:aonia/ui/feature_account.dart';
import 'package:aonia/ui/full_player.dart';
import 'package:aonia/ui/glass_popover.dart';
import 'package:aonia/ui/liquid_surface.dart';
import 'package:aonia/ui/lyric_view.dart';
import 'package:aonia/ui/record_widgets.dart';
import 'package:aonia/ui/refresh_rate.dart';
import 'package:aonia/ui/sheets.dart';
import 'package:aonia/ui/social_profile.dart';
import 'package:aonia/ui/water_scene.dart';
import 'package:aonia/ui/window_chrome.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';
import 'widget_test.dart' show keyed, launch, tapKey;

void main() {
  test('Android playback context does not claim audio focus so games do not interrupt music', () {
    expect(androidPlaybackContext.android.stayAwake, isTrue);
    expect(androidPlaybackContext.android.audioFocus, AndroidAudioFocus.none);
  });

  testWidgets(
    'mini player has semicircular pill ends and desktop title bar dims in sync with overlays',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        windowChannel,
        (call) async => call.method == 'state' ? 0 : null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          windowChannel,
          null,
        ),
      );

      final backend = TestStudio();
      await launch(tester, backend, size: const Size(1140, 720));
      await tapKey(tester, 'track-cloud:101');

      final glass = tester.widget<LiquidSurface>(keyed('mini-glass'));
      final miniSize = tester.getSize(keyed('mini-glass'));
      expect(glass.radius, greaterThanOrEqualTo(miniSize.height / 2));

      // Verify round buttons in toolbar and mini player have breathing room.
      expect(
        tester.getRect(keyed('app-settings')).left -
            tester.getRect(keyed('desktop-inbox')).right,
        greaterThanOrEqualTo(8),
      );
      expect(
        tester.getRect(keyed('search')).left -
            tester.getRect(keyed('app-settings')).right,
        greaterThanOrEqualTo(8),
      );
      expect(
        tester.getRect(keyed('mini-queue')).left -
            tester.getRect(keyed('mini-fullscreen')).right,
        greaterThanOrEqualTo(6),
      );
      expect(
        tester.getRect(keyed('mini-more')).left -
            tester.getRect(keyed('mini-volume')).right,
        greaterThanOrEqualTo(6),
      );

      await tester.tap(keyed('mini-more'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      expect(keyed('glass-popover-card'), findsOneWidget);
      final transitioningPopover = tester.getRect(keyed('glass-popover-card'));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(keyed('glass-popover-card')).width,
        greaterThan(transitioningPopover.width),
        reason: 'the playback options popover keeps its opening transition',
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      final scrim = tester
          .widget<WindowChrome>(find.byType(WindowChrome))
          .scrim!;
      expect(scrim.color.a, 0);
      if (Platform.isWindows) {
        expect(keyed('window-caption-scrim'), findsOneWidget);
        expect(tester.getSize(keyed('window-caption-scrim')).height, 36);
      }

      // Open player sheet (p2) and check mid-transition and settled dimming.
      await tester.tap(keyed('open-player'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      expect(scrim.color.a, inExclusiveRange(0, const Color(0x230f1420).a));
      await tester.pumpAndSettle();
      expect(scrim.color, const Color(0x230f1420));

      // Verify player sheet header & metadata round buttons have clear gaps.
      expect(
        tester.getRect(keyed('detach-player')).left -
            tester.getRect(keyed('sheet-queue')).right,
        greaterThanOrEqualTo(8),
      );
      expect(
        tester.getRect(keyed('sheet-fullscreen')).left -
            tester.getRect(keyed('detach-player')).right,
        greaterThanOrEqualTo(8),
      );
      expect(
        tester.getRect(keyed('close-sheet')).left -
            tester.getRect(keyed('sheet-fullscreen')).right,
        greaterThanOrEqualTo(8),
      );
      expect(
        tester.getRect(keyed('sheet-volume')).left -
            tester.getRect(keyed('player-comments')).right,
        greaterThanOrEqualTo(8),
      );
      expect(
        tester.getRect(keyed('sheet-like')).left -
            tester.getRect(keyed('sheet-volume')).right,
        greaterThanOrEqualTo(8),
      );

      // Stacked popover blends on top of the player sheet barrier.
      await tapKey(tester, 'sheet-queue');
      expect(
        scrim.color,
        Color.alphaBlend(const Color(0x2408101a), const Color(0x230f1420)),
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(scrim.color, const Color(0x230f1420));

      // Opaque page pushed on top of the player sheet clears title bar dimming,
      // and popping back restores it.
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        CupertinoPageRoute<void>(
          builder: (_) => const ColoredBox(color: Color(0xffffffff)),
        ),
      );
      await tester.pumpAndSettle();
      expect(scrim.color.a, 0);
      navigator.pop();
      await tester.pumpAndSettle();
      expect(scrim.color, const Color(0x230f1420));

      // Closing player sheet restores clear title bar.
      await tapKey(tester, 'close-sheet');
      expect(find.byType(PlayerSheet), findsNothing);
      expect(scrim.color.a, 0);
    },
  );

  testWidgets(
    'detail page floating mini player samples background without self-sampling or rectangular shadow clip',
    (tester) async {
      final frame = GlobalKey();
      final original = debugDisableShadows;
      debugDisableShadows = false;
      addTearDown(() => debugDisableShadows = original);

      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => {
          'status': 200,
          'body': {
            'code': 200,
            ...switch (endpoint) {
              NeteaseEndpoint.artistDetail => {
                'data': {
                  'artist': {'id': 33, 'name': 'CREAM', 'briefDesc': '组合'},
                },
              },
              NeteaseEndpoint.artistTopSong => {'songs': fixtureRecords},
              _ => <String, dynamic>{},
            },
          },
        };
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.initialize();
      await studio.play(fixtureTracks.first, fixtureTracks);

      await tester.pumpWidget(
        CupertinoApp(
          home: RepaintBoundary(
            key: frame,
            child: RouteScene(
              child: ArtistPage(
                studio: studio,
                credit: const ArtistCredit('CREAM', artistId: '33'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // No SizeTransition/ClipRect around the detail mini player.
      expect(
        find.ancestor(
          of: keyed('detail-miniplayer'),
          matching: find.byType(SizeTransition),
        ),
        findsNothing,
      );

      // MiniPlayer must not sit inside the WaterScene it samples.
      final mini = tester.widget<MiniPlayer>(find.byType(MiniPlayer));
      expect(mini.scene, isNotNull);
      final sampledScenes = tester
          .widgetList<WaterScene>(
            find.ancestor(
              of: find.byType(MiniPlayer),
              matching: find.byType(WaterScene),
            ),
          )
          .map((scene) => scene.link);
      expect(sampledScenes, isNot(contains(mini.scene)));

      final listScenes = tester
          .widgetList<WaterScene>(
            find.ancestor(
              of: find.byType(ListView),
              matching: find.byType(WaterScene),
            ),
          )
          .map((scene) => scene.link);
      expect(listScenes, contains(mini.scene));

      // Verify rendered pixels around the right edge of the mini player have no
      // sharp vertical rectangular shadow cutoff.
      final miniRect = tester.getRect(keyed('mini-glass'));
      final frameSize = tester.getSize(find.byKey(frame));
      final pixels = (await tester.runAsync(() async {
        final boundary =
            frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage();
        try {
          final bytes = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          return bytes.buffer.asUint8List(
            bytes.offsetInBytes,
            bytes.lengthInBytes,
          );
        } finally {
          image.dispose();
        }
      }))!;

      int luma(int x, int y) {
        final i = (y * frameSize.width.toInt() + x) * 4;
        return (pixels[i] + pixels[i + 1] + pixels[i + 2]) ~/ 3;
      }

      // Check across the 12px padding boundary on the right of the mini player
      // where SizeTransition used to clip the shadow into a sharp line.
      final y = miniRect.center.dy.round();
      for (int dx = 4; dx <= 20; dx++) {
        final x = (miniRect.right + dx).round();
        if (x + 1 < frameSize.width.toInt()) {
          expect(
            (luma(x, y) - luma(x + 1, y)).abs(),
            lessThan(6),
            reason: 'smooth shadow transition at x=$x without rectangular clip',
          );
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Personal FM card sleeves sit closer at rest and fan open on mouse hover',
    (tester) async {
      final backend = TestStudio();
      await launch(tester, backend, size: const Size(1140, 720));

      final card = keyed('recommend-fm-card');
      final sleeve0 = keyed('mix-sleeve-0');
      final sleeve1 = keyed('mix-sleeve-1');
      final sleeve2 = keyed('mix-sleeve-2');
      expect(card, findsOneWidget);
      expect(sleeve0, findsOneWidget);
      expect(sleeve1, findsOneWidget);
      expect(sleeve2, findsOneWidget);

      final rest0 = tester.getRect(sleeve0);
      final rest1 = tester.getRect(sleeve1);
      final rest2 = tester.getRect(sleeve2);
      final restGap = rest1.left - rest0.left;

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(card));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 110));
      final midGap =
          tester.getRect(sleeve1).left - tester.getRect(sleeve0).left;
      expect(midGap, greaterThan(restGap));

      await tester.pumpAndSettle();
      final open0 = tester.getRect(sleeve0);
      final open1 = tester.getRect(sleeve1);
      final open2 = tester.getRect(sleeve2);
      final openGap = open1.left - open0.left;

      expect(openGap, greaterThan(restGap + 40));
      expect(open0.left, lessThan(rest0.left));
      expect(open2.right, greaterThan(rest2.right));

      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(sleeve1).left - tester.getRect(sleeve0).left,
        closeTo(restGap, 1),
      );
      await mouse.removePointer();
    },
  );

  testWidgets(
    'new theme colors and both monochrome presets are selectable in settings',
    (tester) async {
      final appearance = Appearance();
      addTearDown(appearance.dispose);
      expect(appearance.fullVinyl, FullVinylStyle.classic);
      await tester.pumpWidget(
        AppearanceScope(
          appearance: appearance,
          child: const CupertinoApp(home: AppearancePage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(StudioTint.values, hasLength(18));
      expect(find.text('纯黑'), findsOneWidget);
      expect(find.text('纯白'), findsOneWidget);

      appearance.setRgb(0x2075e2);
      await tester.pumpAndSettle();
      await tester.tap(keyed('tint-cobalt'));
      await tester.pumpAndSettle();
      expect(appearance.tint, StudioTint.cobalt);
      expect(appearance.rgb, isNull);
      expect(appearance.accent(false), StudioTint.cobalt.light);
      expect(appearance.accent(true), StudioTint.cobalt.dark);

      await tester.tap(keyed('tint-pureBlack'));
      await tester.pumpAndSettle();
      expect(appearance.tint, StudioTint.pureBlack);
      expect(appearance.accent(false), const Color(0xff000000));

      await tester.tap(keyed('tint-pureWhite'));
      await tester.pumpAndSettle();
      expect(appearance.tint, StudioTint.pureWhite);
      expect(appearance.accent(true), const Color(0xffffffff));
    },
  );

  testWidgets(
    'wide fullscreen lyrics shift right inside the existing lyrics pane',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        windowChannel,
        (_) async => null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          windowChannel,
          null,
        ),
      );

      final studio = StudioController(TestStudio());
      final appearance = Appearance();
      addTearDown(() {
        studio.dispose();
        appearance.dispose();
      });
      await studio.initialize();
      await studio.play(fixtureTracks.first, fixtureTracks);

      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        AppearanceScope(
          appearance: appearance,
          child: CupertinoApp(
            home: Builder(
              builder: (context) => Center(
                child: ActionPill(
                  'open',
                  onTap: () => openFullPlayer(context, studio),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final lane = tester.getRect(keyed('classic-lyric-lane'));
      final lines = tester.getRect(keyed('lyrics-lines'));
      expect(lines.left - lane.left, closeTo(40, 2));
      expect(lines.right, lessThanOrEqualTo(lane.right + 1));

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'desktop fullscreen vinyl styles keep lyrics left-aligned without overlapping the disc',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        windowChannel,
        (_) async => null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          windowChannel,
          null,
        ),
      );

      for (final style in [FullVinylStyle.right, FullVinylStyle.topRight]) {
        final backend = TestStudio();
        final studio = StudioController(backend);
        final appearance = Appearance()..fullVinyl = style;
        addTearDown(() {
          studio.dispose();
          appearance.dispose();
        });
        await studio.initialize();
        await studio.play(fixtureTracks.first, fixtureTracks);

        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          AppearanceScope(
            appearance: appearance,
            child: CupertinoApp(
              home: Builder(
                builder: (context) => Center(
                  child: ActionPill(
                    'open',
                    onTap: () => openFullPlayer(context, studio),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        final disc = tester.getRect(keyed('full-vinyl-disc'));
        final lyrics = tester.getRect(keyed('lyrics-lines'));
        expect(keyed('full-progress'), findsOneWidget);
        expect(find.byType(TransportControls), findsOneWidget);
        expect(keyed('mini-glass'), findsNothing);
        expect(
          lyrics.right,
          lessThan(disc.left - 24),
          reason: '${style.name} lyrics must not overlap the vinyl disc',
        );
        expect(
          lyrics.left,
          inExclusiveRange(48.0, 220.0),
          reason: '${style.name} lyrics stay balanced on the left side',
        );

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets(
    'hover tooltips smoothly glide with cursor, hand off between buttons and hide on exit',
    (tester) async {
      await tester.pumpWidget(
        CupertinoApp(
          home: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                RoundTool(
                  key: const ValueKey('hover-target-a'),
                  label: '搜索',
                  icon: CupertinoIcons.search,
                  size: 80,
                  onTap: () {},
                ),
                const SizedBox(width: 12),
                RoundTool(
                  key: const ValueKey('hover-target-b'),
                  label: '私信与朋友圈',
                  icon: CupertinoIcons.bubble_left_bubble_right,
                  size: 80,
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final rectA = tester.getRect(keyed('hover-target-a'));
      final rectB = tester.getRect(keyed('hover-target-b'));
      final first = rectA.centerLeft + const Offset(10, 0);
      final second = rectA.centerRight - const Offset(10, 0);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(first);
      await tester.pump(const Duration(milliseconds: 340));
      await tester.pumpAndSettle();

      final tip = keyed('hover-tooltip');
      expect(tip, findsOneWidget);
      final pos1 = tester.getTopLeft(tip);
      final width1 = tester.getSize(tip).width;

      // Moving inside button glides smoothly instead of teleporting in 1 frame.
      await mouse.moveTo(second);
      await tester.pump(const Duration(milliseconds: 24));
      final midPos = tester.getTopLeft(tip);
      expect(midPos.dx, greaterThan(pos1.dx));
      expect(midPos.dx, lessThan(pos1.dx + (second.dx - first.dx) - 2));

      await tester.pumpAndSettle();
      final pos2 = tester.getTopLeft(tip);
      expect(pos2.dx - pos1.dx, closeTo(second.dx - first.dx, 1));

      // Gliding directly to adjacent button hands off smoothly without delay
      // and morphs pill width to the new label.
      await mouse.moveTo(rectB.center);
      await tester.pump(const Duration(milliseconds: 32));
      expect(tip, findsOneWidget);
      expect(find.text('私信与朋友圈'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(tester.getSize(tip).width, greaterThan(width1));

      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle();
      expect(tip, findsNothing);
      await mouse.removePointer();
    },
  );

  testWidgets(
    'skeleton screens render non-zero bones without overflow and respect reduced motion',
    (tester) async {
      final variants = <Widget>[
        const WorkspaceSkeleton(),
        const TrackListSkeleton(count: 6, numbered: true, scrollable: true),
        const TrackListSkeleton(
          count: 6,
          compact: true,
          split: true,
          scrollable: true,
        ),
        const CoverGridSkeleton(rows: 2, caption: true, scrollable: true),
        const SidebarPlaylistsSkeleton(),
        const FmCardSkeleton(),
        const LyricsSkeleton(centered: true),
        const ProfileSkeleton(),
        const ConversationSkeleton(),
        const PostFeedSkeleton(scrollable: true),
        const CommentListSkeleton(scrollable: true),
        const WikiSkeleton(),
      ];

      for (final size in const [Size(1140, 720), Size(320, 240)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        for (final reduced in const [false, true]) {
          for (final skeleton in variants) {
            await tester.pumpWidget(
              MediaQuery(
                data: MediaQueryData(size: size, disableAnimations: reduced),
                child: CupertinoApp(
                  home: CupertinoPageScaffold(child: skeleton),
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 80));
            expect(tester.takeException(), isNull);
            expect(find.byType(SkeletonShimmer), findsOneWidget);
            expect(
              find.byType(ShaderMask),
              reduced ? findsNothing : findsOneWidget,
            );
            final bones = find.byType(SkeletonBone);
            expect(bones, findsWidgets);
            final firstBone = tester.getSize(bones.first);
            expect(firstBone.width, greaterThan(0));
            expect(firstBone.height, greaterThan(0));
            if (reduced) await tester.pumpAndSettle();
          }
        }
      }
    },
  );

  testWidgets(
    'startup, recommendations and lyrics display skeleton screens while loading and settle cleanly',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final connectGate = Completer<TestStudio>();
      final songsGate = Completer<Json>();
      final listsGate = Completer<Json>();
      final lyricsGate = Completer<String>();
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          if (endpoint == NeteaseEndpoint.personalizedNewsong) {
            return songsGate.future;
          }
          if (endpoint == NeteaseEndpoint.personalized) {
            return listsGate.future;
          }
          return fixtureDiscovery(endpoint, args);
        }
        ..readLyrics = (_) => lyricsGate.future;

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1140, 720);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MediaQuery.fromView(
          view: tester.view,
          child: AoniaApp(connect: () => connectGate.future),
        ),
      );
      await tester.pump();

      // App startup displays WorkspaceSkeleton before backend connects.
      expect(find.byType(WorkspaceSkeleton), findsOneWidget);
      expect(find.byType(GlassActivity), findsNothing);

      connectGate.complete(backend);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Pending recommendations show track and cover grid skeletons instead of spinners.
      expect(find.byType(WorkspaceSkeleton), findsNothing);
      expect(find.byType(TrackListSkeleton), findsOneWidget);
      expect(find.byType(CoverGridSkeleton), findsOneWidget);
      expect(find.byType(GlassActivity), findsNothing);

      songsGate.complete(
        fixtureDiscovery(NeteaseEndpoint.personalizedNewsong, const {}),
      );
      listsGate.complete(
        fixtureDiscovery(NeteaseEndpoint.personalized, const {}),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TrackListSkeleton), findsNothing);
      expect(find.byType(CoverGridSkeleton), findsNothing);
      expect(keyed('track-cloud:101'), findsOneWidget);

      // Opening player sheet while lyrics are pending displays LyricsSkeleton.
      await tapKey(tester, 'track-cloud:101');
      await tester.tap(keyed('open-player'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 280));
      expect(keyed('lyrics-loading'), findsOneWidget);
      expect(find.byType(LyricsSkeleton), findsOneWidget);

      lyricsGate.complete('[00:00.00]海岸\n[00:20.00]灯火');
      await tester.pumpAndSettle();
      expect(find.byType(LyricsSkeleton), findsNothing);
      expect(find.text('海岸'), findsOneWidget);
    },
  );

  testWidgets(
    'queue popover displays album cover art and artist after title, and ellipsis menu is compact',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          if (endpoint == NeteaseEndpoint.personalizedNewsong) {
            return {
              'status': 200,
              'body': {
                'code': 200,
                'result': [
                  {
                    'song': {
                      'id': 101,
                      'name': '4:55',
                      'dt': 90000,
                      'artists': [
                        {'id': 7, 'name': 'CREAM'},
                      ],
                    },
                  },
                  {
                    'song': {
                      'id': 102,
                      'name': '岛屿',
                      'dt': 87000,
                      'artists': [
                        {'id': 8, 'name': '林夕'},
                      ],
                    },
                  },
                ],
              },
            };
          }
          return fixtureDiscovery(endpoint, args);
        };

      await launch(
        tester,
        backend,
        size: const Size(1140, 720),
        isolateHome: false,
      );
      await tapKey(tester, 'track-cloud:101');
      await tapKey(tester, 'mini-queue');
      expect(
        (ModalRoute.of(tester.element(keyed('glass-popover-card')))!
                as TransitionRoute<dynamic>)
            .transitionDuration,
        const Duration(milliseconds: 185),
      );

      final firstEntry = keyed('queue-entry-cloud:101');
      expect(firstEntry, findsOneWidget);
      expect(
        find.descendant(of: firstEntry, matching: find.byType(RecordArt)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: firstEntry, matching: find.textContaining('4:55')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: firstEntry, matching: find.textContaining('CREAM')),
        findsOneWidget,
      );

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await tapKey(tester, 'mini-more');
      expect(
        (ModalRoute.of(tester.element(keyed('glass-popover-card')))!
                as TransitionRoute<dynamic>)
            .transitionDuration,
        const Duration(milliseconds: 185),
      );
      final cardSize = tester.getSize(keyed('glass-popover-card'));
      expect(cardSize.width, lessThanOrEqualTo(248));
    },
  );

  testWidgets(
    'playlist hover plays a single sheen sweep, settles without replay and retains inward neighbor tilt',
    (tester) async {
      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.all(32),
                  sliver: CoverGrid(
                    count: 3,
                    item: (_, index) => ShelfTile(
                      key: ValueKey('cover-$index'),
                      name: ['晚间选集', '清晨微风', '霓虹漫游'][index],
                      image: null,
                      onOpen: () {},
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final first = keyed('cover-0');
      final firstCell = keyed('cover-cell-0-0');
      final neighborCell = keyed('cover-cell-0-1');

      final card = find.descendant(
        of: first,
        matching: keyed('shelf-hover-card'),
      );
      final sheen = find.descendant(
        of: first,
        matching: keyed('shelf-hover-sheen'),
      );
      final beam = find.descendant(
        of: first,
        matching: keyed('shelf-hover-sheen-beam'),
      );
      BoxDecoration cardBg() =>
          tester.widget<AnimatedContainer>(card).decoration! as BoxDecoration;
      BoxDecoration cardBorder() =>
          tester.widget<AnimatedContainer>(card).foregroundDecoration!
              as BoxDecoration;
      expect(tester.widget<AnimatedOpacity>(sheen).opacity, 0);
      expect(beam, findsNothing);
      expect(cardBg().color!.a, 0);
      expect(cardBorder().border!.top.color.a, 0);

      Transform cellTransform(Finder cell) => tester.widget<Transform>(
        find.descendant(of: cell, matching: find.byType(Transform)).first,
      );
      expect(cellTransform(firstCell).transform.entry(0, 2), closeTo(0, 1e-6));
      expect(
        cellTransform(neighborCell).transform.entry(0, 2),
        closeTo(0, 1e-6),
      );

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);

      // 1. Hovering off-center on the first card reveals the hover card, plays
      // a single sheen pass, and tilts both the hovered card and its neighbor.
      final firstRect = tester.getRect(first);
      final neighborRect = tester.getRect(neighborCell);
      final hoverPoint = firstRect.center + Offset(firstRect.width * .28, 0);
      await mouse.moveTo(hoverPoint);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(tester.widget<AnimatedOpacity>(sheen).opacity, 1);
      expect(beam, findsOneWidget);
      expect(cardBg().color!.a, greaterThan(0));
      expect(cardBorder().border!.top.color.a, greaterThan(0));

      // While the pointer stays on the cover, the single sheen pass finishes
      // and clears instead of looping endlessly.
      await tester.pumpAndSettle(
        const Duration(milliseconds: 16),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 2),
      );
      expect(beam, findsNothing);
      expect(cardBg().color!.a, greaterThan(0));
      expect(cardBorder().border!.top.color.a, greaterThan(0));
      expect(cellTransform(firstCell).transform.entry(0, 2), lessThan(-.03));
      expect(
        cellTransform(neighborCell).transform.entry(0, 2),
        greaterThan(.04),
      );
      final restingMatrix = cellTransform(firstCell).transform.storage.toList();
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(beam, findsNothing);
      expect(cellTransform(firstCell).transform.storage, restingMatrix);

      // 2. Moving into the empty gap between the two cards hides the hover card
      // and sheen while still tilting both cards toward the mouse.
      final gapPoint = Offset(
        (firstRect.right + neighborRect.left) / 2,
        firstRect.center.dy,
      );
      await mouse.moveTo(gapPoint);
      await tester.pumpAndSettle();
      expect(tester.widget<AnimatedOpacity>(sheen).opacity, 0);
      expect(beam, findsNothing);
      expect(cardBg().color!.a, 0);
      expect(cardBorder().border!.top.color.a, 0);
      expect(cellTransform(firstCell).transform.entry(0, 2), lessThan(-.05));
      expect(
        cellTransform(neighborCell).transform.entry(0, 2),
        greaterThan(.05),
      );

      // 3. Re-entering the cover plays a fresh single sweep and settles again.
      await mouse.moveTo(hoverPoint);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(beam, findsOneWidget);
      await tester.pumpAndSettle();
      expect(beam, findsNothing);
      expect(tester.hasRunningAnimations, isFalse);

      // 4. Exiting the playlist area smoothly resets all cards to flat.
      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle();
      expect(cellTransform(firstCell).transform.entry(0, 2), closeTo(0, 1e-3));
      expect(
        cellTransform(neighborCell).transform.entry(0, 2),
        closeTo(0, 1e-3),
      );
      await mouse.removePointer();
    },
  );

  testWidgets(
    'playlist covers and their placeholders share responsive columns',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final (width, scale, columns) in const [
        (280.0, 1.0, 2),
        (320.0, 1.0, 3),
        (390.0, 1.0, 3),
        (390.0, 1.5, 2),
        (520.0, 1.5, 3),
        (768.0, 1.0, 4),
        (1440.0, 1.0, 7),
      ]) {
        tester.view.physicalSize = Size(width, 900);
        Future<void> show(Widget sliver) => tester.pumpWidget(
          CupertinoApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: true,
                textScaler: TextScaler.linear(scale),
              ),
              child: child!,
            ),
            home: CupertinoPageScaffold(
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: pageInset(width)),
                    sliver: sliver,
                  ),
                ],
              ),
            ),
          ),
        );
        await show(const SliverToBoxAdapter(child: CoverGridSkeleton(rows: 1)));
        await tester.pumpAndSettle();
        final bones = find.descendant(
          of: find.byType(CoverGridSkeleton),
          matching: find.byType(AspectRatio),
        );
        expect(bones, findsNWidgets(columns));
        final firstRow = [
          for (var index = 0; index < columns; index++)
            tester.getRect(bones.at(index)),
        ];

        var selected = -1;
        await show(
          CoverGrid(
            count: columns + 1,
            item: (_, index) => ShelfTile(
              key: ValueKey('cover-$index'),
              name: '一份曲名比较长的测试歌单 $index',
              image: null,
              onOpen: () => selected = index,
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (var index = 0; index < columns; index++) {
          final art = find.descendant(
            of: keyed('cover-$index'),
            matching: find.byIcon(CupertinoIcons.music_albums),
          );
          expect(
            (tester.getCenter(art) - firstRow[index].center).distance,
            lessThan(.01),
          );
        }
        expect(
          tester.getTopLeft(keyed('cover-$columns')).dy,
          greaterThan(firstRow.first.bottom),
        );
        await tester.tap(keyed('cover-1'));
        expect(selected, 1);
        expect(tester.takeException(), isNull);
      }
    },
  );

  test('FrameRatePacer paces 144Hz down to 60Hz accurately and passes through at max Hz', () {
    final pacer = FrameRatePacer()
      ..displayHz = 144
      ..targetHz = 60;
    var rendered = 0;
    for (var i = 0; i < 144; i++) {
      final ts = Duration(microseconds: (i * 1000000 / 144).round());
      if (!pacer.shouldSkip(ts)) rendered++;
    }
    expect(rendered, inInclusiveRange(59, 61));

    pacer
      ..targetHz = 144
      ..reset();
    var full = 0;
    for (var i = 0; i < 144; i++) {
      final ts = Duration(microseconds: (i * 1000000 / 144).round());
      if (!pacer.shouldSkip(ts)) full++;
    }
    expect(full, 144);

    expect(DisplayRefresh.optionsFor(60), [60]);
    expect(DisplayRefresh.optionsFor(120), [60, 90, 120]);
    expect(DisplayRefresh.optionsFor(144), [60, 90, 120, 144]);
    expect(DisplayRefresh.optionsFor(165), [60, 120, 144, 165]);
    expect(DisplayRefresh.optionsFor(240), [60, 120, 144, 240]);

    // scheduleFrame pacer delays immediately back-to-back frames when capping,
    // yields 0 delay when idle or at native max refresh rate.
    final cap165 = FrameRatePacer()
      ..displayHz = 165
      ..targetHz = 60;
    expect(cap165.isCapping, isTrue);
    expect(cap165.delayMicros(1000, null), 0);
    expect(cap165.delayMicros(10000, 8000), greaterThan(10000));
    expect(cap165.delayMicros(50000, 10000), 0);
    cap165.targetHz = 165;
    expect(cap165.isCapping, isFalse);
    expect(cap165.delayMicros(10000, 9500), 0);
  });

  test('Appearance persists refreshRate and defaults to 60Hz', () async {
    final dir = await Directory.systemTemp.createTemp('aonia-refresh-test-');
    addTearDown(() async {
      DisplayRefresh.instance.debugSetCapabilities(maxHz: 60, targetHz: 60);
      if (dir.existsSync()) await dir.delete(recursive: true);
    });
    DisplayRefresh.instance.debugSetCapabilities(maxHz: 144, targetHz: 60);

    final first = Appearance(directory: dir);
    addTearDown(first.dispose);
    expect(first.refreshRate, 60);
    first.setRefreshRate(144);
    await first.settled;

    final restored = Appearance(directory: dir);
    addTearDown(restored.dispose);
    await restored.restore();
    expect(restored.refreshRate, 144);
    expect(DisplayRefresh.instance.effectiveHz, 144);
  });

  testWidgets(
    'high refresh rate setting defaults to 60Hz and lets user select up to screen max',
    (tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        windowChannel,
        (call) async => call.method == 'refreshRate' ? 144 : null,
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          windowChannel,
          null,
        );
        DisplayRefresh.instance.debugSetCapabilities(maxHz: 60, targetHz: 60);
      });
      DisplayRefresh.instance.debugSetCapabilities(maxHz: 144, targetHz: 60);

      final appearance = Appearance();
      addTearDown(appearance.dispose);
      expect(appearance.refreshRate, 60);

      await tester.pumpWidget(
        AppearanceScope(
          appearance: appearance,
          child: ListenableBuilder(
            listenable: appearance,
            builder: (_, _) => const CupertinoApp(home: AppearancePage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('高刷新率 · 屏幕最高 144Hz'), findsOneWidget);
      expect(keyed('segment-60Hz'), findsOneWidget);
      expect(keyed('segment-144Hz'), findsOneWidget);

      await tester.ensureVisible(keyed('segment-144Hz'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('segment-144Hz'));
      await tester.pumpAndSettle();
      expect(appearance.refreshRate, 144);
      expect(DisplayRefresh.instance.effectiveHz, 144);
    },
  );

  test('syncInterval and ambientInterval scale consistently across high refresh rates', () async {
    addTearDown(
      () => DisplayRefresh.instance.debugSetCapabilities(maxHz: 60, targetHz: 60),
    );
    var notifications = 0;
    void onChange() => notifications++;
    DisplayRefresh.instance.addListener(onChange);
    addTearDown(() => DisplayRefresh.instance.removeListener(onChange));

    for (final (maxHz, targetHz, expectedUs) in [
      (60, 60, 16667),
      (120, 90, 11111),
      (120, 120, 8333),
      (144, 144, 6944),
      (165, 165, 6061),
      (240, 240, 4167),
    ]) {
      DisplayRefresh.instance.debugSetCapabilities(
        maxHz: maxHz,
        targetHz: targetHz,
      );
      expect(DisplayRefresh.instance.syncInterval.inMicroseconds, expectedUs);
      expect(DisplayRefresh.instance.ambientInterval.inMicroseconds, expectedUs);
      final before = notifications;
      await DisplayRefresh.instance.apply(targetHz);
      expect(notifications, before);
    }

    // Setting target above screen max clamps cleanly to screen max.
    DisplayRefresh.instance.debugSetCapabilities(maxHz: 144, targetHz: 240);
    expect(DisplayRefresh.instance.effectiveHz, 144);
    expect(DisplayRefresh.instance.syncInterval.inMicroseconds, 6944);
  });

  testWidgets(
    'AccountAuthCard supports SMS captcha login with validation, resend cooldown and callback',
    (tester) async {
      final calls = <(NeteaseEndpoint, Json)>[];
      var accountChanged = 0;

      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(
            child: Center(
              child: AccountAuthCard(
                autoStart: false,
                call: (endpoint, args) async {
                  calls.add((endpoint, args));
                  return {
                    'status': 200,
                    'body': {'code': 200},
                  };
                },
                onAccountChanged: () => accountChanged++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('短信登录'));
      await tester.pumpAndSettle();
      expect(keyed('sms-phone'), findsOneWidget);
      expect(keyed('sms-code'), findsOneWidget);

      await tester.tap(keyed('sms-send'));
      await tester.pump();
      expect(find.text('请输入正确的手机号'), findsOneWidget);
      expect(calls, isEmpty);

      await tester.enterText(keyed('sms-phone'), '13800138000');
      await tester.tap(keyed('sms-send'));
      await tester.pump();
      expect(calls, hasLength(1));
      expect(calls.first.$1, NeteaseEndpoint.captchaSent);
      expect(calls.first.$2['phone'], '13800138000');
      expect(calls.first.$2['ctcode'], '86');
      expect(find.text('60s'), findsOneWidget);
      expect(find.text('验证码已发送，请查收短信'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      expect(find.text('58s'), findsOneWidget);

      await tester.tap(keyed('sms-submit'));
      await tester.pump();
      expect(find.text('请输入正确的短信验证码'), findsOneWidget);

      await tester.enterText(keyed('sms-code'), '2468');
      await tester.tap(keyed('sms-submit'));
      await tester.pumpAndSettle();

      expect(calls, hasLength(2));
      expect(calls[1].$1, NeteaseEndpoint.loginCellphone);
      expect(calls[1].$2['phone'], '13800138000');
      expect(calls[1].$2['countrycode'], '86');
      expect(calls[1].$2['captcha'], '2468');
      expect(accountChanged, 1);
      expect(find.text('已登录网易云账号'), findsOneWidget);
    },
  );

  test('AdOffer.parse extracts real ad receipt fields and rejects responses missing reqUid or contextInfo', () {
    final valid = AdOffer.parse({
      'extra': {'reqId': 'req-400002'},
      'ads': {
        '400002_0': [
          {
            'title': '品牌激励广告',
            'description': '观看 5 秒领取 30 分钟免费听歌',
            'duration': 5,
            'extJson': '{"contextInfo":{"req_id":"req-400002","slot":"400002_0"},"creativeType":36,"rightsGainMethod":2,"appInfo":{"pkg":"aonia"}}',
          },
        ],
      },
    });
    expect(valid, isNotNull);
    expect(valid!.reqUid, 'req-400002');
    expect(valid.title, '品牌激励广告');
    expect(valid.viewSeconds, 5);
    expect(valid.extraClaimFields['creativeType'], 36);
    expect(valid.extraClaimFields['rightsGainMethod'], 2);
    expect(valid.extraClaimFields['appInfo'], {'pkg': 'aonia'});

    final missingContext = AdOffer.parse({
      'extra': {'reqId': 'req-only'},
      'ads': {
        '400002_0': [
          {'title': '缺少凭据的广告'},
        ],
      },
    });
    expect(missingContext, isNull);

    final status = AdListeningStatus.parse({
      'code': 200,
      'data': {
        'freeListenRemainTime': 1800,
        'rightsGainDuration': 30,
        'todayRemainCount': 4,
      },
    });
    expect(status.remainingLabel, '剩余 30 分钟');
    expect(status.rewardStep, const Duration(minutes: 30));
    expect(status.remainingCount, 4);
  });

  testWidgets(
    'ordinary users see free-listen ad reward banner and claim flow while VIP users do not',
    (tester) async {
      final claimArgs = <Json>[];
      var remainingSeconds = 600;
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          switch (endpoint) {
            case NeteaseEndpoint.loginStatus:
              return {
                'status': 200,
                'body': {
                  'code': 200,
                  'data': {
                    'profile': {
                      'userId': 901,
                      'nickname': '普通听众',
                      'vipType': 0,
                    },
                  },
                },
              };
            case NeteaseEndpoint.userDetail:
              return {
                'status': 200,
                'body': {
                  'code': 200,
                  'profile': {'userId': 901, 'nickname': '普通听众', 'vipType': 0},
                },
              };
            case NeteaseEndpoint.vipInfo:
            case NeteaseEndpoint.vipInfoV2:
              return {
                'status': 200,
                'body': {
                  'code': 200,
                  'data': {
                    'redVipLevel': 0,
                    'associator': {'vipCode': 0, 'expireTime': 0},
                  },
                },
              };
            case NeteaseEndpoint.userPlaylist:
              return {
                'status': 200,
                'body': {'code': 200, 'playlist': const []},
              };
            case NeteaseEndpoint.listenDataTotal:
              return {
                'status': 200,
                'body': {'code': 200, 'data': const {}},
              };
            case NeteaseEndpoint.adListeningRights:
              return {
                'status': 200,
                'body': {
                  'code': 200,
                  'data': {
                    'freeListenRemainTime': remainingSeconds,
                    'todayRemainCount': 3,
                  },
                },
              };
            case NeteaseEndpoint.adGet:
              return {
                'status': 200,
                'body': {
                  'code': 200,
                  'extra': {'reqId': 'real-req-901'},
                  'ads': {
                    '400002_0': [
                      {
                        'title': '星海激励广告',
                        'description': '完整观看后可领取 30 分钟免费听歌',
                        'duration': 5,
                        'extJson': {
                          'contextInfo': {'req_id': 'real-req-901'},
                          'creativeType': 36,
                        },
                      },
                    ],
                  },
                },
              };
            case NeteaseEndpoint.adListeningRightsGain:
              claimArgs.add(args);
              remainingSeconds = 2400;
              return {
                'status': 200,
                'body': {
                  'code': 200,
                  'data': {'message': '已领取 30 分钟免费听歌时长'},
                },
              };
            default:
              return {
                'status': 200,
                'body': {'code': 200},
              };
          }
        };

      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      final appearance = Appearance();
      addTearDown(appearance.dispose);

      // Verify ordinary user sees banner on ProfilePage and cleanly renders at narrow 320px/1.8x
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        AppearanceScope(
          appearance: appearance,
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(1.8),
            ),
            child: CupertinoApp(home: ProfilePage(studio: studio)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(keyed('free-listen-banner'), findsOneWidget);
      expect(find.text('剩余 10 分钟'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Open AdRewardPage, verify button disabled during countdown, then claim after 5s
      await tester.ensureVisible(keyed('open-ad-reward'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('open-ad-reward'));
      await tester.pumpAndSettle();
      expect(find.text('星海激励广告'), findsOneWidget);
      expect(find.text('5s 后可领'), findsOneWidget);
      await tester.ensureVisible(keyed('claim-ad-reward'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('claim-ad-reward'));
      await tester.pump();
      expect(claimArgs, isEmpty);

      await tester.pump(const Duration(seconds: 5));
      expect(find.text('领取听歌时长'), findsOneWidget);
      await tester.ensureVisible(keyed('claim-ad-reward'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('claim-ad-reward'));
      await tester.pumpAndSettle();
      expect(claimArgs, hasLength(1));
      expect(claimArgs.first['reqUid'], 'real-req-901');
      expect(claimArgs.first['uid'], '901');
      expect(claimArgs.first['contextInfo'], {'req_id': 'real-req-901'});
      expect(claimArgs.first['exposureTime'], isA<int>());
      expect(find.text('已领取 30 分钟免费听歌时长'), findsOneWidget);
      await tester.ensureVisible(keyed('ad-remaining-label'));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(keyed('ad-remaining-label')).data, '剩余 40 分钟');

      // Verify Settings also exposes settings-ad-reward for standard user
      await tester.pumpWidget(
        AppearanceScope(
          appearance: appearance,
          child: CupertinoApp(home: AppearancePage(studio: studio)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        keyed('settings-ad-reward'),
        240,
        scrollable: find
            .descendant(
              of: keyed('settings-scroll'),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(keyed('settings-ad-reward'), findsOneWidget);

      // Verify VIP user does NOT see FreeListenBanner or settings-ad-reward
      final vipBackend = TestStudio()
        ..featureCall = (endpoint, args) async {
          switch (endpoint) {
            case NeteaseEndpoint.loginStatus:
              return {
                'status': 200,
                'body': {
                  'code': 200,
                  'data': {
                    'profile': {
                      'userId': 902,
                      'nickname': '黑胶会员',
                      'vipType': 11,
                    },
                  },
                },
              };
            case NeteaseEndpoint.userDetail:
              return {
                'status': 200,
                'body': {
                  'code': 200,
                  'profile': {'userId': 902, 'nickname': '黑胶会员', 'vipType': 11},
                },
              };
            case NeteaseEndpoint.vipInfo:
            case NeteaseEndpoint.vipInfoV2:
              return {
                'status': 200,
                'body': {
                  'code': 200,
                  'data': {
                    'redVipLevel': 6,
                    'associator': {
                      'vipCode': 100,
                      'expireTime': DateTime.now()
                          .add(const Duration(days: 30))
                          .millisecondsSinceEpoch,
                    },
                  },
                },
              };
            case NeteaseEndpoint.userPlaylist:
              return {
                'status': 200,
                'body': {'code': 200, 'playlist': const []},
              };
            case NeteaseEndpoint.listenDataTotal:
              return {
                'status': 200,
                'body': {'code': 200, 'data': const {}},
              };
            default:
              return {
                'status': 200,
                'body': {'code': 200},
              };
          }
        };
      final vipStudio = StudioController(vipBackend);
      addTearDown(vipStudio.dispose);
      await tester.pumpWidget(
        AppearanceScope(
          appearance: appearance,
          child: CupertinoApp(
            home: ProfilePage(
              key: const ValueKey('vip-profile'),
              studio: vipStudio,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(keyed('free-listen-banner'), findsNothing);

      await tester.pumpWidget(
        AppearanceScope(
          appearance: appearance,
          child: CupertinoApp(
            home: AppearancePage(
              key: const ValueKey('vip-settings'),
              studio: vipStudio,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        keyed('features'),
        240,
        scrollable: find
            .descendant(
              of: keyed('settings-scroll'),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(keyed('settings-ad-reward'), findsNothing);
    },
  );

  testWidgets(
    'daily recommendations preview more tracks and refresh without hiding the full list',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1024, 800);
      addTearDown(tester.view.reset);
      final recommendCalls = <Json>[];
      final fullRefresh = Completer<Json>();
      const batchSize = 16;
      var batch = 0;
      List<Json> makeBatch(String prefix, int startId) => [
        for (var i = 0; i < batchSize; i++)
          {'id': startId + i, 'name': '$prefix-$i', 'dt': 180000},
      ];
      Json reply(List<Json> songs) => {
        'status': 200,
        'body': {
          'code': 200,
          'data': {'dailySongs': songs},
        },
      };
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          switch (endpoint) {
            case NeteaseEndpoint.loginStatus:
              return {
                'status': 200,
                'body': {
                  'code': 200,
                  'data': {
                    'profile': {'userId': 501, 'nickname': '日推听众'},
                  },
                },
              };
            case NeteaseEndpoint.recommendSongs:
              recommendCalls.add(args);
              return switch (batch++) {
                0 => reply(makeBatch('日推首轮', 1000)),
                1 => reply(makeBatch('日推次轮', 2000)),
                _ => await fullRefresh.future,
              };
            case NeteaseEndpoint.recommendResource:
              return {
                'status': 200,
                'body': {
                  'code': 200,
                  'recommend': [
                    {'id': 77, 'name': '每日歌单甲', 'trackCount': 12},
                  ],
                },
              };
            default:
              return {
                'status': 200,
                'body': {'code': 200},
              };
          }
        };

      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      final appearance = Appearance();
      addTearDown(appearance.dispose);

      await tester.pumpWidget(
        AppearanceScope(
          appearance: appearance,
          child: CupertinoApp(
            home: CupertinoPageScaffold(
              child: RecommendationPage(studio: studio),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('每日推荐'), findsOneWidget);
      expect(find.byType(TrackRow), findsNWidgets(12));
      expect(find.text('日推首轮-11'), findsOneWidget);
      expect(find.text('日推首轮-12'), findsNothing);
      expect(keyed('refresh-daily-songs'), findsOneWidget);
      expect(recommendCalls, hasLength(1));
      expect(recommendCalls.first.containsKey('afresh'), isFalse);

      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(find.byType(TrackRow), findsNWidgets(8));
      expect(find.text('日推首轮-7'), findsOneWidget);
      expect(find.text('日推首轮-8'), findsNothing);
      expect(
        tester.widget<TrackRow>(find.byType(TrackRow).first).playlist,
        hasLength(batchSize),
      );

      // Refresh directly on home page
      await tester.tap(keyed('refresh-daily-songs'));
      await tester.pumpAndSettle();
      expect(recommendCalls, hasLength(2));
      expect(recommendCalls[1]['afresh'], isTrue);
      expect(find.text('日推次轮-0'), findsOneWidget);

      // Open full daily songs page and refresh there; verify update syncs back
      await tester.tap(find.text('查看全部'));
      await tester.pumpAndSettle();
      expect(keyed('refresh-daily-songs-full'), findsOneWidget);
      final scroll = find.byType(Scrollable).first;
      final last = keyed('track-cloud:2015');
      await tester.scrollUntilVisible(last, 150, scrollable: scroll);
      expect(last.hitTestable(), findsOneWidget);
      tester.state<ScrollableState>(scroll).position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(keyed('refresh-daily-songs-full'));
      await tester.pumpAndSettle();
      expect(recommendCalls, hasLength(3));
      expect(recommendCalls[2]['afresh'], isTrue);
      expect(find.text('日推次轮-0'), findsOneWidget);
      expect(find.byType(TrackListSkeleton), findsNothing);
      fullRefresh.complete(reply(makeBatch('日推三轮', 3000)));
      await tester.pumpAndSettle();
      expect(find.text('日推三轮-0'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('日推三轮-0'), findsOneWidget);

      // Signed-out recommendation page shows 推荐新歌 without daily refresh button
      final guestStudio = StudioController(TestStudio());
      addTearDown(guestStudio.dispose);
      await tester.pumpWidget(
        AppearanceScope(
          appearance: appearance,
          child: CupertinoApp(
            home: CupertinoPageScaffold(
              child: RecommendationPage(
                key: const ValueKey('guest-recommendation'),
                studio: guestStudio,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('推荐新歌'), findsOneWidget);
      expect(keyed('refresh-daily-songs'), findsNothing);
    },
  );

  testWidgets(
    'mobile full player auto-hides the line controls and wakes on pointer activity',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final studio = StudioController(TestStudio());
      addTearDown(studio.dispose);
      await studio.play(fixtureTracks.first, fixtureTracks);
      late BuildContext host;
      await tester.pumpWidget(
        CupertinoApp(
          home: Builder(
            builder: (context) {
              host = context;
              return const SizedBox();
            },
          ),
        ),
      );
      unawaited(openFullPlayer(host, studio));
      await tester.pumpAndSettle();

      // Advance well past the mobile idle delay in portrait.
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(keyed('exit-fullscreen').hitTestable(), findsNothing);
      final portraitFade = tester.widget<AnimatedOpacity>(
        find
            .ancestor(
              of: keyed('portrait-song-header'),
              matching: find.byType(AnimatedOpacity),
            )
            .first,
      );
      expect(portraitFade.opacity, 0);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(190, 410));
      await mouse.moveTo(const Offset(191, 411));
      await tester.pump();
      expect(keyed('exit-fullscreen').hitTestable(), findsOneWidget);
      await tester.pumpAndSettle();

      // Rotate to landscape and verify its progress rail also auto-hides.
      tester.view.physicalSize = const Size(844, 390);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(keyed('exit-fullscreen').hitTestable(), findsNothing);
      final landscapeFade = tester.widget<AnimatedOpacity>(
        find
            .ancestor(
              of: keyed('landscape-transport-rail'),
              matching: find.byType(AnimatedOpacity),
            )
            .first,
      );
      expect(landscapeFade.opacity, 0);

      await mouse.moveTo(const Offset(420, 195));
      await tester.pump();
      await tester.tap(keyed('exit-fullscreen'));
      await tester.pumpAndSettle();
      await mouse.removePointer();
    },
  );

  testWidgets(
    'mobile mini player gives song title generous space and desktop transport sits balanced',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final longTrack = StudioTrack.fromCloud(const {
        'id': 9001,
        'name': '给你呀（又名：for ya）',
        'dt': 185000,
        'ar': [
          {'id': 1, 'name': '蒋小呢'},
        ],
      })!;
      final studio = StudioController(TestStudio());
      addTearDown(studio.dispose);
      await studio.play(longTrack, [longTrack]);

      await tester.pumpWidget(
        CupertinoApp(
          home: Center(
            child: SizedBox(
              width: 358,
              child: MiniPlayer(studio: studio, onOpen: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final titleFinder = find.descendant(
        of: keyed('open-player'),
        matching: find.text(longTrack.title),
      );
      expect(titleFinder, findsOneWidget);
      // Title text must have generous horizontal width on a 390dp phone screen (358dp capsule).
      final titleBox = tester.getRect(titleFinder);
      expect(titleBox.width, greaterThanOrEqualTo(140));
      expect(keyed('mini-play'), findsOneWidget);
      expect(keyed('mini-queue'), findsOneWidget);
      expect(keyed('mini-more'), findsOneWidget);
      expect(keyed('mini-progress'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Switch to desktop wide layout and verify transport icons are nudged down cleanly.
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      await tester.pumpWidget(
        CupertinoApp(
          home: Center(
            child: SizedBox(
              width: 860,
              child: MiniPlayer(studio: studio, onOpen: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final miniRect = tester.getRect(keyed('mini-glass'));
      final transportRect = tester.getRect(find.byType(TransportControls));
      expect(transportRect.top - miniRect.top, greaterThanOrEqualTo(10));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'mobile fullscreen uses one working bottom transport rail in each landscape style',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final appearance = Appearance()..setFullVinyl(FullVinylStyle.topRight);
      addTearDown(appearance.dispose);
      final backend = TestStudio();
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.play(fixtureTracks.first, fixtureTracks);
      late BuildContext host;
      await tester.pumpWidget(
        AppearanceScope(
          appearance: appearance,
          child: CupertinoApp(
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

      // Portrait must NOT switch to the vinyl style.
      expect(keyed('full-vinyl-disc'), findsNothing);
      expect(keyed('portrait-song-header'), findsOneWidget);
      expect(keyed('full-progress'), findsOneWidget);
      expect(keyed('mini-glass'), findsNothing);

      tester.view.physicalSize = const Size(844, 390);
      for (final style in FullVinylStyle.values) {
        appearance.setFullVinyl(style);
        await tester.pumpAndSettle();
        expect(
          keyed('full-vinyl-disc'),
          style == FullVinylStyle.classic ? findsNothing : findsOneWidget,
        );
        expect(keyed('exit-fullscreen').hitTestable(), findsOneWidget);
        expect(keyed('mini-glass'), findsNothing);
        final rail = keyed('landscape-transport-rail');
        for (final control in [
          keyed('full-progress'),
          find.byType(TransportControls),
        ]) {
          expect(control, findsOneWidget);
          expect(find.descendant(of: rail, matching: control), findsOneWidget);
        }
        backend.output.calls.clear();
        await tester.tap(keyed('full-progress'));
        await tester.pumpAndSettle();
        expect(
          backend.output.calls.where((call) => call.startsWith('seek:')),
          hasLength(1),
        );
        expect(tester.takeException(), isNull);
      }

      await tester.tap(keyed('exit-fullscreen'));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'glass popovers use frosted glass diffusion and PlayerSheet places audio FX in top-right header',
    (tester) async {
      final studio = StudioController(TestStudio());
      addTearDown(studio.dispose);
      await studio.play(fixtureTracks.first, fixtureTracks);
      late BuildContext host;
      await tester.pumpWidget(
        CupertinoApp(
          home: Builder(
            builder: (context) {
              host = context;
              return const SizedBox.expand();
            },
          ),
        ),
      );
      unawaited(
        glassPopover<void>(
          host,
          const Rect.fromLTWH(200, 200, 40, 40),
          title: '测试菜单',
          builder: (_) => const Text('菜单项'),
        ),
      );
      await tester.pumpAndSettle();
      final card = tester.widget<LiquidSurface>(keyed('glass-popover-card'));
      expect(card.diffusion, greaterThanOrEqualTo(20));
      expect(card.density, lessThanOrEqualTo(.70));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Cache defaults to 2 GB and supports up to 5 GB.
      expect(MediaCache.defaultLimit, 2048 * MediaCache.mib);
      expect(MediaCache.limits.last, 5120 * MediaCache.mib);

      // PlayerSheet omits sheet-audio-fx from the top-right header row.
      final fxBackend = _FxTestStudio();
      final fxStudio = StudioController(fxBackend);
      addTearDown(fxStudio.dispose);
      await fxStudio.play(fixtureTracks.first, fixtureTracks);
      await tester.pumpWidget(
        CupertinoApp(
          home: Center(
            child: SizedBox(
              width: 820,
              height: 600,
              child: PlayerSheet(studio: fxStudio),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(keyed('sheet-audio-fx'), findsNothing);
      expect(keyed('close-sheet'), findsOneWidget);
    },
  );

  testWidgets(
    'AdRewardApi parses real NetEase ad payloads and opens interactive verification dialog on challenge',
    (tester) async {
      final realStatus = AdListeningStatus.parse({
        'code': 200,
        'data': {
          'rightsRemainingTime': 1440000,
          'rightsUpperLimit': false,
          'rightsTrackExtJson': '{"rightType":"1","source":130}',
          'cardContent': {
            'cardTopRightDesc': '浏览小视频，获取免费听时长',
            'unit': '分钟',
            'amount': 30,
          },
        },
      });
      expect(realStatus.remaining.inMinutes, 24);
      expect(realStatus.rewardStep.inMinutes, 30);
      expect(realStatus.source, 130);
      expect(realStatus.summary, '浏览小视频，获取免费听时长');

      final offer = AdOffer.parse({
        'code': 200,
        'ads': {
          '400002_0': {
            'content': '抖音商城',
            'text': '上抖音商城领限时好券',
            'picUrl': 'https://example.test/ad.jpg',
            'reqId': 'adx_req=very-long-tracking-blob',
            'creativeType': 2,
            'listeningRightsInfo': {'rightsGainMethod': 4, 'clickStayTime': 8},
            'extJson': jsonEncode({
              'contextInfo': {
                'req_id': '3dd755228d1a4874b42036864e8b6f3c',
                'ad_id': 1159442,
              },
            }),
          },
        },
      }, status: realStatus);
      expect(offer, isNotNull);
      expect(offer!.reqUid, '3dd755228d1a4874b42036864e8b6f3c');
      expect(offer.title, '抖音商城');
      expect(offer.viewSeconds, 10);
      expect(offer.extraClaimFields['rightsGainMethod'], 4);
      expect(offer.extraClaimFields['source'], 130);

      // Verify security verification challenge pops up dialog cleanly.
      var adAttempts = 0;
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          if (endpoint == NeteaseEndpoint.adListeningRights) {
            return {
              'status': 200,
              'body': {
                'code': 200,
                'data': {'rightsRemainingTime': 0},
              },
            };
          }
          if (endpoint == NeteaseEndpoint.adGet) {
            adAttempts++;
            if (adAttempts == 1) {
              return {
                'status': 400,
                'body': {
                  'code': -462,
                  'message': '请完成图形验证',
                  'data': {'url': 'https://st.music.163.com/verify-test'},
                },
              };
            }
            return {
              'status': 200,
              'body': {
                'code': 200,
                'ads': {
                  '400002_0': {
                    'content': '测试品牌',
                    'text': '测试广告文案',
                    'extJson': jsonEncode({
                      'contextInfo': {'req_id': 'uuid-after-verify'},
                    }),
                  },
                },
              },
            };
          }
          return {
            'status': 200,
            'body': {'code': 200},
          };
        };
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await tester.pumpWidget(
        CupertinoApp(
          home: AdRewardPage(studio: studio, uid: '18000642663'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('网易云安全验证'), findsOneWidget);
      await tester.tap(keyed('confirm-security-verified'));
      await tester.pumpAndSettle();
      expect(adAttempts, 2);
      expect(find.text('测试品牌'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'settings bottom renders GitHub card with Aonia README and highlighted contributors',
    (tester) async {
      final appearance = Appearance();
      addTearDown(appearance.dispose);
      final studio = StudioController(TestStudio());
      addTearDown(studio.dispose);
      await tester.pumpWidget(
        AppearanceScope(
          appearance: appearance,
          child: CupertinoApp(home: AppearancePage(studio: studio)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        keyed('settings-github-card'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(keyed('settings-github-card'), findsOneWidget);
      expect(find.text('Aonia'), findsOneWidget);
      expect(find.text('README'), findsOneWidget);
      expect(keyed('github-contributor-FerKim'), findsOneWidget);
      expect(keyed('github-contributor-Ceality'), findsOneWidget);
      expect(keyed('github-contributor-Falliiing'), findsOneWidget);
      expect(find.text('作者 · Author'), findsOneWidget);
      expect(find.text('核心贡献者'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'playlist ellipsis menu supports sharing public and private playlists with privacy upgrade',
    (tester) async {
      final calls = <NeteaseEndpoint>[];
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async {
          calls.add(endpoint);
          if (endpoint == NeteaseEndpoint.loginStatus) {
            return {
              'status': 200,
              'body': {
                'data': {
                  'profile': {'userId': 1001, 'nickname': 'FerKim'},
                },
              },
            };
          }
          if (endpoint == NeteaseEndpoint.playlistDetail) {
            return {
              'status': 200,
              'body': {
                'code': 200,
                'playlist': {
                  'id': 88801,
                  'name': '私密收藏夹',
                  'userId': 1001,
                  'privacy': 10,
                  'trackCount': 1,
                  'tracks': [fixtureRecords.first],
                  'trackIds': [
                    {'id': fixtureRecords.first['id']},
                  ],
                },
              },
            };
          }
          return {
            'status': 200,
            'body': {'code': 200},
          };
        };
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      const privateList = SocialPlaylist(
        '88801',
        '私密收藏夹',
        null,
        1,
        owner: '1001',
        ownerName: 'FerKim',
        privacy: 10,
      );
      await tester.pumpWidget(
        CupertinoApp(
          home: SocialPlaylistPage(studio: studio, playlist: privateList),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(keyed('playlist-more'));
      await tester.pumpAndSettle();
      expect(find.text('分享歌单'), findsOneWidget);

      await tester.tap(find.text('分享歌单'));
      await tester.pumpAndSettle();
      expect(find.text('私密歌单分享'), findsOneWidget);
      expect(find.text('公开歌单并分享'), findsOneWidget);

      await tester.tap(find.text('公开歌单并分享'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('公开并继续'));
      await tester.pumpAndSettle();
      expect(calls, contains(NeteaseEndpoint.playlistPrivacy));
      expect(find.text('分享给私信好友'), findsOneWidget);
      expect(find.text('分享到云村动态'), findsOneWidget);
      expect(find.text('复制歌单链接'), findsOneWidget);

      await tester.tap(find.text('分享到云村动态'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('发布分享'));
      await tester.pumpAndSettle();
      expect(calls, contains(NeteaseEndpoint.shareResource));
    },
  );

  testWidgets(
    'active lyric keeps multi-layer accent glow and disables it at high contrast',
    (tester) async {
      const active = '此刻正在发光的歌词', next = '下一句歌词';
      TextStyle styleOf(String line) => tester
          .widget<AnimatedDefaultTextStyle>(
            find.ancestor(
              of: find.text(line),
              matching: find.byType(AnimatedDefaultTextStyle),
            ),
          )
          .style;

      for (final (brightness, high) in [
        (Brightness.light, false),
        (Brightness.dark, false),
        (Brightness.dark, true),
      ]) {
        await tester.pumpWidget(
          CupertinoApp(
            theme: CupertinoThemeData(brightness: brightness),
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(highContrast: high),
                child: const SyncedLyrics(
                  active: 1,
                  lines: [
                    LyricLine(Duration.zero, '前奏'),
                    LyricLine(Duration(seconds: 5), active),
                    LyricLine(Duration(seconds: 10), next),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final shadows = styleOf(active).shadows!;
        expect(styleOf(next).shadows!.every((s) => s.color.a == 0), isTrue);
        expect(shadows, hasLength(3));
        if (high) {
          expect(shadows.every((s) => s.color.a == 0), isTrue);
        } else {
          expect(shadows.map((s) => s.blurRadius).toList(), [8.0, 20.0, 38.0]);
          expect(shadows.first.color.a, greaterThan(.5));
          expect(shadows.first.color.a, greaterThan(shadows[1].color.a));
          expect(shadows[1].color.a, greaterThan(shadows[2].color.a));
          expect(shadows.last.color.a, greaterThan(.2));
        }
      }
    },
  );

  testWidgets(
    'defaults to Graphite tint, balanced glass finish, and spatial under 实验与开发',
    (tester) async {
      final look = Appearance();
      addTearDown(look.dispose);
      expect(look.tint, StudioTint.graphite);
      expect(GlassFinish.values.map((f) => f.label).toList(), const [
        '通透',
        '均衡',
        '浓郁',
      ]);
      expect(look.finish, GlassFinish.balanced);
      expect(look.finish.index, 1);
      expect(look.finish.liquid, isFalse);
      expect(LyricScene.focus.label, '双句');

      final studio = StudioController(TestStudio());
      addTearDown(studio.dispose);
      await tester.pumpWidget(
        AppearanceScope(
          appearance: look,
          child: ListenableBuilder(
            listenable: look,
            builder: (_, _) =>
                CupertinoApp(home: AppearancePage(studio: studio)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Standalone 音效 section removed; 空间补算 & 补算歌单 now live in 实验与开发.
      expect(find.text('音效'), findsNothing);
      final scroll = find
          .descendant(
            of: keyed('settings-scroll'),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('实验与开发'),
        240,
        scrollable: scroll,
      );
      await tester.pumpAndSettle();
      expect(find.text('实验与开发'), findsOneWidget);
      expect(find.text('空间补算'), findsOneWidget);
      expect(find.text('补算歌单'), findsOneWidget);
    },
  );

  testWidgets(
    'song cover app background mode renders live cover with blur and persists',
    (tester) async {
      final root = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('aonia-cover-bg-'),
      ))!;
      addTearDown(() => root.delete(recursive: true));
      final look = Appearance(directory: root);
      addTearDown(look.dispose);
      final coverBytes = Uint8List.fromList(const [
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
        0x00,
        0x00,
        0x00,
        0x0D,
        0x49,
        0x48,
        0x44,
        0x52,
        0x00,
        0x00,
        0x00,
        0x01,
        0x00,
        0x00,
        0x00,
        0x01,
        0x08,
        0x06,
        0x00,
        0x00,
        0x00,
        0x1F,
        0x15,
        0xC4,
        0x89,
        0x00,
        0x00,
        0x00,
        0x0D,
        0x49,
        0x44,
        0x41,
        0x54,
        0x78,
        0x9C,
        0x63,
        0x60,
        0x60,
        0xF8,
        0x0F,
        0x00,
        0x01,
        0x04,
        0x01,
        0x00,
        0x18,
        0xDD,
        0x8D,
        0xB4,
        0x00,
        0x00,
        0x00,
        0x00,
        0x49,
        0x45,
        0x4E,
        0x44,
        0xAE,
        0x42,
        0x60,
        0x82,
      ]);
      look.setTrackCoverBackground('track-1', MemoryImage(coverBytes));

      await tester.pumpWidget(
        AppearanceScope(
          appearance: look,
          child: ListenableBuilder(
            listenable: look,
            builder: (_, _) => CupertinoApp(
              home: GlassPage(
                color: const Color(0xfff6f7fa),
                child: SafeArea(
                  child: SingleChildScrollView(
                    child: AppBackgroundEditor(model: look),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(keyed('app-background-layer'), findsNothing);

      await tester.runAsync(() async {
        look.setAppBackgroundMode(AppBackgroundMode.cover);
        await look.settled;
      });
      await tester.pumpAndSettle();

      expect(look.appBackgroundMode, AppBackgroundMode.cover);
      expect(keyed('app-background-layer'), findsOneWidget);
      expect(keyed('app-background-blur-slider'), findsOneWidget);

      final restored = Appearance(directory: root);
      addTearDown(restored.dispose);
      await tester.runAsync(restored.restore);
      expect(restored.appBackgroundMode, AppBackgroundMode.cover);
    },
  );

  testWidgets(
    'SearchPage runs debounced live search and suggestions as the user types',
    (tester) async {
      final suggested = <String>[];
      final backend = TestStudio()
        ..remoteSearch = (term) async {
          return [
            if (term.contains('长发'))
              const StudioTrack(
                id: 'cloud:999',
                title: '长发女孩',
                artist: '测试歌手',
                duration: Duration(minutes: 3),
              ),
          ];
        }
        ..featureCall = (endpoint, args) async {
          if (endpoint == NeteaseEndpoint.searchSuggest) {
            suggested.add('${args['keywords']}');
            return {
              'status': 200,
              'body': {
                'code': 200,
                'result': {
                  'allMatch': [
                    {'keyword': '长发女孩'},
                  ],
                },
              },
            };
          }
          return {
            'status': 200,
            'body': {'code': 200, 'result': {}},
          };
        };
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await tester.pumpWidget(CupertinoApp(home: SearchPage(studio: studio)));
      await tester.pumpAndSettle();

      await tester.enterText(keyed('search-input'), '长发');
      await tester.pump(const Duration(milliseconds: 100));
      expect(backend.terms, isEmpty);

      await tester.pump(const Duration(milliseconds: 260));
      await tester.pumpAndSettle();

      expect(backend.terms, ['长发']);
      expect(suggested, ['长发']);
      expect(keyed('search-suggestions'), findsOneWidget);
      expect(find.text('长发女孩'), findsWidgets);
    },
  );

  testWidgets(
    'Dual-line focus lyrics render active and upcoming lines with tap-to-seek',
    (tester) async {
      final backend = TestStudio();
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.play(fixtureTracks.first, fixtureTracks);
      final lines = parseLyrics('[00:01.00]第一句风声\n[00:05.00]第二句海浪');

      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(
            child: LyricView(
              lines: lines,
              studio: studio,
              density: LyricDensity.focus,
            ),
          ),
        ),
      );
      backend.output.positions.add(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(find.text('第一句风声'), findsOneWidget);
      expect(find.text('第二句海浪'), findsOneWidget);
      expect(
        find.byKey(const ValueKey(('focus-next-line', 1))),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey(('focus-next-line', 1))));
      await tester.pumpAndSettle();
      expect(backend.output.calls, contains('seek:5000'));
    },
  );

  testWidgets(
    'SyncedLyrics applies progressive depth-of-field blur above and below active line',
    (tester) async {
      final lines = parseLyrics(
        '[00:00]远上第一行\n'
        '[00:02]近上第二行\n'
        '[00:04]当前高亮句\n'
        '[00:06]近下第四行\n'
        '[00:08]远下第五行',
      );
      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(
            child: SyncedLyrics(
              lines: lines,
              active: 2,
              density: LyricDensity.standard,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      ImageFiltered blurFor(String text) => tester.widget<ImageFiltered>(
        find
            .ancestor(of: find.text(text), matching: find.byType(ImageFiltered))
            .first,
      );

      expect(blurFor('当前高亮句').enabled, isFalse);
      expect(blurFor('近上第二行').enabled, isTrue);
      expect(blurFor('远上第一行').enabled, isTrue);
      expect(blurFor('近下第四行').enabled, isTrue);
      expect(blurFor('远下第五行').enabled, isTrue);
    },
  );

  testWidgets(
    'Word-timed lyrics render continuous left-to-right karaoke sweep painter',
    (tester) async {
      final backend = TestStudio();
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.play(fixtureTracks.first, fixtureTracks);
      final lines = parseLyrics(
        '[0,2400](0,1200,0)Angel (1200,1200,0)steps\n[2400,1200](2400,1200,0)next',
      );
      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(
            child: LyricView(
              lines: lines,
              studio: studio,
              density: LyricDensity.standard,
            ),
          ),
        ),
      );
      backend.output.positions.add(const Duration(milliseconds: 600));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 48));

      expect(keyed('word-timed-lyric'), findsOneWidget);
      expect(keyed('karaoke-sweep-paint'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}

class _FxTestAudio extends TestAudio implements AudioFxOutput {
  @override
  void setAudioFx(int preset, double intensity) {}
}

class _FxTestStudio extends TestStudio {
  final _fx = _FxTestAudio();
  @override
  TestAudio get output => _fx;
}
