import 'dart:async';
import 'dart:io';

import 'package:aonia/api/netease.dart';
import 'package:aonia/library/local_player.dart' show PlaybackPhase;
import 'package:aonia/studio/backend.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/media_cache.dart';
import 'package:aonia/studio/search_history.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/appearance_page.dart';
import 'package:aonia/ui/release_settings.dart';
import 'package:aonia/ui/sheets.dart';
import 'package:aonia/updates/releases.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'social_test.dart' show ok;
import 'support/studio_fixture.dart';

Future<Directory> scratch() async {
  final directory = await Directory.systemTemp.createTemp('aonia-release-test');
  addTearDown(() => directory.delete(recursive: true));
  return directory;
}

class _ListeningCache extends MediaCache {
  _ListeningCache() : super(Directory.systemTemp, fixtureDiscovery);

  final candidates = <(String, Duration, bool)>[];
  final usageChanges = StreamController<void>.broadcast();
  int bytes = 0;
  int clears = 0;

  @override
  Future<void>? consider(
    StudioTrack track,
    String level,
    Duration heard, {
    required bool favorite,
  }) {
    candidates.add((track.id, heard, favorite));
    return null;
  }

  @override
  Stream<void> get changes => usageChanges.stream;

  @override
  Future<int> size() async => bytes;

  @override
  Future<void> clear() async {
    clears++;
    bytes = 0;
    usageChanges.add(null);
  }

  @override
  void close() {
    unawaited(usageChanges.close());
    super.close();
  }
}

class _CachingStudio extends TestStudio implements MediaCaching {
  @override
  final _ListeningCache mediaCache = _ListeningCache();
  bool streamEligible = true;

  @override
  String? cacheStreamFor(StudioTrack track) =>
      streamEligible ? 'standard' : null;

  @override
  Future<void> close() {
    mediaCache.close();
    return super.close();
  }
}

void main() {
  test(
    'search history moves duplicates first and persists bulk deletion',
    () async {
      final directory = await scratch();
      final history = SearchHistory(directory);
      await Future.wait([
        history.add(' 浮光 '),
        history.add('岛屿'),
        history.add('浮光'),
      ]);
      expect(await SearchHistory(directory).read(), ['浮光', '岛屿']);
      await history.add('夜色');
      await history.remove({'浮光', '夜色'});
      expect(await SearchHistory(directory).read(), ['岛屿']);
      for (var index = 0; index < 20; index++) {
        await history.add('查询 $index');
      }
      final items = await history.read();
      expect(items, hasLength(SearchHistory.capacity));
      expect(items.first, '查询 19');
    },
  );

  test('only decoded playback advances cache listening time', () async {
    final backend = _CachingStudio(), studio = StudioController(backend);
    addTearDown(() async {
      studio.dispose();
      await studio.flush();
    });
    final first = fixtureTracks.first.id, second = fixtureTracks[1].id;
    final candidates = backend.mediaCache.candidates;
    const one = Duration(seconds: 1), two = Duration(seconds: 2);
    void sample(int seconds) =>
        backend.output.positions.add(Duration(seconds: seconds));

    await studio.play(fixtureTracks.first, fixtureTracks);
    sample(0);
    sample(1);
    expect(candidates, [(first, one, false)]);
    await studio.seek(const Duration(seconds: 55));
    sample(55);
    await studio.setSystemPlaying(false);
    for (final second in [56, 57, 58]) {
      sample(second);
    }
    expect(candidates, hasLength(1));
    await studio.setSystemPlaying(true);
    expect(studio.phase, PlaybackPhase.playing);
    sample(59);
    sample(60);
    expect(candidates.last, (first, two, false));

    await studio.skip(1);
    studio.cloudFavoriteIds.add(second);
    sample(0);
    sample(1);
    expect(candidates.last, (second, one, true));
    backend.streamEligible = false;
    sample(2);
    expect(candidates, hasLength(3));
  });

  testWidgets(
    'theme stays above cache; only the Aonia confirmation clears it',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1840);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final backend = _CachingStudio(), studio = StudioController(backend);
      final appearance = Appearance();
      final releases = ReleaseUpdates(
        client: MockClient((_) async => http.Response('', 404)),
      );
      addTearDown(() {
        studio.dispose();
        appearance.dispose();
        releases.dispose();
      });
      await tester.pumpWidget(
        AppearanceScope(
          appearance: appearance,
          child: ReleaseScope(
            model: releases,
            child: CupertinoApp(home: AppearancePage(studio: studio)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      const sections = ['显示与主题', '自动缓存', '下载', '字体与排版', '账号', '软件更新', '实验与开发'];
      // Font previews and release notes can put the lower sections outside
      // the list cache. Compare their positions in scroll coordinates.
      final list = find
          .descendant(
            of: find.byKey(const ValueKey('settings-scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      final position = tester.state<ScrollableState>(list).position;
      var previous = 0.0;
      for (final section in sections) {
        final heading = find.text(section);
        await tester.scrollUntilVisible(heading, 350, scrollable: list);
        await tester.pumpAndSettle();
        final top = tester.getTopLeft(heading).dy + position.pixels;
        expect(top, greaterThan(previous));
        previous = top;
      }
      position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(find.text('0 MB'), findsOneWidget);
      backend.mediaCache.bytes = MediaCache.mib;
      backend.mediaCache.usageChanges.add(null);
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.text('1.0 MB'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('cache-limit')).hitTestable(),
        findsOneWidget,
      );
      final clear = find.byKey(const ValueKey('cache-clear')).hitTestable();
      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(find.text('确认清理歌曲缓存？'), findsOneWidget);
      expect(find.text('不会删除手动下载的歌曲或播放记录。'), findsOneWidget);
      expect(find.byType(CupertinoAlertDialog), findsNothing);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(backend.mediaCache.clears, 0);
      expect(find.text('1.0 MB'), findsOneWidget);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('feature-confirm')));
      await tester.pumpAndSettle();
      expect(backend.mediaCache.clears, 1);
      expect(find.text('0 MB'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'narrow search wraps history, deletes selections and reuses a query',
    (tester) async {
      tester.view.physicalSize = const Size(390, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final backend = TestStudio()..featureCall = (_, _) async => ok({});
      final studio = StudioController(backend);
      addTearDown(studio.dispose);
      for (final term in ['第一张唱片', '没有名字的岛屿', '海岸线上的合唱团', '夜色里的灯']) {
        await studio.searchHistory.add(term);
      }
      await tester.pumpWidget(CupertinoApp(home: SearchPage(studio: studio)));
      await tester.pumpAndSettle();
      Finder chip(String term) =>
          find.byKey(ValueKey(('history-search', term)));
      Finder remove(String term) =>
          find.byKey(ValueKey(('history-remove', term)));
      const first = '夜色里的灯', second = '海岸线上的合唱团', last = '第一张唱片';
      expect(
        tester.getTopLeft(chip(last)).dy,
        greaterThan(tester.getTopLeft(chip(first)).dy),
      );
      final field = find.byKey(const ValueKey('search-input'));
      final submit = find.byKey(const ValueKey('search-submit'));
      expect(
        tester.getRect(submit).left,
        greaterThan(tester.getRect(field).right),
      );
      expect(
        tester.getRect(field).bottom,
        lessThan(tester.getRect(chip(first)).top),
      );

      await tester.tap(find.text('批量管理'));
      await tester.pumpAndSettle();
      await tester.tap(chip(first));
      await tester.tap(chip(second));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除所选（2）'));
      await tester.pumpAndSettle();
      expect(chip(first), findsNothing);
      expect(chip(second), findsNothing);
      await tester.tap(find.text('完成'));
      await tester.pumpAndSettle();
      await tester.tap(remove('没有名字的岛屿'));
      await tester.pumpAndSettle();
      expect(chip('没有名字的岛屿'), findsNothing);
      await tester.tap(chip(last));
      await tester.pumpAndSettle();
      expect(backend.terms, [last]);
      await tester.enterText(field, '浮光');
      await tester.pump();
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(backend.terms, [last, '浮光']);
      expect(tester.takeException(), isNull);
    },
  );

  test('cache stores complete authorized audio once and scopes reuse to the session', () async {
    final directory = await scratch();
    final track = fixtureTracks.first;
    const bytes = [23, 45, 67, 89];
    var session = 'one', calls = 0, downloads = 0;
    bool trial = false, truncated = false;
    final cache = MediaCache(
      directory,
      (endpoint, args) async {
        calls++;
        expect(endpoint, NeteaseEndpoint.songDownloadUrlV1);
        expect(args['id'], track.remoteId);
        return ok({
          'data': {
            'code': 200,
            'url': 'https://m8.music.126.net/a.mp3',
            'id': int.parse(track.remoteId),
            'level': args['level'],
            'type': 'mp3',
            'size': bytes.length,
            if (trial) 'freeTrialInfo': {'start': 0, 'end': 30},
          },
        });
      },
      scope: () => session,
      unmetered: () async => true,
      client: MockClient((request) async {
        downloads++;
        expect(request.followRedirects, isFalse);
        return http.Response.bytes(
          truncated ? bytes.take(1).toList() : bytes,
          200,
        );
      }),
    );
    addTearDown(cache.close);
    Future<void>? consider() => cache.consider(
      track,
      'standard',
      const Duration(seconds: 45),
      favorite: false,
    );
    final pending = consider();
    expect(pending, isNotNull);
    expect(consider(), isNull);
    await pending;
    expect(consider(), isNull);
    expect(await cache.size(), bytes.length);
    expect(await (await cache.cached(track, 'standard'))!.readAsBytes(), bytes);
    expect(await cache.cached(track, 'lossless'), isNull);
    expect(calls, 1);
    expect(downloads, 1);

    session = 'two';
    expect(await cache.cached(track, 'standard'), isNull);
    trial = true;
    await consider()!;
    expect(downloads, 1);
    session = 'three';
    trial = false;
    truncated = true;
    await consider()!;
    expect(downloads, 2);
    expect(await cache.cached(track, 'standard'), isNull);
    await cache.setLimit(MediaCache.limits.first);
    final reopened = MediaCache(directory, cache.call);
    addTearDown(reopened.close);
    await reopened.restoreLimit();
    expect(reopened.limit, MediaCache.limits.first);
    await cache.clear();
    expect(await cache.size(), 0);
  });

  test(
    'automatic caching waits for listening thresholds and an unmetered link',
    () async {
      final directory = await scratch();
      final track = fixtureTracks.first;
      var requests = 0, transfers = 0;
      var unmetered = true;
      final cache = MediaCache(
        directory,
        (_, _) async {
          requests++;
          return ok({});
        },
        client: MockClient((_) async {
          transfers++;
          return http.Response('audio', 200);
        }),
        unmetered: () async => unmetered,
      );
      addTearDown(cache.close);

      expect(
        cache.consider(
          track,
          'standard',
          const Duration(seconds: 44),
          favorite: false,
        ),
        isNull,
      );
      expect(
        cache.consider(
          track,
          'standard',
          const Duration(seconds: 14),
          favorite: true,
        ),
        isNull,
      );
      final favorite = cache.consider(
        track,
        'standard',
        const Duration(seconds: 15),
        favorite: true,
      );
      expect(favorite, isNotNull);
      await favorite;
      expect(requests, 1);
      unmetered = false;
      await cache.consider(
        fixtureTracks[1],
        'standard',
        const Duration(seconds: 45),
        favorite: false,
      )!;
      expect(requests, 1);
      expect(transfers, 0);
    },
  );

  test(
    'clearing during automatic eligibility cannot leave a late cache file',
    () async {
      final directory = await scratch();
      final started = Completer<void>(), continueRequest = Completer<void>();
      const bytes = [23, 45, 67, 89];
      final track = fixtureTracks.first;
      final cache = MediaCache(
        directory,
        (_, args) async => ok({
          'data': {
            'code': 200,
            'url': 'https://m8.music.126.net/a.mp3',
            'id': int.parse(track.remoteId),
            'level': args['level'],
            'type': 'mp3',
            'size': bytes.length,
          },
        }),
        unmetered: () async => true,
        client: MockClient((_) async {
          started.complete();
          await continueRequest.future;
          return http.Response.bytes(bytes, 200);
        }),
      );
      addTearDown(cache.close);
      final pending = cache.consider(
        track,
        'standard',
        const Duration(seconds: 45),
        favorite: false,
      )!;
      await started.future;
      await cache.clear();
      continueRequest.complete();
      await pending;
      expect(await cache.cached(track, 'standard'), isNull);
      expect(await cache.size(), 0);
    },
  );
}
