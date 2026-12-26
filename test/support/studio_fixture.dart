import 'dart:async';
import 'dart:io';

import 'package:aonia/api/netease.dart';
import 'package:aonia/library/local_player.dart';
import 'package:aonia/studio/backend.dart';
import 'package:aonia/studio/track.dart';

const fixtureRecords = [
  {'id': 101, 'name': '浮光', 'dt': 90000},
  {'id': 102, 'name': '岛屿', 'dt': 87000},
  {'id': 103, 'name': '夜色', 'dt': 94000},
];
final fixtureTracks = fixtureRecords
    .map(StudioTrack.fromCloud)
    .cast<StudioTrack>()
    .toList();
Future<Json> fixtureDiscovery(NeteaseEndpoint endpoint, Json args) async => {
  'status': 200,
  'body': {
    'code': 200,
    ...switch (endpoint) {
      NeteaseEndpoint.loginStatus => {
        'data': {'profile': null},
      },
      NeteaseEndpoint.personalized => {
        'result': [
          {'id': 56, 'name': '晚间选集', 'trackCount': 3},
        ],
      },
      NeteaseEndpoint.personalizedNewsong => {
        'result': [
          for (final record in fixtureRecords) {'song': record},
        ],
      },
      _ => <String, dynamic>{},
    },
  },
};

class TestAudio implements AudioOutput {
  final phases = StreamController<PlaybackPhase>.broadcast(sync: true);
  final positions = StreamController<Duration>.broadcast(sync: true);
  final durations = StreamController<Duration>.broadcast(sync: true);
  final calls = <String>[];
  @override
  Stream<PlaybackPhase> get phase => phases.stream;
  @override
  Stream<Duration> get position => positions.stream;
  @override
  Stream<Duration> get duration => durations.stream;
  @override
  Future<void> playFile(File file) async {
    calls.add('file:${file.uri.pathSegments.last}');
    phases.add(PlaybackPhase.playing);
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    phases.add(PlaybackPhase.paused);
  }

  @override
  Future<void> resume() async {
    calls.add('resume');
    phases.add(PlaybackPhase.playing);
  }

  @override
  Future<void> seek(Duration position) async {
    calls.add('seek:${position.inMilliseconds}');
    positions.add(position);
  }

  @override
  Future<void> setVolume(double value) async => calls.add('volume:$value');

  @override
  Future<void> close() async {
    await Future.wait([phases.close(), positions.close(), durations.close()]);
  }
}

class TestStudio implements StudioBackend {
  @override
  final TestAudio output = TestAudio();
  List<StudioTrack> saved = [];
  final played = <String>[], terms = <String>[];
  bool denyPlayback = false, failSave = false;
  Future<List<StudioTrack>> Function(String)? remoteSearch;
  Future<void> Function(StudioTrack)? beforePlay;
  Future<String> Function(StudioTrack)? readLyrics;
  Future<Uri?> Function(StudioTrack, bool)? readArt;
  @override
  Future<Uri?> artwork(StudioTrack track, {bool online = true}) async =>
      readArt == null ? null : readArt!(track, online);
  Future<Json> Function(NeteaseEndpoint, Json)? featureCall;
  @override
  Future<Json> runFeature(
    NeteaseEndpoint endpoint,
    Json parameters, {
    String? verification,
  }) async => (featureCall ?? fixtureDiscovery)(endpoint, parameters);

  @override
  Future<void> favorite(StudioTrack track, bool liked) async {
    if (failSave) throw StateError('save');
    saved.removeWhere((item) => item.id == track.id);
    if (liked) saved.add(track);
  }

  @override
  Future<void> play(StudioTrack track) async {
    await beforePlay?.call(track);
    if (denyPlayback) throw const StudioError('这首歌暂无授权播放地址');
    played.add(track.id);
    output.phases.add(PlaybackPhase.playing);
  }

  @override
  Future<List<StudioTrack>> searchCloud(String term) async {
    terms.add(term);
    return remoteSearch == null ? [] : await remoteSearch!(term);
  }

  @override
  Future<String> lyrics(StudioTrack track) async =>
      readLyrics != null ? readLyrics!(track) : '[00:00.00]海岸\n[00:20.00]灯火';
  @override
  Future<void> close() => output.close();
}
