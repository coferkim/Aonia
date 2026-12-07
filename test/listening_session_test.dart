import 'dart:async';
import 'dart:io';

import 'package:aonia/api/netease.dart';
import 'package:aonia/features/social.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/playback_memory.dart';
import 'package:aonia/studio/recent_history.dart';
import 'package:aonia/studio/thread_reads.dart';
import 'package:aonia/studio/together.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/full_player.dart';
import 'package:aonia/ui/recognition_page.dart';
import 'package:aonia/ui/recent_plays.dart';
import 'package:aonia/ui/lyric_view.dart';
import 'package:aonia/ui/record_widgets.dart';
import 'package:aonia/ui/social_profile.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'social_test.dart' show viewer, peer, login, ok;
import 'support/studio_fixture.dart';
import 'widget_test.dart' show keyed;

Future<Directory> scratch() async {
  final folder = await Directory.systemTemp.createTemp('aonia-listening-test');
  addTearDown(() => folder.delete(recursive: true));
  return folder;
}

Json roomState({String id = 'room-A', Map? state}) => {
  'inRoom': true,
  'roomInfo': {
    'roomId': id,
    'creatorId': 10,
    'roomUsers': [viewer, peer],
  },
  'playInfo': ?state,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'read receipts persist per account but a new message is unread',
    () async {
      final folder = await scratch();
      final receipts = ThreadReads(folder);
      const sender = SocialUser('21', '潮声');
      const old = SocialThread(sender, '你好', 3, 'message:12');
      const fresh = SocialThread(sender, '你好', 1, 'message:13');
      await receipts.mark('10', old);
      final reopened = ThreadReads(folder);
      Future<int> badge(String owner, SocialThread row) async =>
          (await reopened.apply(owner, SocialPage([row]))).items.single.unread;
      expect(await badge('10', old), 0);
      expect(await badge('10', fresh), 1);
      expect(await badge('11', old), 3);
      expect(
        await File.fromUri(folder.uri.resolve('read-10.json')).readAsString(),
        isNot(contains('message:12')),
      );
    },
  );

  test('recent counts prefer service data and only report actual local plays as fallback', () async {
    final folder = await scratch();
    final api = SocialApi(
      (endpoint, args) async => switch (endpoint) {
        NeteaseEndpoint.recordRecentSong => ok({
          'data': {
            'list': [
              for (final (index, track) in fixtureRecords.indexed)
                {
                  'data': track,
                  'playTime': 50,
                  'playCount': ?(index == 0 ? 4 : null),
                },
            ],
          },
        }),
        NeteaseEndpoint.userRecord => ok({
          'allData': [
            for (final track in fixtureRecords.take(2))
              {'song': track, 'playCount': 19},
          ],
        }),
        _ => throw StateError(endpoint.name),
      },
    );
    final rows = await api.countedFootprints('10');
    expect(rows.map((row) => row.count), [4, 19, null]);
    final history = RecentHistory(folder);
    await Future.wait([
      history.played('10', '103'),
      history.played('10', '103'),
    ]);
    expect((await history.visible('10', rows)).last.deviceCount, 2);
    expect((await history.visible('11', rows)).last.deviceCount, 0);
    await history.removeMany('10', [rows.first, rows.last]);
    final after = RecentHistory(folder);
    expect((await after.visible('10', rows)).single.track.id, rows[1].track.id);
    expect(await after.visible('11', rows), hasLength(3));
    expect(
      (await after.visible('10', [
        HeardTrack(rows.last.track, 51),
      ])).single.deviceCount,
      2,
    );
  });

  test('disabled together makes no room calls after restart; late status is ignored', () async {
    final folder = await scratch();
    final waiting = Completer<Json>(), started = Completer<void>();
    var statusCalls = 0;
    final backend = TestStudio()
      ..featureCall = (endpoint, args) async {
        if (endpoint == NeteaseEndpoint.loginStatus) return login(viewer);
        if (endpoint == NeteaseEndpoint.listentogetherStatus) {
          statusCalls++;
          started.complete();
          return waiting.future;
        }
        return ok({});
      };
    final first = StudioController(backend, memory: PlaybackMemory(folder));
    addTearDown(first.dispose);
    await first.together.start();
    expect(statusCalls, 0);
    final pending = first.together.setEnabled(true);
    await started.future;
    await first.together.setEnabled(false);
    waiting.complete(ok({'data': roomState()}));
    await pending;
    expect(first.together.room, isNull);
    final second = StudioController(backend, memory: PlaybackMemory(folder));
    addTearDown(second.dispose);
    await second.together.start();
    expect(second.together.enabled, isFalse);
    expect(statusCalls, 1);
  });

  test('switching users cannot attach the previous account room', () async {
    final waiting = Completer<Json>(),
        started = Completer<void>(),
        switched = Completer<void>();
    var currentUser = viewer;
    final backend = TestStudio()
      ..featureCall = (endpoint, args) async {
        if (endpoint == NeteaseEndpoint.loginStatus) return login(currentUser);
        if (endpoint == NeteaseEndpoint.listentogetherStatus) {
          if (!started.isCompleted) {
            started.complete();
            return waiting.future;
          }
          switched.complete();
          return ok({
            'data': {'inRoom': false},
          });
        }
        return ok({});
      };
    final studio = StudioController(backend);
    addTearDown(studio.dispose);
    final first = studio.together.setEnabled(true);
    await started.future;
    currentUser = {'userId': 11, 'nickname': '第二个账号'};
    studio.refreshAccount();
    await switched.future;
    waiting.complete(ok({'data': roomState()}));
    await first;
    expect(studio.together.owner, '11');
    expect(studio.together.room, isNull);
  });

  test('restoring room queue and pause is silent; local play sends only its command', () async {
    final commands = <Json>[];
    final backend = TestStudio()
      ..featureCall = (endpoint, args) async {
        switch (endpoint) {
          case NeteaseEndpoint.loginStatus:
            return login(viewer);
          case NeteaseEndpoint.listentogetherStatus:
            return ok({'data': roomState()});
          case NeteaseEndpoint.listentogetherRoomCheck:
            return ok({
              'data': {
                'playInfo': {
                  'targetSongId': 102,
                  'playStatus': 'PAUSE',
                  'progress': 4500,
                },
              },
            });
          case NeteaseEndpoint.listentogetherSyncPlaylistGet:
            return ok({
              'data': {
                'playlist': {
                  'displayList': {
                    'result': [101, 102],
                  },
                },
              },
            });
          case NeteaseEndpoint.songDetail:
            return ok({
              'songs': fixtureRecords.take(2).toList().reversed.toList(),
            });
          case NeteaseEndpoint.listentogetherPlayCommand:
          case NeteaseEndpoint.listentogetherSyncListCommand:
            commands.add(args);
            return ok({});
          default:
            return ok({});
        }
      };
    final studio = StudioController(backend);
    addTearDown(studio.dispose);
    await studio.together.setEnabled(true);
    expect(studio.queue.map((track) => track.remoteId), ['101', '102']);
    expect(studio.current!.remoteId, '102');
    expect(studio.playing, isFalse);
    expect(backend.played, isEmpty);
    expect(studio.timeline.value.position.inMilliseconds, 4500);
    expect(commands, isEmpty);
    await studio.setSystemPlaying(true);
    await Future<void>.delayed(Duration.zero);
    expect(commands.single['commandType'], 'PLAY');
    expect(commands.single['targetSongId'], '102');
  });

  test('room refresh does not access inbox or send messages; invitations round-trip', () async {
    final calls = <NeteaseEndpoint>[];
    final backend = TestStudio()
      ..featureCall = (endpoint, args) async {
        calls.add(endpoint);
        return switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(viewer),
          NeteaseEndpoint.listentogetherStatus => ok({'data': roomState()}),
          _ => ok({}),
        };
      };
    final studio = StudioController(backend);
    addTearDown(studio.dispose);
    final room = studio.together;
    await room.setEnabled(true);
    await room.refresh();
    expect(calls, isNot(contains(NeteaseEndpoint.msgPrivateHistory)));
    expect(calls, isNot(contains(NeteaseEndpoint.sendText)));
    final invite = room.room!.invite('10', '101');
    expect(TogetherRoom.parseInvite(invite.toString()), (
      room: 'room-A',
      inviter: '10',
    ));
    expect(
      TogetherRoom.parseInvite(
        'https://example.org${invite.path}?${invite.query}',
      ),
      isNull,
    );
  });

  test('guest follows room track changes and paused seeks without echoing commands', () async {
    var remote = <String, Object>{
      'targetSongId': 101,
      'playStatus': 'PLAY',
      'progress': 12000,
      'serverSeq': 3,
    };
    final commands = <Json>[];
    final backend = TestStudio()
      ..featureCall = (endpoint, args) async => switch (endpoint) {
        NeteaseEndpoint.loginStatus => login(peer),
        NeteaseEndpoint.listentogetherStatus => ok({'data': roomState()}),
        NeteaseEndpoint.listentogetherRoomCheck => ok({
          'data': {'playInfo': remote},
        }),
        NeteaseEndpoint.songDetail => ok({'songs': fixtureRecords}),
        NeteaseEndpoint.listentogetherPlayCommand => () {
          commands.add(args);
          return ok({});
        }(),
        _ => ok({}),
      };
    final studio = StudioController(backend);
    addTearDown(studio.dispose);
    await studio.together.setEnabled(true);
    expect(studio.together.allowAutomaticAdvance, isFalse);
    expect(studio.current!.remoteId, '101');
    expect(studio.playing, isTrue);
    expect(studio.timeline.value.position.inMilliseconds, closeTo(12000, 200));

    remote = {
      'songId': 102,
      'playStatus': 'PAUSE',
      'progress': 6000,
      'serverSeq': 4,
    };
    await studio.together.refresh();
    expect(studio.current!.remoteId, '102');
    expect(studio.playing, isFalse);
    expect(studio.timeline.value.position.inMilliseconds, 6000);
    remote = {...remote, 'progress': 6210, 'serverSeq': 5};
    await studio.together.refresh();
    expect(studio.timeline.value.position.inMilliseconds, 6210);
    remote = {...remote, 'progress': 100, 'serverSeq': 4};
    await studio.together.refresh();
    expect(studio.timeline.value.position.inMilliseconds, 6210);
    expect(commands, isEmpty);
  });

  test('custom colors parse exact RGB values and reject invalid channels', () {
    for (final value in [
      '#0AC8FF',
      '0ac8ff',
      '10,200,255',
      'rgb(10, 200, 255)',
    ]) {
      expect(Appearance.parseRgb(value), 0x0ac8ff);
    }
    for (final value in ['#fff', 'rgb(1,2,256)', '1, -2, 3', 'zzzzzz']) {
      expect(Appearance.parseRgb(value), isNull);
    }
  });

  test(
    'theme restores imported typeface, exact color and scale after restart',
    () async {
      final folder = await scratch();
      final before = Appearance(directory: folder);
      addTearDown(before.dispose);
      final font = await rootBundle.load(
        'packages/cupertino_icons/assets/CupertinoIcons.ttf',
      );
      await before.importFont(
        font.buffer.asUint8List(font.offsetInBytes, font.lengthInBytes),
        'preview.ttf',
      );
      before.setRgb(0x2075e2);
      before.setScale(1.25);
      await before.settled;
      final after = Appearance(directory: folder);
      addTearDown(after.dispose);
      await after.restore();
      expect(after.fontName, 'preview.ttf');
      expect(after.fontId, before.fontId);
      expect(after.fontId, hasLength(64));
      expect(
        await File.fromUri(folder.uri.resolve('fonts/${after.fontId}.font'))
            .length(),
        font.lengthInBytes,
      );
      expect(after.fontScale, 1.25);
      expect(after.accent(true), const Color(0xff2075e2));
      after.change(Brightness.dark, StudioTint.cobalt, preset: true);
      after.resetFont();
      await after.settled;
      final reset = Appearance(directory: folder);
      addTearDown(reset.dispose);
      await reset.restore();
      expect(reset.rgb, isNull);
      expect(reset.fontId, isNull);
      expect(reset.tint, StudioTint.cobalt);
      expect(reset.accent(true), StudioTint.cobalt.dark);
    },
  );

  testWidgets(
    'recent plays on mobile keeps a cancelled selection and confirms both removals',
    (tester) async {
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(viewer),
          NeteaseEndpoint.recordRecentSong => ok({
            'data': {
              'list': [
                for (final track in fixtureRecords)
                  {'data': track, 'playCount': 17, 'playTime': 123},
              ],
            },
          }),
          _ => ok({}),
        };
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await tester.pumpWidget(
        CupertinoApp(
          home: RecentPlays(studio: studio, uid: '10', dates: true),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder item) async {
        await tester.tap(item);
        await tester.pumpAndSettle();
      }

      await tap(find.text('批量选择'));
      await tap(keyed('track-cloud:101'));
      await tap(keyed('track-cloud:102'));
      await tap(find.text('删除 (2)'));
      await tap(find.text('取消').hitTestable().last);
      expect(keyed('track-cloud:101'), findsOneWidget);
      await tap(find.text('删除 (2)'));
      await tap(keyed('feature-confirm'));
      expect(keyed('track-cloud:101'), findsNothing);
      expect(keyed('track-cloud:102'), findsNothing);
      expect(keyed('track-cloud:103'), findsOneWidget);
      expect(backend.played, isEmpty);
    },
  );

  testWidgets(
    'a cancelled capture never starts a match; no-match and retry stay usable',
    (tester) async {
      const channel = MethodChannel('aonia/recognition');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final pending = Completer<String>();
      var captures = 0, cancels = 0, matches = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'cancel') {
          cancels++;
          return null;
        }
        return ++captures == 1 ? await pending.future : 'QUJDRA==';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final studio = StudioController(
        TestStudio()
          ..featureCall = (endpoint, args) async {
            expect(endpoint, NeteaseEndpoint.audioMatch);
            expect(args, {'duration': 15, 'audioFP': 'QUJDRA=='});
            matches++;
            return ok({
              'data': {
                'result': [
                  if (matches > 1) {'song': fixtureRecords.first},
                ],
              },
            });
          },
      );
      addTearDown(studio.dispose);
      await tester.pumpWidget(CupertinoApp(home: RecognitionPage(studio)));
      final button = keyed('recognize-start');
      await tester.tap(button);
      await tester.pump();
      await tester.tap(button);
      pending.complete('QUJDRA==');
      await tester.pumpAndSettle();
      expect(cancels, 1);
      expect(matches, 0);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.textContaining('未找到匹配'), findsOneWidget);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(keyed('track-cloud:101'), findsOneWidget);
    },
  );

  testWidgets(
    'an early recognition result stops capture without a second match',
    (tester) async {
      const channel = MethodChannel('aonia/recognition');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final capture = Completer<String>();
      int? token;
      var stopped = 0;
      final durations = <Object?>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'capture') {
          token = call.arguments as int;
          return capture.future;
        }
        if (call.method == 'cancel') stopped++;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final studio = StudioController(
        TestStudio()
          ..featureCall = (_, args) async {
            durations.add(args['duration']);
            return ok({
              'data': {
                'result': [
                  {'song': fixtureRecords.first},
                ],
              },
            });
          },
      );
      addTearDown(studio.dispose);
      await tester.pumpWidget(CupertinoApp(home: RecognitionPage(studio)));
      await tester.tap(keyed('recognize-start'));
      await tester.pump();
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(
          MethodCall('candidate', {'token': token, 'fingerprint': 'QUJDRA=='}),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(stopped, 1);
      expect(durations, [8]);
      expect(keyed('track-cloud:101'), findsOneWidget);
      capture.complete('QUJDRA==');
      await tester.pumpAndSettle();
      expect(durations, [8]);
    },
  );

  testWidgets('portrait full player gives most of the viewport to lyrics', (
    tester,
  ) async {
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
    expect(
      tester.getSize(keyed('portrait-song-header')).height,
      inInclusiveRange(90, 106),
    );
    expect(
      tester.getSize(keyed('lyrics-lines')).height,
      greaterThan(844 * .55),
    );
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    final score = tester.widget<SyncedLyrics>(find.byType(SyncedLyrics));
    expect(score.density, LyricDensity.landscape);
    expect(score.centered, isTrue);
    expect(tester.getSize(keyed('landscape-cover')).width, greaterThan(200));
    expect(tester.getSize(keyed('landscape-byline')).height, lessThan(34));
    final line = find.text('灯火');
    expect(tester.widget<Text>(line).textAlign, TextAlign.center);
    expect(
      tester.getCenter(line).dx,
      closeTo(tester.getCenter(keyed('lyrics-lines')).dx, 1),
    );
    expect(tester.getSize(keyed('lyrics-lines')).width, greaterThan(844 * .52));
    expect(
      tester.getSize(keyed('exit-fullscreen')).shortestSide,
      greaterThanOrEqualTo(44),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(keyed('exit-fullscreen'));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'profile dock survives navigation and only musicians get artist navigation',
    (tester) async {
      var musician = false;
      final writes = <Json>[];
      final backend = TestStudio()
        ..featureCall = (endpoint, args) async => switch (endpoint) {
          NeteaseEndpoint.loginStatus => login(viewer),
          NeteaseEndpoint.userDetail => ok({
            'profile': {...peer, if (musician) 'artistId': 12},
          }),
          NeteaseEndpoint.follow => () {
            writes.add(args);
            return ok({});
          }(),
          _ => ok({}),
        };
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      await studio.play(fixtureTracks.first, fixtureTracks);
      Future<void> show() async {
        await tester.pumpWidget(
          CupertinoApp(
            home: ProfilePage(
              key: ValueKey(musician),
              studio: studio,
              peer: const SocialUser('21', '潮声'),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show();
      expect(find.byType(MiniPlayer), findsOneWidget);
      expect(keyed('profile-artist'), findsNothing);
      await tester.ensureVisible(keyed('profile-follow'));
      await tester.tap(keyed('profile-follow'));
      await tester.pumpAndSettle();
      expect(writes.single, {'id': '21', 't': 1});
      expect(
        find.descendant(
          of: keyed('profile-follow'),
          matching: find.text('已关注'),
        ),
        findsOneWidget,
      );
      await tester.tap(keyed('profile-follow'));
      await tester.pumpAndSettle();
      await tester.tap(keyed('feature-confirm'));
      await tester.pumpAndSettle();
      expect(writes.last, {'id': '21', 't': 0});
      musician = true;
      await show();
      expect(keyed('profile-artist'), findsOneWidget);
    },
  );
}
