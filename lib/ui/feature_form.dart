import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

import '../api/netease.dart';
import '../features/catalog.dart';
import '../features/service.dart';
import '../studio/controller.dart';
import '../studio/track.dart';
import 'design.dart';
import 'photo_picker.dart';
import 'social_widgets.dart' show SocialImage;
import 'feature_layout.dart';
import 'record_widgets.dart';

Future<MusicUpload?> pickFeatureFile(String name) async {
  const audio = XTypeGroup(
    label: '音频',
    extensions: [
      'mp3',
      'm4a',
      'aac',
      'wav',
      'flac',
      'ogg',
      'opus',
      'aiff',
      'aif',
      'wma',
    ],
    mimeTypes: ['audio/*'],
    uniformTypeIdentifiers: ['public.audio'],
  );
  final XFile? file;
  try {
    file = name == 'imgFile'
        ? await pickPhoto()
        : await openFile(acceptedTypeGroups: const [audio]);
  } on FormatException catch (error) {
    throw FeatureFailure(error.message);
  }
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty) throw const FeatureFailure('所选文件为空');
  final extension = file.name.split('.').last.toLowerCase();
  final type =
      file.mimeType ??
      const {
        'jpg': 'image/jpeg',
        'jpeg': 'image/jpeg',
        'png': 'image/png',
        'webp': 'image/webp',
        'mp3': 'audio/mpeg',
        'wav': 'audio/wav',
        'm4a': 'audio/mp4',
        'flac': 'audio/flac',
        'ogg': 'audio/ogg',
        'opus': 'audio/ogg',
      }[extension] ??
      'application/octet-stream';
  return MusicUpload(file.name, bytes, contentType: type);
}

class FeatureForm extends StatefulWidget {
  const FeatureForm({
    super.key,
    required this.studio,
    required this.endpoint,
    this.initial = const {},
    this.useCurrentUser = false,
    this.pick = pickFeatureFile,
  });
  final StudioController studio;
  final NeteaseEndpoint endpoint;
  final Map<String, String> initial;
  final bool useCurrentUser;
  final Future<MusicUpload?> Function(String name) pick;
  @override
  State<FeatureForm> createState() => _FeatureFormState();
}

class _FeatureFormState extends State<FeatureForm> {
  late final feature = MusicFeature.byEndpoint[widget.endpoint]!;
  late final inputs = <String, String>{...widget.initial};
  final files = <String, MusicUpload>{};
  String extra = '', error = '', verification = '';
  bool busy = false, selecting = false, details = false, showPrivate = false;
  bool sending = false, extraOpen = false;
  FeatureReply? reply;
  List<StudioTrack> tracks = [];
  List<FeatureRow> rows = [];
  bool get currentUser =>
      widget.useCurrentUser && (inputs['uid'] ?? '').trim().isEmpty;
  String get title => feature.title;

  Future<void> pick(String key) async {
    if (selecting || busy) return;
    setState(() => selecting = true);
    try {
      final file = await widget.pick(key);
      if (mounted && file != null) {
        setState(() {
          files[key] = file;
          error = '';
        });
      }
    } catch (failure) {
      if (mounted) {
        setState(
          () => error = failure is FeatureFailure ? failure.message : '文件读取失败',
        );
      }
    } finally {
      if (mounted) setState(() => selecting = false);
    }
  }

  Future<void> submit() async {
    if (busy || selecting) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final args = feature.parameters(
        {...inputs, if (currentUser) 'uid': 'current'},
        extra: extra,
        files: files,
      );
      if (feature.needsConfirmation && !await confirmFeature(context, title)) {
        return;
      }
      if (!mounted) return;
      setState(() => sending = true);
      final call = widget.studio.backend.runFeature;
      if (currentUser) {
        final account = FeatureReply(
          await call(NeteaseEndpoint.userAccount, {}),
        )..requireSuccess();
        if (!mounted) return;
        final profile = account.body is Map ? account.body['profile'] : null;
        final remote = account.body is Map ? account.body['account'] : null;
        final uid = profile is Map
            ? profile['userId']
            : remote is Map
            ? remote['id']
            : null;
        if (uid == null || uid == 0) {
          throw const FeatureFailure('请先登录网易云，或填写用户 ID');
        }
        args['uid'] = '$uid';
      }
      final token = verification.trim();
      verification = '';
      final result = FeatureReply(
        await call(
          widget.endpoint,
          args,
          verification: token.isEmpty ? null : token,
        ),
      );
      if (!mounted) return;
      if (result.ok &&
          const {
            NeteaseEndpoint.playlistCreate,
            NeteaseEndpoint.playlistDelete,
            NeteaseEndpoint.playlistTracks,
            NeteaseEndpoint.playlistSubscribe,
          }.contains(widget.endpoint)) {
        widget.studio.refreshLibrary();
      }
      setState(() {
        reply = result;
        tracks = result.tracks(widget.endpoint);
        rows = result.rows(widget.endpoint);
        details = false;
        showPrivate = false;
      });
    } on FormatException catch (failure) {
      if (mounted) {
        setState(
          () => error =
              failure.message.startsWith('请') ||
                  failure.message.startsWith('补充')
              ? failure.message
              : '请检查 JSON 格式',
        );
      }
    } on FeatureFailure catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } catch (_) {
      if (mounted) setState(() => error = '未能执行，请检查参数或连接');
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          sending = false;
        });
      }
    }
  }

  void edit() {
    setState(() {
      reply = null;
      rows = [];
      tracks = [];
      details = false;
      showPrivate = false;
    });
  }

  void go(NeteaseEndpoint target, [Map<String, String> arguments = const {}]) =>
      Navigator.of(context).push(
        featureRoute(
          context,
          FeatureForm(
            studio: widget.studio,
            endpoint: target,
            initial: arguments,
          ),
        ),
      );
  Widget field(String key) {
    final label =
        '${fieldLabel(key)}${feature.requiredField(key) && !(widget.useCurrentUser && key == 'uid') ? ' *' : ''}';
    if (MusicFeature.isFile(key)) {
      return StudioRow(
        key: ValueKey('field-$key'),
        leading: Icon(
          key == 'imgFile' ? CupertinoIcons.photo : CupertinoIcons.music_note,
        ),
        title: label,
        detail: files[key]?.name ?? '未选择',
        trailing: const Icon(CupertinoIcons.folder_open),
        onTap: busy || selecting ? null : () => pick(key),
      );
    }
    final choices =
        widget.endpoint == NeteaseEndpoint.playlistTracks && key == 'op'
        ? const {'add': '添加', 'del': '移除'}
        : widget.endpoint == NeteaseEndpoint.playlistCreate && key == 'privacy'
        ? const {'0': '公开', '10': '私密'}
        : null;
    if (choices != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: type(14)),
          const SizedBox(height: 6),
          ModeSelector(
            choices.values.toList(),
            choices.keys.toList().indexOf(inputs[key] ?? ''),
            (index) =>
                setState(() => inputs[key] = choices.keys.elementAt(index)),
            key: ValueKey('field-$key'),
            enabled: !busy,
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: type(14, weight: FontWeight.w600)),
        const SizedBox(height: 5),
        GlassInput(
          key: ValueKey('field-$key'),
          initialValue: inputs[key],
          enabled: !busy,
          obscureText: MusicFeature.secret(key),
          enableSuggestions: !MusicFeature.secret(key),
          autocorrect: false,
          onChanged: (value) => inputs[key] = value,
          minLines: 1,
          maxLines: MusicFeature.secret(key)
              ? 1
              : const {'description', 'content', 'data'}.contains(key)
              ? 4
              : 1,
          textAlign: TextAlign.start,
          decoration: fieldDecoration(context),
          placeholder: widget.useCurrentUser && key == 'uid'
              ? '当前登录账号'
              : key == 'ids' || key == 'tracks'
              ? '123,456'
              : key != fieldLabel(key)
              ? key
              : null,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = reply;
    final resultTracks = tracks, resultRows = rows;
    final margin = MediaQuery.sizeOf(context).width < 600 ? 18.0 : 32.0;
    return FeatureFrame(
      name: title,
      child: softSwap(
        context,
        expand: true,
        child: CustomScrollView(
          key: ValueKey(result == null),
          primary: false,
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(margin, 18, margin, 12),
              sliver: SliverToBoxAdapter(
                child: Text(feature.endpoint.path, style: mono(13)),
              ),
            ),
            if (result == null)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(margin, 0, margin, 28),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final name in feature.fields)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: field(name),
                        ),
                      StudioRow(
                        title: '补充参数',
                        trailing: AnimatedRotation(
                          turns: extraOpen ? .5 : 0,
                          duration: motionTime(context, stateDuration),
                          curve: stateEase,
                          child: const Icon(
                            CupertinoIcons.chevron_down,
                            size: 16,
                          ),
                        ),
                        onTap: () => setState(() => extraOpen = !extraOpen),
                      ),
                      reveal(
                        context,
                        !extraOpen
                            ? null
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (!feature.local)
                                    GlassInput(
                                      key: const ValueKey(
                                        'feature-verification',
                                      ),
                                      initialValue: verification,
                                      obscureText: true,
                                      autocorrect: false,
                                      enableSuggestions: false,
                                      enabled: !busy,
                                      onChanged: (value) =>
                                          verification = value,
                                      placeholder: '官方验证凭证（如需）',
                                      textAlign: TextAlign.start,
                                      decoration: fieldDecoration(context),
                                    ),
                                  GlassInput(
                                    key: const ValueKey('feature-extra'),
                                    initialValue: extra,
                                    enabled: !busy,
                                    minLines: 2,
                                    maxLines: 6,
                                    onChanged: (value) => extra = value,
                                    autocorrect: false,
                                    placeholder: 'JSON  {}',
                                    textAlign: TextAlign.start,
                                    decoration: fieldDecoration(context),
                                  ),
                                ],
                              ),
                      ),
                      reveal(
                        context,
                        error.isEmpty
                            ? null
                            : Padding(
                                key: ValueKey(error),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                child: Text(
                                  error,
                                  style: type(
                                    14,
                                    color: palette(context).error,
                                  ),
                                ),
                              ),
                      ),
                      const SizedBox(height: 16),
                      ActionPill(
                        feature.local
                            ? '本机执行'
                            : feature.needsConfirmation
                            ? '提交'
                            : '查询',
                        primary: true,
                        key: const ValueKey('feature-run'),
                        onTap: busy || selecting ? null : submit,
                        icon: feature.local
                            ? CupertinoIcons.play_fill
                            : CupertinoIcons.cloud,
                      ),
                      reveal(
                        context,
                        !sending
                            ? null
                            : const Padding(
                                padding: EdgeInsets.only(top: 8),
                                child: GlassActivity(),
                              ),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: margin),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        result.ok ? '已完成' : result.message,
                        style: type(20, weight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          ActionPill(
                            '修改参数',
                            key: const ValueKey('feature-edit'),
                            onTap: edit,
                            icon: CupertinoIcons.slider_horizontal_3,
                          ),
                          ActionPill(
                            details ? '收起结果' : '结果详情',
                            key: const ValueKey('feature-details'),
                            onTap: () => setState(() => details = !details),
                          ),
                          if (result.ok &&
                              widget.endpoint ==
                                  NeteaseEndpoint.playlistTrackAll)
                            ActionPill(
                              '编辑歌单歌曲',
                              onTap: () => go(NeteaseEndpoint.playlistTracks, {
                                'pid': inputs['id'] ?? '',
                              }),
                            ),
                        ],
                      ),
                      reveal(
                        context,
                        details || tracks.isEmpty && rows.isEmpty
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ActionPill(
                                    showPrivate ? '隐藏授权字段' : '显示授权字段',
                                    onTap: () => setState(
                                      () => showPrivate = !showPrivate,
                                    ),
                                    icon: showPrivate
                                        ? CupertinoIcons.eye_slash
                                        : CupertinoIcons.eye,
                                  ),
                                  CopyText(
                                    showPrivate
                                        ? const JsonEncoder.withIndent('  ')
                                              .convert(result.envelope)
                                        : result.display,
                                    style: mono(13),
                                  ),
                                ],
                              )
                            : null,
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: margin),
                sliver: SliverList.builder(
                  itemCount: resultTracks.length,
                  itemBuilder: (context, index) => ListenableBuilder(
                    listenable: widget.studio,
                    builder: (context, child) => TrackRow(
                      track: resultTracks[index],
                      onlineArt: true,
                      order: index,
                      studio: widget.studio,
                      playlist: resultTracks,
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(margin, 0, margin, 24),
                sliver: SliverList.builder(
                  itemCount: resultRows.length,
                  itemBuilder: (context, index) {
                    final row = resultRows[index];
                    return StudioRow(
                      key: ValueKey('feature-row-$index'),
                      leading: row.next == NeteaseEndpoint.playlistTrackAll
                          ? SocialImage(row.cover, person: false)
                          : null,
                      title: row.title,
                      detail: row.detail,
                      onTap: row.next == null
                          ? null
                          : () => go(row.next!, row.parameters),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
