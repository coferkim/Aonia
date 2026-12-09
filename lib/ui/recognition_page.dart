import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../api/netease.dart';
import '../features/service.dart';
import '../studio/controller.dart';
import '../studio/track.dart';
import 'design.dart';
import 'feature_layout.dart';
import 'record_widgets.dart';

class RecognitionPage extends StatefulWidget {
  const RecognitionPage(this.studio, {super.key});
  final StudioController studio;
  @override
  State<RecognitionPage> createState() => _RecognitionPageState();
}

class _RecognitionPageState extends State<RecognitionPage> {
  static const channel = MethodChannel('aonia/recognition');
  static const earlySeconds = 8, captureSeconds = 15;
  static int _nextToken = 0;
  int generation = 0;
  bool micMode = false;
  String? stage, message;
  List<StudioTrack> songs = [];
  Future<void>? earlyMatch;

  bool active(int token) => mounted && token == generation && stage != null;

  void stopCapture() => channel.invokeMethod<void>('cancel').ignore();

  void cancel() {
    generation++;
    if (stage != null) stopCapture();
    stage = null;
  }

  @override
  void initState() {
    super.initState();
    channel.setMethodCallHandler((call) async {
      final value = call.arguments;
      final token = generation;
      if (call.method != 'candidate' ||
          value is! Map ||
          value['token'] != token ||
          !active(token) ||
          earlyMatch != null) {
        return;
      }
      earlyMatch = checkEarly(token, value['fingerprint']);
    });
  }

  @override
  void dispose() {
    channel.setMethodCallHandler(null);
    cancel();
    super.dispose();
  }

  Future<void> checkEarly(int token, Object? fingerprint) async {
    try {
      final found = await match(
        fingerprint,
        earlySeconds,
        const Duration(seconds: 6),
      );
      if (active(token) && found.isNotEmpty) {
        stopCapture();
        finish(found);
      }
    } on Exception {
      // Short clips can lack enough acoustics; continue with the full sample.
    }
  }

  Future<List<StudioTrack>> match(
    Object? fingerprint,
    int seconds,
    Duration deadline,
  ) async {
    if (fingerprint is! String ||
        !RegExp(r'^[A-Za-z0-9+/]{4,16384}={0,2}$').hasMatch(fingerprint)) {
      throw const FeatureFailure('未能生成指纹，请重试');
    }
    final reply = FeatureReply(
      await widget.studio.backend
          .runFeature(NeteaseEndpoint.audioMatch, {
            'duration': seconds,
            'audioFP': fingerprint,
          })
          .timeout(deadline),
    );
    reply.requireSuccess();
    final data = reply.data, rows = data is Map ? data['result'] : null;
    return [
      if (rows is List)
        for (final row in rows.whereType<Map>())
          ?StudioTrack.fromCloud(row['song']),
    ];
  }

  void finish(List<StudioTrack> found) {
    ++generation;
    setState(() {
      stage = null;
      songs = found;
      message = found.isEmpty
          ? (micMode ? '未找到匹配，试试靠近麦克风清晰哼唱或外放副歌' : '未找到匹配，试试副歌部分')
          : '已识别';
    });
  }

  Future<void> start() async {
    final token = generation = ++_nextToken;
    final useMic = micMode;
    if (useMic && widget.studio.playing) {
      unawaited(widget.studio.setSystemPlaying(false));
    }
    setState(() {
      songs = [];
      earlyMatch = null;
      stage = useMic ? '正在听麦克风声音…' : '正在聆听…';
      message = null;
    });
    try {
      final fingerprint = await channel
          .invokeMethod<String>(useMic ? 'captureMic' : 'capture', token)
          .timeout(const Duration(minutes: 2));
      if (!active(token)) return;
      setState(() => stage = '正在匹配歌曲…');
      await earlyMatch;
      if (!active(token)) return;
      final found = await match(
        fingerprint,
        captureSeconds,
        const Duration(seconds: 18),
      );
      if (active(token)) finish(found);
    } catch (error) {
      if (active(token)) {
        if (stage == '正在聆听…' || stage == '正在听麦克风声音…') {
          await earlyMatch;
          if (!active(token)) return;
          stopCapture();
        }
        setState(
          () => message = error is PlatformException
              ? error.message ?? (useMic ? '未能捕获麦克风音频' : '未能捕获设备播放')
              : error is FeatureFailure
              ? error.message
              : '识别未完成，请重试',
        );
      }
    } finally {
      if (mounted && token == generation) setState(() => stage = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final listening = stage == '正在聆听…' || stage == '正在听麦克风声音…';
    return FeatureFrame(
      name: '听歌识曲',
      player: widget.studio,
      child: ListenableBuilder(
        listenable: widget.studio,
        builder: (context, _) => ListView(
          padding: EdgeInsets.fromLTRB(
            22,
            20,
            22,
            detailClearance(widget.studio.current != null),
          ),
          children: [
            Center(
              child: ModeSelector(
                const ['设备播放', '麦克风 / 哼唱'],
                micMode ? 1 : 0,
                (index) {
                  final next = index == 1;
                  if (next == micMode) return;
                  setState(() {
                    cancel();
                    micMode = next;
                    message = null;
                    songs = [];
                  });
                },
              ),
            ),
            const SizedBox(height: 28),
            Center(
              child: AnimatedScale(
                scale: listening ? 1.09 : 1,
                duration: motionTime(context, 270),
                curve: cleanEase,
                child: RoundTool(
                  key: const ValueKey('recognize-start'),
                  label: stage == null
                      ? (micMode ? '开始麦克风识曲' : '开始识别')
                      : '取消识别',
                  size: 80,
                  iconSize: 34,
                  fill: palette(context).accentWash,
                  color: palette(context).accent,
                  icon: stage == null
                      ? (micMode
                            ? CupertinoIcons.mic_fill
                            : CupertinoIcons.waveform)
                      : CupertinoIcons.stop_fill,
                  onTap: stage == null ? start : () => setState(cancel),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Center(
              child: Text(
                stage ?? message ?? (micMode ? '识别麦克风外放或哼唱的音乐' : '识别设备正在播放的音乐'),
                textAlign: TextAlign.center,
                style: type(16),
              ),
            ),
            const SizedBox(height: 6),
            Center(
              child: Text(
                micMode
                    ? '最多采集 $captureSeconds 秒麦克风声音，仅发送音频指纹'
                    : '最多采集 $captureSeconds 秒设备音频，仅发送指纹',
                textAlign: TextAlign.center,
                style: type(13, color: palette(context).muted),
              ),
            ),
            const SizedBox(height: 20),
            for (final (index, track) in songs.indexed)
              TrackRow(
                track: track,
                order: index,
                studio: widget.studio,
                playlist: songs,
                onlineArt: true,
              ),
          ],
        ),
      ),
    );
  }
}
