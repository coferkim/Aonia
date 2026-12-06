import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aonia/api/netease.dart';
import 'package:aonia/api/src/session.dart';
import 'package:aonia/library/local_player.dart';
import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/playback_memory.dart';
import 'package:aonia/studio/storage.dart';
import 'package:aonia/studio/track.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('credential storage is ordered, preserves expiration and logout wins over pending responses', () async {
    final dir = await Directory.systemTemp.createTemp('aonia-vault-test-');
    addTearDown(() => dir.delete(recursive: true));
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      SessionVault.channel,
      (call) async => Uint8List.fromList([
        for (final byte in call.arguments as Uint8List) 255 - byte,
      ]),
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(SessionVault.channel, null),
    );
    var date = DateTime.utc(2026, 11, 30);
    final jar = MusicSession(() => date);
    jar.receive([
      'MUSIC_U=fixture-session; Max-Age=30',
      '__csrf=csrf-fixture',
      'tracking=discard',
    ], jar.generation);
    final vault = SessionVault(dir);
    final first = NeteaseMusic(clock: () => date);
    await vault.attach(first);
    await vault.save(jar.snapshot);
    first.close();
    expect(
      latin1.decode(await vault.store.file.readAsBytes()),
      isNot(contains('fixture-session')),
    );
    final reopened = NeteaseMusic(clock: () => date);
    await SessionVault(dir).attach(reopened);
    expect(reopened.sessionCookies, {
      'MUSIC_U': 'fixture-session',
      '__csrf': 'csrf-fixture',
    });
    date = date.add(const Duration(seconds: 31));
    expect(reopened.sessionSnapshot, isEmpty);
    reopened.close();
    final generation = jar.generation;
    final pending = vault.save({
      'MUSIC_U': {'value': 'new', 'until': null},
    });
    jar.clear();
    jar.receive(['MUSIC_U=stale'], generation);
    await Future.wait([pending, vault.save(jar.snapshot)]);
    expect(await vault.store.file.exists(), isFalse);
  });

  test('restart restores artist identity, queue, mode and position silently until play', () async {
    final dir = await Directory.systemTemp.createTemp('aonia-memory-test-');
    addTearDown(() => dir.delete(recursive: true));
    final store = PlaybackMemory(dir);
    final first = StudioController(TestStudio(), memory: store);
    await first.initialize();
    final track = StudioTrack.fromCloud({
      ...fixtureRecords.first,
      'ar': [
        {'id': 9, 'name': '作者', 'userId': 21},
      ],
      'url': 'https://example.test/expired',
    })!;
    await first.play(track, [track, fixtureTracks.last]);
    first.setMode(QueueMode.shuffle);
    await first.seek(const Duration(seconds: 32));
    await first.flush();
    first.dispose();
    await store.store.settled;
    final speaker = TestStudio();
    final second = StudioController(speaker, memory: store);
    await second.initialize();
    expect(speaker.played, isEmpty);
    expect(second.playing, isFalse);
    expect(second.current!.credits.single.artistId, '9');
    expect(second.current!.credits.single.userId, '21');
    expect(second.queue.length, 2);
    expect(second.mode, QueueMode.shuffle);
    expect(second.timeline.value.position, const Duration(seconds: 32));
    expect(await store.store.file.readAsString(), isNot(contains('expired')));
    await second.seek(const Duration(seconds: 35));
    expect(speaker.output.calls, isEmpty);
    await second.toggle(second.current!, second.queue);
    expect(speaker.played.single, track.id);
    expect(speaker.output.calls, contains('seek:35000'));
    second.dispose();
    await store.store.settled;
  });

  test('restart restores last saved volume even with an empty queue', () async {
    final dir = await Directory.systemTemp.createTemp('aonia-volume-memory-');
    addTearDown(() => dir.delete(recursive: true));
    final store = PlaybackMemory(dir);
    final first = StudioController(TestStudio(), memory: store);
    await first.initialize();
    await first.setVolume(0.35);
    await first.flush();
    first.dispose();
    await store.store.settled;

    final speaker = TestStudio();
    final second = StudioController(speaker, memory: store);
    await second.initialize();
    expect(second.volume.value, closeTo(0.35, 0.001));
    expect(speaker.output.calls, contains('volume:0.35'));
    second.dispose();
    await store.store.settled;
  });

  test('repeat one, list loop, shuffle bag and previous history', () async {
    final backend = TestStudio();
    final studio = StudioController(backend);
    addTearDown(studio.dispose);
    await studio.play(fixtureTracks.last, fixtureTracks);
    Future<void> end() async {
      backend.output.phases.add(PlaybackPhase.completed);
      await Future<void>.delayed(Duration.zero);
    }

    studio.setMode(QueueMode.repeatOne);
    await end();
    expect(backend.played, [fixtureTracks.last.id, fixtureTracks.last.id]);
    studio.setMode(QueueMode.repeatAll);
    await end();
    expect(studio.current, fixtureTracks.first);
    studio.setMode(QueueMode.shuffle);
    await end();
    final middle = studio.current;
    await end();
    expect(backend.played.skip(2).toSet().length, 3);
    await studio.skip(-1);
    expect(studio.current, middle);
  });

  test('FM refills once per completion, deduplicates, ignores a stale fetch on playlist switch', () async {
    final backend = TestStudio();
    final studio = StudioController(backend);
    addTearDown(studio.dispose);
    var requests = 0;
    final lateBatch = Completer<Json>();
    backend.featureCall = (endpoint, args) async {
      expect(endpoint, NeteaseEndpoint.personalFm);
      if (++requests > 1) return lateBatch.future;
      return {
        'status': 200,
        'body': {
          'code': 200,
          'data': [
            fixtureRecords.first,
            fixtureRecords[1],
            fixtureRecords[1],
            fixtureRecords.last,
          ],
        },
      };
    };
    await studio.play(fixtureTracks.first, [fixtureTracks.first], fm: true);
    Future<void> end() async {
      backend.output.phases.add(PlaybackPhase.completed);
      backend.output.phases.add(PlaybackPhase.completed);
      await Future<void>.delayed(Duration.zero);
    }

    await end();
    expect(studio.queue.length, 2);
    await end();
    expect(
      studio.queue.map((track) => track.id),
      fixtureTracks.map((track) => track.id),
    );
    expect(requests, 1);
    await end();
    expect(requests, 2);
    await studio.play(fixtureTracks.first, [fixtureTracks.first]);
    lateBatch.complete({
      'status': 200,
      'body': {
        'code': 200,
        'data': [
          {'id': 999, 'name': 'late'},
        ],
      },
    });
    await Future<void>.delayed(Duration.zero);
    expect(studio.privateFm, isFalse);
    expect(studio.queue, [fixtureTracks.first]);
    expect(backend.played.last, fixtureTracks.first.id);
  });
}
