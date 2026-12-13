import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../api/netease.dart';
import '../features/service.dart';
import '../features/social.dart';
import '../library/local_player.dart' show PlaybackPhase;
import 'controller.dart';
import 'storage.dart';
import 'track.dart';

bool validRoom(dynamic value) =>
    value != null && RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch('$value');

String formatTogetherClock(Duration duration) {
  final totalSeconds = math.max(0, duration.inSeconds);
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  return hours > 0
      ? '$hours:${two(minutes)}:${two(seconds)}'
      : '${two(minutes)}:${two(seconds)}';
}

String formatTogetherSummary(Duration duration) {
  final totalSeconds = math.max(0, duration.inSeconds);
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  if (hours > 0) {
    return minutes > 0 ? '$hours 小时 $minutes 分钟' : '$hours 小时';
  }
  if (minutes > 0) {
    return seconds > 0 ? '$minutes 分 $seconds 秒' : '$minutes 分钟';
  }
  return '$seconds 秒';
}

class TogetherSummary {
  const TogetherSummary({
    required this.thisDurationSeconds,
    required this.totalDurationSeconds,
    required this.thisListenCount,
    required this.totalListenCount,
  });

  final int thisDurationSeconds;
  final int totalDurationSeconds;
  final int thisListenCount;
  final int totalListenCount;

  static TogetherSummary? parse(dynamic raw) {
    if (raw is! Map) return null;
    int readInt(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
    final thisDur = readInt(raw['thisDuration']);
    final totalDur = readInt(raw['totalDuration']);
    final thisCnt = readInt(raw['thisListenCount']);
    final totalCnt = readInt(raw['totalListenCount']);
    if (thisDur <= 0 && totalDur <= 0 && thisCnt <= 0 && totalCnt <= 0) {
      return null;
    }
    return TogetherSummary(
      thisDurationSeconds: math.max(0, thisDur),
      totalDurationSeconds: math.max(thisDur, totalDur),
      thisListenCount: math.max(0, thisCnt),
      totalListenCount: math.max(thisCnt, totalCnt),
    );
  }
}

class TogetherRoom {
  const TogetherRoom(
    this.id,
    this.creator,
    this.members, {
    this.createdAtMs,
    this.status,
    this.partnerDevice,
  });

  final String id;
  final String? creator;
  final List<SocialUser> members;
  final int? createdAtMs;
  final String? status;
  final String? partnerDevice;

  bool get connected => status == 'CONNECTED' || members.length >= 2;

  SocialUser? partnerFor(String? uid) {
    if (uid == null) return members.length >= 2 ? members.last : null;
    for (final member in members) {
      if (member.id != uid) return member;
    }
    return null;
  }

  static TogetherRoom? parse(Map data) {
    final info = data['roomInfo'] ?? data;
    if (data['inRoom'] == false || info is! Map || !validRoom(info['roomId'])) {
      return null;
    }
    final users = info['roomUsers'];
    final createdRaw = info['roomCreateTime'];
    final createdAt = createdRaw is num
        ? createdRaw.toInt()
        : int.tryParse('$createdRaw');
    final deviceMap = data['anotherDeviceInfo'];
    final rawOs = deviceMap is Map ? '${deviceMap['osType'] ?? ''}'.trim() : '';
    final deviceLabel = switch (rawOs.toLowerCase()) {
      'iphone' || 'ios' => 'iPhone',
      'android' => 'Android',
      'pc' || 'windows' => '桌面端',
      'mac' || 'macos' => 'Mac',
      _ => rawOs.isEmpty ? null : rawOs,
    };
    return TogetherRoom(
      '${info['roomId']}',
      socialId(info['creatorId']),
      [
        if (users is List)
          for (final raw in users.whereType<Map>())
            ?SocialUser.parse(raw['user'] ?? raw),
      ],
      createdAtMs: createdAt != null && createdAt > 1500000000000
          ? createdAt
          : null,
      status: data['status'] is String ? data['status'] as String : null,
      partnerDevice: deviceLabel,
    );
  }

  bool sameAudience(TogetherRoom? other) =>
      other != null &&
      id == other.id &&
      creator == other.creator &&
      status == other.status &&
      partnerDevice == other.partnerDevice &&
      createdAtMs == other.createdAtMs &&
      listEquals(
        [for (final member in members) (member.id, member.name)],
        [for (final member in other.members) (member.id, member.name)],
      );

  Uri invite(String viewer, String? song) => Uri.https(
    'st.music.163.com',
    '/listen-together/share/',
    {'roomId': id, 'inviterId': viewer, 'songId': ?song},
  );

  static ({String room, String inviter})? parseInvite(String text) {
    final parsed = SocialMessageInvite.parseSources([text]);
    if (parsed == null) return null;
    return (room: parsed.roomId, inviter: parsed.inviterId);
  }
}

class TogetherIncomingInvite {
  const TogetherIncomingInvite({
    required this.sender,
    required this.invite,
    required this.receivedAtMs,
  });

  final SocialUser sender;
  final SocialMessageInvite invite;
  final int receivedAtMs;

  bool sameAs(TogetherIncomingInvite? other) =>
      other != null &&
      sender.id == other.sender.id &&
      invite.roomId == other.invite.roomId &&
      invite.inviterId == other.invite.inviterId;
}

class Together extends ChangeNotifier {
  Together(this.studio);
  final StudioController studio;
  static const _notificationChannel = MethodChannel('aonia/notifications');

  bool enabled = false, initialized = false, closed = false, _polling = false;
  bool _reconnecting = false, _forceNextSync = false;
  int epoch = 0,
      sequence = 1,
      _playlistVersion = 0,
      _readRevision = 0,
      _localRevision = 0;
  int _serverClockOffsetMs = 0;
  int _sessionFallbackStartMs = 0;
  String? owner, error, _lastSong, _lastQueue, _remoteQueue, _remoteSyncableQueue;
  bool? _playing;
  TogetherRoom? room;
  TogetherSummary? lastSummary;
  TogetherIncomingInvite? incomingInvite;
  final Map<String, ({int totalSeconds, int totalSongs})> _partnerStats = {};
  final Set<String> _sessionSongs = {};
  final Set<String> _dismissedInvites = {};
  final Set<String> _notifiedInvites = {};
  final Set<String> _unplayableSongs = {};
  Future<void>? _inviteCheck;
  bool _skippingUnavailable = false;

  bool get allowAutomaticAdvance =>
      room?.creator == null || owner == room?.creator;

  bool get reconnecting => _reconnecting;

  SocialUser? get partner => room?.partnerFor(owner);

  int get serverNowMs =>
      DateTime.now().millisecondsSinceEpoch + _serverClockOffsetMs;

  /// Elapsed duration of the active listen-together room session.
  Duration get sessionDuration {
    final activeRoom = room;
    if (activeRoom == null) return Duration.zero;
    final startMs = activeRoom.createdAtMs ?? _sessionFallbackStartMs;
    if (startMs <= 0) return Duration.zero;
    final elapsedMs = math.max(0, serverNowMs - startMs);
    return Duration(milliseconds: elapsedMs);
  }

  /// Cumulative listen-together duration with the current partner (historical
  /// saved seconds + active session elapsed seconds).
  Duration get totalDuration {
    final activeRoom = room;
    if (activeRoom == null) return Duration.zero;
    final peerId = partner?.id;
    final priorSeconds = peerId == null
        ? 0
        : (_partnerStats[peerId]?.totalSeconds ?? 0);
    return Duration(seconds: priorSeconds) + sessionDuration;
  }

  int get sessionSongCount => _sessionSongs.length;

  final _clock = Stopwatch()..start();
  ({String song, bool playing, int? progress, int? stamp})? _lastRemote;
  ({String song, bool playing, int progress, int at})? _localChange;
  int _observedAt = 0;
  Timer? _playTimer, _heartbeatTimer, _roomTimer, _reconnectTimer, _inviteTimer;
  Future<void>? _playPoll;
  Future<void> _commands = Future.value();
  Future<void>? _restore;
  late final _preference = studio.memory == null
      ? null
      : AtomicStore(
          File.fromUri(
            studio.memory!.store.file.parent.uri.resolve(
              'together-enabled.txt',
            ),
          ),
        );
  late final _statsStore = studio.memory == null
      ? null
      : AtomicStore(
          File.fromUri(
            studio.memory!.store.file.parent.uri.resolve(
              'together-stats.json',
            ),
          ),
        );

  bool _active(int token) => enabled && !closed && epoch == token;
  void _emit() {
    if (!closed) notifyListeners();
  }

  Future<void> _prefs() async {
    if (_preference != null && await _preference.file.exists()) {
      enabled = (await _preference.file.readAsString()).trim() == 'on';
    }
    if (_statsStore != null && await _statsStore.file.exists()) {
      try {
        final raw = jsonDecode(await _statsStore.file.readAsString());
        if (raw is Map) {
          for (final entry in raw.entries) {
            final value = entry.value;
            if (value is Map) {
              final secs = (value['totalSeconds'] as num?)?.toInt() ?? 0;
              final songs = (value['totalSongs'] as num?)?.toInt() ?? 0;
              if (secs > 0 || songs > 0) {
                _partnerStats['${entry.key}'] = (
                  totalSeconds: secs,
                  totalSongs: songs,
                );
              }
            }
          }
        }
      } catch (_) {}
    }
    initialized = true;
  }

  Future<void> _saveStats() async {
    final store = _statsStore;
    if (store == null || closed) return;
    try {
      await store.write(
        utf8.encode(
          jsonEncode({
            for (final entry in _partnerStats.entries)
              entry.key: {
                'totalSeconds': entry.value.totalSeconds,
                'totalSongs': entry.value.totalSongs,
              },
          }),
        ),
      );
    } catch (_) {}
  }

  void _recordSessionSong(String? songId) {
    if (room != null && songId != null && songId.isNotEmpty) {
      _sessionSongs.add(songId);
    }
  }

  void _scheduleReconnect() {
    if (!enabled || closed || _reconnectTimer != null) return;
    _reconnecting = true;
    _reconnectTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!enabled || closed) {
        _cancelReconnect();
        return;
      }
      unawaited(reconnectIfEnabled());
    });
  }

  void _syncInviteWatcher() {
    if (enabled && !closed && owner != null && room == null) {
      _inviteTimer ??= Timer.periodic(
        const Duration(seconds: 5),
        (_) => unawaited(checkIncomingInvites()),
      );
    } else {
      _inviteTimer?.cancel();
      _inviteTimer = null;
      if (room != null && incomingInvite != null) {
        incomingInvite = null;
      }
    }
  }

  void _cancelReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    if (_reconnecting) {
      _reconnecting = false;
    }
  }

  Future<void> start() async {
    final token = ++epoch;
    _cancelReconnect();
    _installRoom(null);
    incomingInvite = null;
    owner = null;
    error = null;
    _emit();
    try {
      await (_restore ??= _prefs());
      if (!_active(token)) return;
      final viewer = await studio.viewer;
      if (!_active(token) || viewer == null) return;
      owner = viewer.id;
      _forceNextSync = true;
      await refresh();
    } catch (_) {
      if (_active(token)) {
        error = '一起听状态暂时不可用，等待重连…';
        _scheduleReconnect();
      }
    } finally {
      _emit();
    }
  }

  /// Called when the app returns to the foreground or when recovering from a
  /// network outage. If Together is enabled in Settings, restores the active
  /// room and snaps both playback queue and progress to the live room state.
  Future<void> reconnectIfEnabled() async {
    await (_restore ??= _prefs());
    if (!enabled || closed) return;
    if (owner == null) {
      await start();
      return;
    }
    _forceNextSync = true;
    try {
      await refresh();
    } catch (_) {
      if (enabled && !closed) {
        _syncError('连接中断，正在重连…');
        _scheduleReconnect();
      }
    }
  }

  /// Manual one-tap sync of queue and exact playback progress.
  Future<void> resyncNow() async {
    if (!enabled || closed) return;
    _forceNextSync = true;
    if (owner == null) {
      await start();
      return;
    }
    await refresh();
  }

  Future<void> setEnabled(bool value) async {
    await (_restore ??= _prefs());
    if (closed || value == enabled) return;
    enabled = value;
    final token = ++epoch;
    _cancelReconnect();
    _installRoom(null);
    incomingInvite = null;
    error = null;
    _emit();
    await _preference?.write(utf8.encode(value ? 'on' : 'off'));
    if (_active(token)) await start();
  }

  Future<Map> _call(NeteaseEndpoint endpoint, Map<String, dynamic> args) async {
    final reply = FeatureReply(await studio.backend.runFeature(endpoint, args));
    reply.requireSuccess();
    final data = reply.data is Map ? reply.data as Map : const {};
    if (data['success'] == false) throw const FeatureFailure('网易云未接受房间操作');
    return data;
  }

  void _installRoom(TogetherRoom? next) {
    final wasInRoom = room != null;
    if (room?.id != next?.id || next == null) {
      _playTimer?.cancel();
      _heartbeatTimer?.cancel();
      _roomTimer?.cancel();
      _playTimer = _heartbeatTimer = _roomTimer = null;
      _playPoll = null;
      _commands = Future.value();
      ++_localRevision;
      _remember();
      _remoteQueue = null;
      _remoteSyncableQueue = null;
      _lastRemote = null;
      _localChange = null;
      _playlistVersion = 0;
      sequence = 1;
      _sessionSongs.clear();
      _unplayableSongs.clear();
      _skippingUnavailable = false;
      _sessionFallbackStartMs = next == null
          ? 0
          : DateTime.now().millisecondsSinceEpoch;
      if (next != null) {
        unawaited(_cancelInviteNotification(next.id));
        final activeTrack = studio.current;
        if (activeTrack != null && activeTrack.canSyncTogether) {
          _recordSessionSong(activeTrack.remoteId);
        } else if (activeTrack != null && studio.playing) {
          unawaited(studio.pauseForRoom());
          studio.notifyUser(
            activeTrack.isCloudDisk
                ? '已进入一起听房间，已暂停云盘歌曲，请选择在线歌曲播放'
                : '已进入一起听房间，已暂停本地音乐，请选择在线歌曲播放',
          );
        }
      }
    }
    room = next;
    if (wasInRoom != (next != null)) studio.roomSpeedChanged();
    if (next != null) {
      _playTimer ??= Timer.periodic(
        const Duration(milliseconds: 800),
        (_) => _background(_pollRoomState),
      );
      _heartbeatTimer ??= Timer.periodic(
        const Duration(seconds: 15),
        (_) => _background(_heartbeat),
      );
      _roomTimer ??= Timer.periodic(
        const Duration(seconds: 8),
        (_) => _background(refresh),
      );
    }
    _syncInviteWatcher();
  }

  void _background(Future<void> Function() work) {
    final token = epoch, id = room?.id;
    unawaited(
      work().catchError((Object _) {
        if (_active(token) && id == room?.id) {
          _forceNextSync = true;
          _syncError('连接暂时中断，正在自动重连…');
          _scheduleReconnect();
        }
      }),
    );
  }

  void _syncError(String? message) {
    if (message == null) _cancelReconnect();
    if (message == error) return;
    error = message;
    _emit();
  }

  Future<void> refresh() async {
    final token = epoch, revision = ++_readRevision;
    if (!_active(token) || owner == null) return;
    final hadError = error != null || _reconnecting;
    final data = await _call(NeteaseEndpoint.listentogetherStatus, {});
    if (!_active(token) || revision != _readRevision) return;
    final next = TogetherRoom.parse(data);
    if (data['inRoom'] == true && next == null) {
      throw const FeatureFailure('房间资料不完整');
    }
    final isNewRoom = next?.id != room?.id;
    final changed = isNewRoom || (next != null && !next.sameAudience(room));
    _installRoom(next);
    if (changed) _emit();
    if (next == null) {
      _syncError(null);
      _syncInviteWatcher();
      unawaited(checkIncomingInvites());
      return;
    }
    if (isNewRoom || hadError) {
      _forceNextSync = true;
    }
    bool active() =>
        _active(token) && next.id == room?.id && revision == _readRevision;
    await _commands;
    if (!active()) return;
    // Calibrate server clock on initial join or reconnect so elapsed playback
    // progress stays accurate to the sub-second across disconnects.
    if (isNewRoom || hadError) {
      await _heartbeat().catchError((Object _) {});
      if (!active()) return;
    }
    await _pollRoomState(forceSync: _forceNextSync);
    if (active() && error != null && !hadError) return;
    if (active()) _cancelReconnect();
  }

  Future<bool> checkRoomJoinable(String roomId) async {
    if (!validRoom(roomId)) return false;
    try {
      final data = await _call(NeteaseEndpoint.listentogetherRoomCheck, {
        'roomId': roomId,
      });
      if (data['joinable'] is bool) return data['joinable'] as bool;
      final status = '${data['status'] ?? ''}'.toUpperCase();
      return status == 'AVAILABLE';
    } catch (_) {
      return false;
    }
  }

  /// Scans recent private-message threads for an active Listen Together invite
  /// sent by a friend (supports both Aonia invite links and official NetEase
  /// `type: 23` `generalMsg` invite cards). Only runs when not already in a room.
  Future<void> checkIncomingInvites() {
    if (_inviteCheck case final pending?) return pending;
    final token = epoch, uid = owner;
    if (!_active(token) || uid == null || room != null) {
      return Future.value();
    }
    final task = () async {
      try {
        final page = await SocialApi(studio.backend.runFeature).inbox(uid, 0);
        if (!_active(token) || room != null) return;
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        final candidates = <SocialThread>[];
        for (final thread in page.items) {
          final inv = thread.lastInvite;
          if (inv == null) continue;
          if (thread.lastSender == uid || inv.inviterId == uid) continue;
          if (_dismissedInvites.contains(inv.roomId)) continue;
          if (thread.lastTime > 0 &&
              (nowMs - thread.lastTime).abs() > 30 * 60 * 1000) {
            continue;
          }
          candidates.add(thread);
          if (candidates.length >= 3) break;
        }
        TogetherIncomingInvite? found;
        for (final thread in candidates) {
          final inv = thread.lastInvite!;
          if (await checkRoomJoinable(inv.roomId)) {
            if (!_active(token) || room != null) return;
            found = TogetherIncomingInvite(
              sender: thread.peer,
              invite: inv,
              receivedAtMs: thread.lastTime > 0 ? thread.lastTime : nowMs,
            );
            break;
          }
        }
        if (!_active(token) || room != null) return;
        final changed =
            (found == null) != (incomingInvite == null) ||
            (found != null && !found.sameAs(incomingInvite));
        if (changed) {
          incomingInvite = found;
          if (found != null && _notifiedInvites.add(found.invite.roomId)) {
            unawaited(_sendInviteNotification(found));
          }
          _emit();
        }
      } catch (_) {
        // Non-fatal: inbox lookup must not interrupt normal Together operation.
      }
    }();
    late final Future<void> pending;
    pending = task.whenComplete(() {
      if (identical(_inviteCheck, pending)) _inviteCheck = null;
    });
    return _inviteCheck = pending;
  }

  Future<void> _sendInviteNotification(TogetherIncomingInvite pending) async {
    try {
      await _notificationChannel.invokeMethod<void>('notifyTogetherInvite', {
        'roomId': pending.invite.roomId,
        'senderName': pending.sender.name,
        'title': '收到一起听邀请',
        'body': '${pending.sender.name} 邀请你一起听歌',
      });
    } catch (_) {
      // Ignore on unsupported platforms or when no notification plugin is bound.
    }
  }

  Future<void> _cancelInviteNotification(String roomId) async {
    try {
      await _notificationChannel.invokeMethod<void>('cancelTogetherInvite', {
        'roomId': roomId,
      });
    } catch (_) {}
  }

  void dismissIncomingInvite(String roomId) {
    _dismissedInvites.add(roomId);
    unawaited(_cancelInviteNotification(roomId));
    if (incomingInvite?.invite.roomId == roomId) {
      incomingInvite = null;
      _emit();
    }
  }

  Future<void> acceptIncomingInvite(TogetherIncomingInvite pending) async {
    _dismissedInvites.add(pending.invite.roomId);
    unawaited(_cancelInviteNotification(pending.invite.roomId));
    if (incomingInvite?.invite.roomId == pending.invite.roomId) {
      incomingInvite = null;
      _emit();
    }
    await joinInvite(pending.invite);
  }

  /// Enables Together if needed and joins the invited room in one step.
  Future<void> joinInvite(SocialMessageInvite invite) async {
    if (!enabled) {
      await setEnabled(true);
    } else if (owner == null) {
      await start();
    }
    if (room?.id == invite.roomId) return;
    await createOrJoin(invite.shareUri.toString());
  }

  /// Creates a room if needed and sends an official Listen Together invite to
  /// [friend] via private message.
  Future<Uri> inviteFriend(SocialUser friend) async {
    if (!enabled) {
      await setEnabled(true);
    } else if (owner == null) {
      await start();
    }
    final uid = owner;
    if (uid == null) throw const FeatureFailure('请先登录后再邀请好友');
    if (friend.id == uid) throw const FeatureFailure('不能邀请自己一起听');
    if (room == null) {
      await createOrJoin();
    }
    final activeRoom = room;
    if (activeRoom == null) throw const FeatureFailure('未能创建一起听房间');
    final song = studio.current;
    final songId = song != null && song.canSyncTogether ? song.remoteId : null;
    final inviteUri = activeRoom.invite(uid, songId);
    await SocialApi(
      studio.backend.runFeature,
    ).send(friend.id, '邀请你一起听歌 $inviteUri');
    playbackChanged(force: true);
    return inviteUri;
  }

  Future<void> createOrJoin([String? invitation]) async {
    final token = epoch;
    if (!_active(token) || owner == null) {
      throw const FeatureFailure('请先登录并开启一起听');
    }
    final invite = invitation == null
        ? null
        : TogetherRoom.parseInvite(invitation);
    if (invitation != null && invite == null) {
      throw const FeatureFailure('请输入完整的网易云一起听邀请链接');
    }
    lastSummary = null;
    final data = await _call(
      invite == null
          ? NeteaseEndpoint.listentogetherRoomCreate
          : NeteaseEndpoint.listentogetherAccept,
      invite == null
          ? {}
          : {'roomId': invite.room, 'inviterId': invite.inviter},
    );
    if (!_active(token)) return;
    if (data['success'] == false) throw const FeatureFailure('未能进入房间');
    final next = TogetherRoom.parse(data);
    if (next != null) {
      _installRoom(next);
      _emit();
    }
    if (next == null || invite != null) {
      _forceNextSync = true;
      await refresh();
    }
    if (!_active(token)) return;
    if (room == null) throw const FeatureFailure('未能获取房间，请刷新状态');
    if (invite == null) {
      playbackChanged(force: true);
    }
  }

  List<String> _cloudQueueIds() => [
    for (final track in studio.queue.take(1000))
      if (track.canSyncTogether) track.remoteId,
  ];

  int _extractMaxVersion(dynamic playlist) {
    if (playlist is! Map) return 0;
    final versions = playlist['version'];
    var maxVer = 0;
    if (versions is List) {
      for (final entry in versions.whereType<Map>()) {
        final v = entry['version'];
        final parsed = v is num ? v.toInt() : int.tryParse('$v') ?? 0;
        if (parsed > maxVer) maxVer = parsed;
      }
    }
    return maxVer;
  }

  Future<void> _applyRemotePlaylist(
    Map data,
    bool Function() active,
    String? localQueueBefore,
  ) async {
    final playlist = data['playlist'];
    if (playlist is! Map) return;
    final remoteVer = _extractMaxVersion(playlist);
    if (remoteVer > _playlistVersion) {
      _playlistVersion = remoteVer;
    }
    final display = playlist['displayList'];
    final ids = display is Map ? display['result'] : display;
    if (ids is! List || ids.isEmpty) return;
    final valid = ids.map(socialId).whereType<String>().take(1000).toList();
    final signature = valid.join(',');
    if (valid.isEmpty) return;
    final currentSig = _cloudQueueIds().join(',');
    if (signature == _remoteQueue &&
        (_remoteSyncableQueue == null || _remoteSyncableQueue == currentSig)) {
      return;
    }
    if (!active() || localQueueBefore != _lastQueue) return;

    final known = {
      for (final track in studio.queue)
        if (!track.isLocal) track.remoteId: track,
    };
    final missing = valid
        .where((key) => !known.containsKey(key))
        .toSet()
        .toList();
    for (var start = 0; start < missing.length; start += 200) {
      final fetched = await _songs(missing.skip(start).take(200).toList());
      if (!active() || localQueueBefore != _lastQueue) return;
      known.addEntries(fetched.map((song) => MapEntry(song.remoteId, song)));
    }
    final songs = [
      for (final key in valid)
        if (known[key] case final song? when song.canSyncTogether) song,
    ];
    if (songs.isEmpty) return;
    final syncableSig = [for (final song in songs) song.remoteId].join(',');
    bool stillCurrent() => active() && localQueueBefore == _lastQueue;
    if (syncableSig != currentSig) {
      await studio.adoptRoomQueue(songs, stillCurrent);
    }
    if (stillCurrent()) {
      _remoteQueue = signature;
      _remoteSyncableQueue = syncableSig;
      _remember();
    }
  }

  Future<List<StudioTrack>> _songs(List<String> ids) async {
    final reply = FeatureReply(
      await studio.backend.runFeature(NeteaseEndpoint.songDetail, {
        'ids': ids.join(','),
      }),
    );
    reply.requireSuccess();
    final raw = reply.body is Map ? reply.body['songs'] : null;
    if (raw is! List) return [];
    final tracks = {
      for (final track
          in raw.map(StudioTrack.fromCloud).whereType<StudioTrack>())
        track.remoteId: track,
    };
    return [for (final id in ids) ?tracks[id]];
  }

  Future<void> leave() async {
    final token = epoch, id = room?.id;
    final peerId = partner?.id;
    final fallbackSecs = sessionDuration.inSeconds;
    final fallbackSongs = _sessionSongs.length;
    if (!_active(token) || id == null) return;
    final data = await _call(NeteaseEndpoint.listentogetherEnd, {'roomId': id});
    if (!_active(token)) return;
    if (data['success'] == false) throw const FeatureFailure('未能结束房间');
    final summary = TogetherSummary.parse(data['shareInfo']);
    lastSummary = summary;
    if (peerId != null) {
      final prior = _partnerStats[peerId];
      final nextSecs = summary != null && summary.totalDurationSeconds > 0
          ? summary.totalDurationSeconds
          : (prior?.totalSeconds ?? 0) + fallbackSecs;
      final nextSongs = summary != null && summary.totalListenCount > 0
          ? summary.totalListenCount
          : (prior?.totalSongs ?? 0) + fallbackSongs;
      _partnerStats[peerId] = (totalSeconds: nextSecs, totalSongs: nextSongs);
      unawaited(_saveStats());
    }
    epoch++;
    _cancelReconnect();
    _installRoom(null);
    _emit();
  }

  void _remember() {
    _lastSong = studio.current != null && studio.current!.canSyncTogether
        ? studio.current!.remoteId
        : null;
    _playing = studio.playing;
    _lastQueue = _cloudQueueIds().join(',');
  }

  void playbackChanged({bool seek = false, bool force = false}) {
    final id = room?.id,
        currentTrack = studio.current,
        song = currentTrack != null && currentTrack.canSyncTogether
            ? currentTrack.remoteId
            : null,
        token = epoch,
        uid = owner;
    if (!_active(token) ||
        studio.applyingRoomPlayback ||
        studio.switchingTrack ||
        studio.phase == PlaybackPhase.stopped ||
        (!allowAutomaticAdvance && studio.phase == PlaybackPhase.completed) ||
        id == null ||
        song == null ||
        uid == null) {
      return;
    }
    final queue = _cloudQueueIds().join(','),
        changed = force || queue != _lastQueue;
    final former = _lastSong,
        playing = studio.playing,
        status = playing ? 'PLAY' : 'PAUSE';
    final command = force || former != song
        ? 'GOTO'
        : seek
        ? 'seek'
        : playing != _playing
        ? status
        : null;
    if (command == null && !changed) return;
    final progress = studio.timeline.value.position.inMilliseconds;
    _lastSong = song;
    _playing = playing;
    _lastQueue = queue;
    _recordSessionSong(song);
    ++_localRevision;
    if (command != null) {
      _localChange = (
        song: song,
        playing: playing,
        progress: progress,
        at: _clock.elapsedMilliseconds,
      );
    }
    _commands = _commands
        .then((_) async {
          if (!_active(token) || room?.id != id) return;
          if (changed && queue.isNotEmpty) {
            final nextVersion = ++_playlistVersion;
            await _call(NeteaseEndpoint.listentogetherSyncListCommand, {
              'roomId': id,
              'commandType': 'REPLACE',
              'userId': uid,
              'version': nextVersion,
              'displayList': queue,
              'randomList': queue,
            });
            if (_active(token) && room?.id == id) _remoteQueue = queue;
          }
          if (!_active(token) || room?.id != id) return;
          if (command != null) {
            await _call(NeteaseEndpoint.listentogetherPlayCommand, {
              'roomId': id,
              'commandType': command,
              'progress': progress,
              'playStatus': status,
              'formerSongId': former ?? '-1',
              'targetSongId': song,
              'clientSeq': sequence++,
            });
          }
          if (_active(token) && room?.id == id) {
            _syncError(null);
          }
        })
        .catchError((Object _) {
          if (_active(token) && room?.id == id) {
            _lastQueue = null;
            _forceNextSync = true;
            _syncError('播放同步暂时中断，正在重连…');
            _scheduleReconnect();
          }
        });
  }

  Future<void> _heartbeat() async {
    final id = room?.id, token = epoch;
    if (id == null || _polling || !_active(token)) return;
    _polling = true;
    try {
      await _commands;
      if (!_active(token) || room?.id != id) return;
      final track = studio.current;
      final song = track != null && track.canSyncTogether
          ? track.remoteId
          : null;
      if (song != null) {
        final data = await _call(NeteaseEndpoint.listentogetherHeatbeat, {
          'roomId': id,
          'songId': song,
          'playStatus': studio.playing ? 'PLAY' : 'PAUSE',
          'progress': studio.timeline.value.position.inMilliseconds,
        });
        final serverTime = data['time'] is num
            ? (data['time'] as num).toInt()
            : int.tryParse('${data['time']}');
        if (serverTime != null && serverTime > 1500000000000) {
          _serverClockOffsetMs =
              serverTime - DateTime.now().millisecondsSinceEpoch;
        }
      }
    } finally {
      _polling = false;
    }
  }

  /// Polls BOTH the room's synced playlist AND latest playCommand in a single
  /// `listentogetherSyncPlaylistGet` request (with fallback to `roomCheck` for
  /// legacy/mocked schemas).
  Future<void> _pollRoomState({bool forceSync = false}) {
    if (_playPoll case final pending?) return pending;
    final id = room?.id, token = epoch, revision = _localRevision;
    if (id == null || !_active(token)) return Future.value();
    bool active() =>
        _active(token) && id == room?.id && revision == _localRevision;
    final task = () async {
      await _commands;
      if (!active() || studio.switchingTrack) return;
      final localQueueBefore = _lastQueue;
      final before = _clock.elapsedMilliseconds;
      final data = await _call(NeteaseEndpoint.listentogetherSyncPlaylistGet, {
        'roomId': id,
      });
      if (!active() || studio.switchingTrack) return;

      // 1. Always sync playlist first so the target song is already in queue.
      await _applyRemotePlaylist(data, active, localQueueBefore);
      if (!active() || studio.switchingTrack) return;

      // 2. Read playback command from syncPlaylistGet (`data.playCommand`),
      //    falling back to `listentogetherRoomCheck` only if absent.
      var state = _playState(data);
      if (state == null) {
        final fallback = await _call(NeteaseEndpoint.listentogetherRoomCheck, {
          'roomId': id,
        });
        if (!active() || studio.switchingTrack) return;
        state = _playState(fallback);
      }

      if (state != null) {
        final shouldForce = forceSync || _forceNextSync;
        await _applyRemote(state, active, before, forceSync: shouldForce);
        if (active() && shouldForce) _forceNextSync = false;
      } else if (active()) {
        _syncError(null);
      }
    }();
    late final Future<void> pending;
    pending = task.whenComplete(() {
      if (identical(_playPoll, pending)) _playPoll = null;
    });
    return _playPoll = pending;
  }

  Map? _playState(Map data) {
    final info = data['roomInfo'];
    for (final state in [
      data['playCommand'],
      data['playStatusInfo'],
      data['playInfo'],
      data['commandInfo'],
      if (info is Map) ...[
        info['playCommand'],
        info['playStatusInfo'],
        info['playInfo'],
        info['commandInfo'],
        info,
      ],
      data,
    ].whereType<Map>()) {
      if (socialId(
                state['targetSongId'] ??
                    state['songId'] ??
                    state['currentSongId'],
              ) !=
              null &&
          ['PLAY', 'PAUSE'].contains(state['playStatus'])) {
        return state;
      }
    }
    return null;
  }

  Future<void> _applyRemote(
    Map state,
    bool Function() active,
    int before, {
    bool forceSync = false,
  }) async {
    final id = socialId(
          state['targetSongId'] ?? state['songId'] ?? state['currentSongId'],
        ),
        status = state['playStatus'];
    if (id == null || !['PLAY', 'PAUSE'].contains(status)) return;
    if (status == 'PLAY' && _unplayableSongs.contains(id) && !forceSync) {
      return;
    }

    // Keep clientSeq strictly ahead of the server's latest command sequence so
    // subsequent bidirectional commands from either user are never dropped.
    final remoteClientSeq = int.tryParse('${state['clientSeq']}');
    if (remoteClientSeq != null && remoteClientSeq >= sequence) {
      sequence = remoteClientSeq + 1;
    }

    final raw = int.tryParse('${state['progress']}');
    final stamp = int.tryParse('${state['serverSeq'] ?? state['updateTime']}');
    final snapshot = (
      song: id,
      playing: status == 'PLAY',
      progress: raw != null && raw >= 0 ? raw : null,
      stamp: stamp,
    );
    final old = _lastRemote;
    if (old?.stamp != null &&
        snapshot.stamp != null &&
        snapshot.stamp! < old!.stamp!) {
      return;
    }
    final now = _clock.elapsedMilliseconds;
    final senderId = socialId(state['userId']);
    final fromPartner =
        senderId != null && owner != null && senderId != owner;
    if (forceSync || fromPartner) {
      _localChange = null;
    } else if (_localChange case final local?) {
      final elapsed = now - local.at;
      final confirmed =
          snapshot.song == local.song &&
          snapshot.playing == local.playing &&
          snapshot.progress != null &&
          (snapshot.progress! - local.progress - (local.playing ? elapsed : 0))
                  .abs() <
              2000;
      if (!confirmed && elapsed < 2200) return;
      _localChange = null;
    }
    final isNewSnapshot = old != snapshot;
    if (isNewSnapshot) {
      _lastRemote = snapshot;
      _observedAt = (before + now) ~/ 2;
    }
    final commandType = '${state['commandType'] ?? ''}'.toUpperCase();
    final explicitSeek = isNewSnapshot && commandType == 'SEEK';

    final track = studio.current?.remoteId == id
        ? studio.current
        : studio.queue.where((song) => song.remoteId == id).firstOrNull ??
              (await _songs([id])).firstOrNull;
    if (!active()) return;
    if (track == null) {
      _syncError('未能读取房间歌曲');
      return;
    }

    Duration? target() {
      final base = snapshot.progress;
      if (base == null) return null;
      final int elapsed;
      if (!snapshot.playing) {
        elapsed = 0;
      } else if (stamp != null && stamp > 1500000000000) {
        // Real NetEase serverSeq is epoch ms when the PLAY/SEEK command occurred.
        // Using server-calibrated clock keeps progress synced even across long
        // disconnects without needing any fresh command from the partner!
        elapsed = math.max(0, serverNowMs - stamp);
      } else {
        elapsed = math.max(0, _clock.elapsedMilliseconds - _observedAt);
      }
      final time = base + elapsed;
      return Duration(
        milliseconds: track.duration > Duration.zero
            ? time.clamp(0, track.duration.inMilliseconds)
            : time,
      );
    }

    // A guest waiting at the end must not restart the same finished track.
    final position = target();
    if (!allowAutomaticAdvance &&
        studio.current?.remoteId == id &&
        studio.phase == PlaybackPhase.completed &&
        snapshot.playing &&
        (position == null ||
            track.duration - position < const Duration(seconds: 2))) {
      return;
    }

    final outcome = await studio.applyRoomPlayback(
      track,
      snapshot.playing,
      target,
      active,
      forceSync: forceSync || explicitSeek,
    );
    if (!active()) return;
    switch (outcome) {
      case RoomPlaybackResult.unavailable:
        _unplayableSongs.add(id);
        await skipUnavailableTrack(track);
      case RoomPlaybackResult.transientError:
        // Slow network / transient fetch error: do NOT overwrite _remember() or
        // leave the listener paused; force the next 800ms poll to retry cleanly.
        _lastRemote = null;
        _forceNextSync = true;
        _syncError('网络较慢，正在重试同步当前歌曲…');
      case RoomPlaybackResult.skipped:
        return;
      case RoomPlaybackResult.synced:
        _unplayableSongs.remove(id);
        _recordSessionSong(id);
        _remember();
        _syncError(
          studio.current?.remoteId == id && studio.playing == snapshot.playing
              ? null
              : '未能同步播放，请检查歌曲权限或网络',
        );
    }
  }

  /// Automatically advances the shared Listen Together room to the next
  /// playable cloud track when either member lacks VIP / full playback rights
  /// for [failed], preventing the room from stalling on an unplayable song.
  Future<void> skipUnavailableTrack(
    StudioTrack failed, {
    List<StudioTrack>? candidates,
  }) async {
    final token = epoch, id = room?.id;
    if (!_active(token) || id == null || _skippingUnavailable) return;
    _skippingUnavailable = true;
    try {
      _unplayableSongs.add(failed.remoteId);
      final source = candidates != null && candidates.isNotEmpty
          ? candidates
          : studio.queue;
      final cloudTracks = [
        for (final track in source)
          if (track.canSyncTogether) track,
      ];
      if (cloudTracks.isEmpty) {
        studio.notifyUser('《${failed.title}》暂无完整播放权限，队列中暂无可播放歌曲');
        _syncError(null);
        return;
      }
      if (candidates != null && candidates.isNotEmpty) {
        await studio.adoptRoomQueue(
          cloudTracks,
          () => _active(token) && room?.id == id,
        );
        if (!_active(token) || room?.id != id) return;
      }
      final currentIndex = cloudTracks.indexWhere(
        (song) => song.remoteId == failed.remoteId,
      );
      final startIndex = currentIndex >= 0 ? currentIndex + 1 : 0;
      for (var step = 0; step < cloudTracks.length; step++) {
        if (!_active(token) || room?.id != id) return;
        final candidate =
            cloudTracks[(startIndex + step) % cloudTracks.length];
        if (_unplayableSongs.contains(candidate.remoteId)) continue;
        _lastRemote = null;
        _forceNextSync = false;
        final attempt = await studio.applyRoomPlayback(
          candidate,
          true,
          () => Duration.zero,
          () => _active(token) && room?.id == id,
          forceSync: true,
        );
        if (!_active(token) || room?.id != id) return;
        if (attempt == RoomPlaybackResult.unavailable) {
          _unplayableSongs.add(candidate.remoteId);
          continue;
        }
        if (attempt == RoomPlaybackResult.synced) {
          studio.notifyUser(
            '《${failed.title}》需要 VIP 或暂无播放权限，已自动切换至《${candidate.title}》',
          );
          _unplayableSongs.remove(candidate.remoteId);
          _recordSessionSong(candidate.remoteId);
          playbackChanged(force: true);
          _syncError(null);
          return;
        }
        _forceNextSync = true;
        return;
      }
      studio.notifyUser('《${failed.title}》暂无完整播放权限，队列中暂无双方均可播放的歌曲');
      _syncError(null);
    } finally {
      _skippingUnavailable = false;
    }
  }

  @override
  void dispose() {
    closed = true;
    epoch++;
    _playTimer?.cancel();
    _heartbeatTimer?.cancel();
    _roomTimer?.cancel();
    _reconnectTimer?.cancel();
    _inviteTimer?.cancel();
    _clock.stop();
    super.dispose();
  }
}
