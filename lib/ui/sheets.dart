import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/physics.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform, ValueListenable;

import '../studio/backend.dart';
import '../features/social.dart';
import '../studio/controller.dart';
import '../studio/track.dart';
import '../studio/lyrics.dart';
import 'album_backdrop.dart';
import 'lyric_view.dart';
import 'mv_player.dart';
import 'search_history_view.dart';
import 'design.dart';
import 'cloud_pages.dart';
import 'cover_swipe.dart';
import 'feature_layout.dart';
import 'glass_popover.dart';
import 'liquid_surface.dart';
import 'water_scene.dart';
import 'full_player.dart';
import 'artist_page.dart';
import 'floating_player.dart';
import 'local_music_page.dart';
import 'player_ambience.dart';
import 'player_presence.dart';
import 'queue_modes.dart';
import 'record_widgets.dart';
import 'record_sleeve.dart';
import 'recognition_page.dart';
import 'together_page.dart';
import 'song_comments.dart';
import 'social_widgets.dart';
import 'social_profile.dart' show ProfilePage;

part 'desktop_player_sheet.dart';
part 'player_flight.dart';

final _playerSheets = Expando<ValueNotifier<int>>();

ValueNotifier<int>? _sheetCount(BuildContext context) {
  final route = ModalRoute.of(context);
  return route == null ? null : _playerSheets[route] ??= ValueNotifier(0);
}

ValueListenable<int> openPlayerSheetCount(BuildContext context) =>
    _sheetCount(context) ?? const AlwaysStoppedAnimation(0);

Future<void> openPlayer(
  BuildContext context,
  StudioController studio, {
  WaterSceneLink? scene,
  Rect? origin,
  PlayerSource? sourceParts,
}) async {
  final source = scene ?? SceneScope.maybeOf(context);
  final navigator = Navigator.of(context);
  final overlay = navigator.overlay!.context.findRenderObject()! as RenderBox;
  final anchor = origin == null
      ? null
      : overlay.globalToLocal(origin.topLeft) & origin.size;
  final route = RawDialogRoute<void>(
    barrierLabel: '关闭面板',
    barrierColor: const Color(0x230f1420),
    transitionDuration: motionTime(context, sourceParts == null ? 285 : 455),
    transitionBuilder: (_, animation, secondary, child) => child,
    pageBuilder: (context, animation, secondary) => SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          10,
          10,
          MediaQuery.viewInsetsOf(context).bottom + 10,
        ),
        child: _PlayerCanvas(
          studio: studio,
          scene: source,
          sourceParts: sourceParts,
          origin: anchor?.shift(
            Offset(
              -10 - MediaQuery.paddingOf(context).left,
              -10 - MediaQuery.paddingOf(context).top,
            ),
          ),
          animation: animation,
        ),
      ),
    ),
  );
  // Hide only the source route's mini player behind the translucent sheet.
  // A detail page pushed from the sheet can still show its own controls.
  final openSheets = _sheetCount(context);
  if (openSheets != null) openSheets.value++;
  var restored = false;
  void restoreDock(AnimationStatus status) {
    if (status != AnimationStatus.dismissed || restored) return;
    restored = true;
    if (openSheets != null) openSheets.value--;
  }

  try {
    final popped = navigator.push(route);
    route.animation?.addStatusListener(restoreDock);
    await popped;
    await route.completed;
  } finally {
    restoreDock(AnimationStatus.dismissed);
    sourceParts?.dispose();
  }
}

class _PlayerCanvas extends StatefulWidget {
  const _PlayerCanvas({
    required this.studio,
    required this.animation,
    this.scene,
    this.origin,
    this.sourceParts,
  });
  final PlayerSource? sourceParts;
  final Animation<double> animation;
  final Rect? origin;
  final StudioController studio;
  final WaterSceneLink? scene;
  @override
  State<_PlayerCanvas> createState() => _PlayerCanvasState();
}

class _PlayerCanvasState extends State<_PlayerCanvas> {
  final destinations = _PlayerTargets();
  Rect? custom, start;
  Offset origin = Offset.zero;
  final translation = ValueNotifier(Offset.zero);
  bool resizing = false;
  late final arrival = CurvedAnimation(
    parent: widget.animation,
    curve: const Cubic(.30, .12, .28, 1),
    reverseCurve: const Cubic(.30, .025, .28, 1).flipped,
  );

  @override
  void dispose() {
    arrival.dispose();
    translation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final size = bounds.biggest;
      final desktop = const {
        TargetPlatform.windows,
        TargetPlatform.macOS,
        TargetPlatform.linux,
      }.contains(defaultTargetPlatform);
      final movable = desktop && size.width >= 440 && size.height >= 320;
      final minW = math.min(388.0, size.width),
          minH = math.min(354.0, size.height);
      Rect fit(Rect rect) {
        final width = rect.width.clamp(minW, size.width),
            height = rect.height.clamp(minH, size.height);
        return Rect.fromLTWH(
          rect.left.clamp(0, size.width - width),
          rect.top.clamp(0, size.height - height),
          width,
          height,
        );
      }

      final initial = Rect.fromCenter(
        center: size.center(Offset.zero),
        width: movable
            ? (size.width * .79).clamp(
                minW,
                math.max(minW, math.min(size.width, 960.0)),
              )
            : math.min(size.width, 542.0),
        height: math.min(
          movable ? 648.0 : 690.0,
          size.height * (movable ? .82 : .91),
        ),
      );
      final rect = fit(movable ? custom ?? initial : initial);
      void begin(DragStartDetails details, {bool resize = false}) {
        start = rect;
        origin = details.globalPosition;
        if (resize) setState(() => resizing = true);
      }

      void update(DragUpdateDetails details, bool resize) {
        final base = start;
        if (base == null) return;
        final delta = details.globalPosition - origin;
        if (resize) {
          setState(
            () => custom = Rect.fromLTRB(
              (base.left + delta.dx).clamp(0, base.right - minW),
              base.top,
              base.right,
              (base.bottom + delta.dy).clamp(base.top + minH, size.height),
            ),
          );
        } else {
          translation.value = fit(base.shift(delta)).topLeft - rect.topLeft;
        }
      }

      void end() {
        if (start == null) return;
        setState(() {
          if (!resizing) custom = fit(rect.shift(translation.value));
          start = null;
          resizing = false;
          translation.value = Offset.zero;
        });
      }

      return _PlayerTransfer(
        animation: arrival,
        target: rect,
        source: widget.origin,
        parts: widget.sourceParts,
        destinations: destinations,
        studio: widget.studio,
        desktop: desktop,
        child: ValueListenableBuilder<Offset>(
          valueListenable: translation,
          builder: (_, offset, child) =>
              Transform.translate(offset: offset, child: child),
          child: RepaintBoundary(
            child: PlayerPresence(
              enabled: desktop,
              builder: (context, idle) => PlayerSheet(
                studio: widget.studio,
                scene: widget.scene,
                idle: idle,
                resizing: resizing,
                canFloat:
                    desktop && defaultTargetPlatform == TargetPlatform.windows,
                handle: movable
                    ? PlayerGrip(
                        key: const ValueKey('player-drag'),
                        resize: false,
                        onStart: (details) => begin(details),
                        onUpdate: (details) => update(details, false),
                        onEnd: end,
                      )
                    : null,
                resize: movable
                    ? PlayerGrip(
                        key: const ValueKey('player-resize'),
                        resize: true,
                        onStart: (details) => begin(details, resize: true),
                        onUpdate: (details) => update(details, true),
                        onEnd: end,
                      )
                    : null,
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _PlayerAperture extends CustomClipper<Path> {
  const _PlayerAperture(this.frame, this.radius);
  final Rect frame;
  final double radius;

  @override
  Path getClip(Size size) =>
      Path()..addRRect(RRect.fromRectAndRadius(frame, Radius.circular(radius)));

  @override
  bool shouldReclip(_PlayerAperture oldClipper) =>
      frame != oldClipper.frame || radius != oldClipper.radius;
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader(
    this.title,
    this.studio,
    this.handle,
    this.canFloat,
    this.scene, {
    this.queue,
    this.showTranslate = false,
  });
  final String title;
  final StudioController studio;
  final Widget? handle;
  final bool canFloat, showTranslate;
  final WaterSceneLink? scene;
  final Widget? queue;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final compact = showTranslate && bounds.maxWidth < 430;
      final buttonSize = compact ? 38.0 : 44.0;
      final gap = compact ? 5.0 : 8.0;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          handle ?? const SizedBox(height: 10),
          Padding(
            padding: EdgeInsets.fromLTRB(
              compact ? 18 : 22,
              3,
              compact ? 12 : 14,
              3,
            ),
            child: Row(
              spacing: gap,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type(
                            compact ? 19 : 21,
                            weight: FontWeight.w700,
                          ),
                        ),
                      ),
                      ListenableBuilder(
                        listenable: studio.together,
                        builder: (context, _) {
                          if (studio.together.room == null) {
                            return const SizedBox.shrink();
                          }
                          return Flexible(
                            child: Padding(
                              padding: const EdgeInsets.only(left: 10),
                              child: TogetherLivePill(
                                key: const ValueKey('sheet-together-pill'),
                                studio: studio,
                                compact: bounds.maxWidth < 520,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                reveal(
                  context,
                  showTranslate
                      ? LyricTranslateButton(
                          key: const ValueKey('sheet-lyric-translate'),
                          enabled: studio.lyricTranslation,
                          size: buttonSize,
                          onTap: studio.toggleLyricTranslation,
                        )
                      : null,
                  axis: Axis.horizontal,
                ),
                if (queue != null) _slot(context, 'queue', queue!),
                if (canFloat)
                  RoundTool(
                    key: const ValueKey('detach-player'),
                    label: '桌面悬浮窗',
                    icon: CupertinoIcons.rectangle_on_rectangle,
                    size: buttonSize,
                    iconSize: compact ? 19 : 21,
                    onTap: () async {
                      final route = ModalRoute.of(context);
                      if (await FloatingBridge.open(
                            context,
                            studio,
                            scene: scene,
                          ) &&
                          context.mounted &&
                          route?.isCurrent == true) {
                        Navigator.pop(context);
                      }
                    },
                  ),
                _slot(
                  context,
                  'fullscreen',
                  RoundTool(
                    key: const ValueKey('sheet-fullscreen'),
                    label: '全屏播放',
                    icon: CupertinoIcons.fullscreen,
                    size: buttonSize,
                    iconSize: compact ? 19 : 21,
                    onTap: () => openFullPlayer(context, studio),
                  ),
                ),
                RoundTool(
                  key: const ValueKey('close-sheet'),
                  label: '关闭',
                  icon: CupertinoIcons.xmark,
                  size: buttonSize,
                  iconSize: compact ? 19 : 21,
                  fill: palette(context).fill,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

class SearchPage extends StatefulWidget {
  const SearchPage({
    super.key,
    required this.studio,
    this.showHeading = true,
    this.openSignal = 0,
  });
  final StudioController studio;
  final bool showHeading;
  final int openSignal;
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  static const labels = ['歌曲', '歌手', '用户'];
  late final api = SocialApi(widget.studio.backend.runFeature);
  final _text = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  int _request = 0, _suggestSerial = 0, selected = 0;
  bool picked = false;
  String query = '';
  List<String> suggestions = const [];
  List<String> history = const [];
  final chosen = <String>{};
  bool managing = false;
  int _historyRevision = 0;
  final pending = <int>{};
  final errors = <int, String>{};
  List<StudioTrack> songs = [];
  SocialPage<ArtistCredit> artists = const SocialPage([]);
  SocialPage<SocialUser> people = const SocialPage([]);
  List<int> get counts => [
    songs.length,
    artists.items.length,
    people.items.length,
  ];

  @override
  void initState() {
    super.initState();
    unawaited(_editHistory());
    if (widget.openSignal > 0) _focusAfterLayout();
  }

  @override
  void didUpdateWidget(SearchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.openSignal > 0 && widget.openSignal != oldWidget.openSignal) {
      _focusAfterLayout();
    }
  }

  void _focusAfterLayout() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  Future<void> _editHistory([Future<void> Function()? edit]) async {
    final token = ++_historyRevision;
    try {
      await edit?.call();
      final next = await widget.studio.searchHistory.read();
      if (!mounted || token != _historyRevision) return;
      setState(() {
        history = next;
        chosen.retainAll(next);
        if (next.isEmpty) managing = false;
      });
    } catch (_) {
      if (mounted) widget.studio.notifyUser('未能保存搜索记录');
    }
  }

  void _reset({bool clearSuggestions = true}) {
    _debounce?.cancel();
    _request++;
    if (clearSuggestions) {
      _suggestSerial++;
      suggestions = const [];
    }
    pending.clear();
    errors.clear();
    query = '';
    selected = 0;
    picked = false;
    songs = [];
    artists = const SocialPage([]);
    people = const SocialPage([]);
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final term = value.trim();
    if (term.isEmpty) {
      setState(_reset);
      return;
    }
    // Debounce live search & suggestions so typing (e.g. "长发") immediately
    // surfaces matches (e.g. "长发女孩") without clicking the Search button,
    // while keeping focus active and avoiding stale responses.
    _debounce = Timer(const Duration(milliseconds: 280), () {
      if (!mounted || _text.text.trim() != term) return;
      unawaited(_loadSuggestions(term));
      unawaited(_submit(live: true));
    });
  }

  Future<void> _loadSuggestions(String term) async {
    final serial = ++_suggestSerial;
    final items = await api.searchSuggestions(term);
    if (!mounted || serial != _suggestSerial || _text.text.trim() != term) {
      return;
    }
    setState(() => suggestions = items.take(8).toList());
  }

  Future<void> _submit({bool live = false}) async {
    _debounce?.cancel();
    if (!live) FocusScope.of(context).unfocus();
    final term = _text.text.trim();
    if (term.isEmpty) return;
    if (!live) {
      unawaited(_editHistory(() => widget.studio.searchHistory.add(term)));
    }
    setState(() {
      _reset(clearSuggestions: !live);
      managing = false;
      chosen.clear();
      query = term;
      pending.addAll([0, 1, 2]);
    });
    final serial = _request;
    Future<void> read<T>(
      int index,
      Future<T> Function() load,
      void Function(T) save,
    ) async {
      try {
        final value = await load();
        if (mounted && serial == _request) save(value);
      } catch (error) {
        if (mounted && serial == _request) {
          errors[index] = error is StudioError ? error.message : '搜索失败，请重试';
        }
      } finally {
        if (mounted && serial == _request) {
          setState(() {
            pending.remove(index);
            if (!picked && !pending.contains(0)) {
              final first = counts.indexWhere((count) => count > 0);
              selected = first >= 0
                  ? first
                  : errors.containsKey(0)
                  ? 0
                  : errors.keys.firstOrNull ?? 0;
            }
          });
        }
      }
    }

    await Future.wait([
      read(
        0,
        () => widget.studio.backend.searchCloud(term),
        (value) => songs = value,
      ),
      read(1, () => api.findArtists(term, 0), (value) => artists = value),
      read(2, () async {
        final id = socialId(term);
        if (id != null) return SocialPage([await api.profile(id)]);
        return api.findUsers(term, 0);
      }, (value) => people = value),
    ]);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.studio,
    builder: (context, child) {
      final records = songs;
      final hasResults = counts.any((count) => count > 0);
      final state =
          pending.contains(selected) || !hasResults && pending.isNotEmpty
          ? 'loading'
          : errors[selected] != null
          ? 'error'
          : query.isEmpty
          ? 'idle'
          : counts[selected] == 0
          ? 'empty'
          : 'list';
      final side = pageInset(MediaQuery.sizeOf(context).width);
      return Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: double.infinity,
          child: Column(
            children: [
              if (widget.showHeading)
                Padding(
                  padding: EdgeInsets.fromLTRB(side, 13, side, 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 6,
                      children: [
                        Text('搜索', style: type(30, weight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: Column(
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(side, 8, side, 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 620),
                          child: ValueListenableBuilder<TextEditingValue>(
                            valueListenable: _text,
                            builder: (context, value, _) => Row(
                              children: [
                                Expanded(
                                  child: GlassInput(
                                    key: const ValueKey('search-input'),
                                    controller: _text,
                                    focusNode: _focus,
                                    placeholder: '搜索歌曲、歌手或用户',
                                    decoration: fieldDecoration(context),
                                    textInputAction: TextInputAction.search,
                                    onChanged: _onQueryChanged,
                                    onSubmitted: (_) => _submit(),
                                    suffix: value.text.isEmpty
                                        ? null
                                        : RoundTool(
                                            key: const ValueKey('search-clear'),
                                            label: '清空搜索框',
                                            icon: CupertinoIcons.xmark,
                                            size: 44,
                                            iconSize: 13,
                                            onTap: () {
                                              _text.clear();
                                              setState(_reset);
                                            },
                                          ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                RoundTool(
                                  key: const ValueKey('search-submit'),
                                  label: '提交搜索',
                                  icon: CupertinoIcons.search,
                                  size: 44,
                                  fill: palette(context).ink,
                                  color: palette(context).paper,
                                  onTap: value.text.trim().isEmpty
                                      ? null
                                      : _submit,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    reveal(
                      context,
                      suggestions.isEmpty
                          ? null
                          : Padding(
                              key: const ValueKey('search-suggestions'),
                              padding: EdgeInsets.fromLTRB(side, 6, side, 2),
                              child: SizedBox(
                                height: 32,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: suggestions.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(width: 8),
                                  itemBuilder: (context, index) {
                                    final item = suggestions[index];
                                    final colors = palette(context);
                                    return SpringTap(
                                      key: ValueKey('search-suggest-$index'),
                                      label: '搜索建议 $item',
                                      radius: 16,
                                      onTap: () {
                                        _text.value = TextEditingValue(
                                          text: item,
                                          selection: TextSelection.collapsed(
                                            offset: item.length,
                                          ),
                                        );
                                        unawaited(_submit());
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: colors.ink.withValues(
                                            alpha: colors.dark ? .10 : .055,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                          border: Border.all(
                                            color: colors.rule,
                                            width: .7,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              CupertinoIcons.search,
                                              size: 12,
                                              color: colors.muted,
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              item,
                                              maxLines: 1,
                                              style: type(
                                                12.5,
                                                color: colors.ink,
                                                weight: FontWeight.w500,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                    ),
                    reveal(
                      context,
                      !hasResults
                          ? null
                          : Padding(
                              padding: EdgeInsets.fromLTRB(side, 6, side, 4),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: ModeSelector(
                                  labels,
                                  selected,
                                  (value) => setState(() {
                                    picked = true;
                                    selected = value;
                                  }),
                                ),
                              ),
                            ),
                    ),
                    Expanded(
                      child: softSwap(
                        context,
                        expand: true,
                        child: KeyedSubtree(
                          key: ValueKey((_request, state, selected)),
                          child: switch (state) {
                            'loading' => TrackListSkeleton(
                              count: 8,
                              scrollable: true,
                              avatarCircle: selected != 0,
                              showActions: selected == 0,
                              padding: EdgeInsets.fromLTRB(
                                side,
                                9,
                                side,
                                dockClearance(widget.studio.current != null),
                              ),
                            ),
                            'error' => Center(
                              child: EmptyShelf(
                                icon: CupertinoIcons.wifi_slash,
                                text: errors[selected]!,
                                action: '重试',
                                onTap: _submit,
                              ),
                            ),
                            'idle' => ListView(
                              padding: EdgeInsets.fromLTRB(
                                side,
                                12,
                                side,
                                dockClearance(widget.studio.current != null),
                              ),
                              children: [
                                if (history.isNotEmpty) ...[
                                  SearchHistoryView(
                                    items: history,
                                    selected: chosen,
                                    managing: managing,
                                    onManage: () => setState(() {
                                      if (!managing) {
                                        FocusScope.of(context).unfocus();
                                      }
                                      managing = !managing;
                                      chosen.clear();
                                    }),
                                    onDelete: (items) => _editHistory(
                                      () => widget.studio.searchHistory.remove(
                                        items,
                                      ),
                                    ),
                                    onTap: (term) {
                                      if (managing) {
                                        setState(() {
                                          if (!chosen.remove(term)) {
                                            chosen.add(term);
                                          }
                                        });
                                      } else {
                                        _text.text = term;
                                        unawaited(_submit());
                                      }
                                    },
                                  ),
                                  const SizedBox(height: 18),
                                ],
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    ActionPill(
                                      '听歌识曲',
                                      key: const ValueKey('open-recognition'),
                                      icon: CupertinoIcons.waveform,
                                      onTap: () => openSocial(
                                        context,
                                        RecognitionPage(widget.studio),
                                      ),
                                    ),
                                    RoundTool(
                                      key: const ValueKey('open-charts'),
                                      label: '排行榜',
                                      icon: CupertinoIcons.chart_bar,
                                      onTap: () => openSocial(
                                        context,
                                        FeatureFrame(
                                          name: '排行榜',
                                          player: widget.studio,
                                          child: CloudChartsPage(
                                            studio: widget.studio,
                                          ),
                                        ),
                                      ),
                                    ),
                                    RoundTool(
                                      key: const ValueKey('open-favorites'),
                                      label: '喜欢的音乐',
                                      icon: CupertinoIcons.heart,
                                      onTap: () => openSocial(
                                        context,
                                        FeatureFrame(
                                          name: '喜欢的音乐',
                                          player: widget.studio,
                                          child: CloudLikesPage(
                                            studio: widget.studio,
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (widget.studio.localLibrary != null)
                                      RoundTool(
                                        key: const ValueKey('open-local-music'),
                                        label: '本地音乐',
                                        icon: CupertinoIcons.folder,
                                        onTap: () => openSocial(
                                          context,
                                          LocalMusicPage(
                                            studio: widget.studio,
                                            embedded: false,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                            'empty' => Center(
                              child: EmptyShelf(
                                icon: CupertinoIcons.search,
                                text: hasResults
                                    ? '没有找到${labels[selected]}'
                                    : '没有找到相关结果',
                              ),
                            ),
                            _ when selected == 1 => SocialFeed<ArtistCredit>(
                              load: (offset, _) async => offset == 0
                                  ? artists
                                  : api.findArtists(query, offset),
                              identity: (artist) => artist.artistId!,
                              empty: '没有找到歌手',
                              loading: const TrackListSkeleton(
                                count: 6,
                                avatarCircle: true,
                                showActions: false,
                              ),
                              loadingMore: const TrackListSkeleton(
                                count: 2,
                                avatarCircle: true,
                                showActions: false,
                              ),
                              bottom: dockClearance(
                                widget.studio.current != null,
                              ),
                              row: (artist, _) => StudioRow(
                                key: ValueKey('artist-${artist.artistId}'),
                                leading: SocialImage(artist.avatar),
                                title: artist.name,
                                detail: '音乐人',
                                onTap: () => openSocial(
                                  context,
                                  ArtistPage(
                                    studio: widget.studio,
                                    credit: artist,
                                  ),
                                ),
                              ),
                            ),
                            _ when selected == 2 => SocialFeed<SocialUser>(
                              load: (offset, _) async => offset == 0
                                  ? people
                                  : api.findUsers(query, offset),
                              identity: (user) => user.id,
                              empty: '没有找到用户',
                              loading: const TrackListSkeleton(
                                count: 6,
                                avatarCircle: true,
                                showActions: false,
                              ),
                              loadingMore: const TrackListSkeleton(
                                count: 2,
                                avatarCircle: true,
                                showActions: false,
                              ),
                              bottom: dockClearance(
                                widget.studio.current != null,
                              ),
                              row: (user, _) => StudioRow(
                                key: ValueKey('person-${user.id}'),
                                leading: SocialImage(user.avatar),
                                title: user.name,
                                detail: user.signature,
                                onTap: () => openSocial(
                                  context,
                                  ProfilePage(
                                    studio: widget.studio,
                                    peer: user,
                                  ),
                                ),
                              ),
                            ),
                            _ => ListView.builder(
                              padding: EdgeInsets.fromLTRB(
                                side,
                                9,
                                side,
                                dockClearance(widget.studio.current != null),
                              ),
                              itemCount: records.length,
                              itemBuilder: (context, index) => TrackRow(
                                track: records[index],
                                onlineArt: true,
                                order: index,
                                studio: widget.studio,
                                playlist: records,
                              ),
                            ),
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class PlayerSheet extends StatefulWidget {
  const PlayerSheet({
    super.key,
    required this.studio,
    this.scene,
    this.handle,
    this.resize,
    this.idle = false,
    this.canFloat = false,
    this.resizing = false,
  });
  final StudioController studio;
  final WaterSceneLink? scene;
  final Widget? handle, resize;
  final bool idle, canFloat, resizing;
  @override
  State<PlayerSheet> createState() => _PlayerSheetState();
}

class _PlayerSheetState extends State<PlayerSheet> {
  int _mode = 0;
  int _beforeQueue = 0;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.studio,
    builder: (context, child) {
      final studio = widget.studio, track = studio.current;
      if (track == null) return const SizedBox.shrink();
      studio.ensureLikeCount(track);
      final liked = studio.liked(track);
      final likeCount = studio.likeCount(track);
      final likeLabel = likeCount != null && likeCount > 0
          ? formatLikeCount(likeCount)
          : null;
      return LayoutBuilder(
        builder: (context, box) {
          final touch =
              defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS;
          final mode = _mode;
          void showCover() => setState(() => _mode = 0);
          void toggleQueue() => setState(() {
            if (mode == 2) {
              _mode = _beforeQueue;
            } else {
              _beforeQueue = mode;
              _mode = 2;
            }
          });

          final source = context
              .dependOnInheritedWidgetOfExactType<_TransferScope>()
              ?.parts;
          Widget cover(double size, {double radius = 26}) => RecordArt(
            track,
            backend: studio.backend,
            placeholder: source?.preview(track.id),
            online: true,
            size: size,
            radius: radius,
          );
          final queue = Column(
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: QueueModeButton(studio),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: studio.queue.length,
                  itemBuilder: (context, index) => TrackRow(
                    track: studio.queue[index],
                    order: index,
                    studio: studio,
                    playlist: studio.queue,
                    onlineArt: true,
                  ),
                ),
              ),
            ],
          );
          final pane = softSwap(
            context,
            expand: true,
            child: KeyedSubtree(
              key: ValueKey((mode, mode == 1 ? track.id : null)),
              child: switch (mode) {
                1 => TrackLyrics(
                  studio: studio,
                  track: track,
                  onBackToCover: touch ? showCover : null,
                ),
                2 => queue,
                _ => GestureDetector(
                  key: const ValueKey('sheet-cover'),
                  behavior: HitTestBehavior.opaque,
                  onTap: touch ? () => setState(() => _mode = 1) : null,
                  child: Semantics(
                    button: touch,
                    label: touch ? '显示歌词' : null,
                    child: LayoutBuilder(
                      builder: (context, space) => Center(
                        child: CoverSwipe.forStudio(
                          studio,
                          child: _slot(
                            context,
                            'cover',
                            PlaybackScale(
                              playing: studio.playing,
                              child: cover(
                                math.min(
                                  space.maxHeight,
                                  math.min(320, space.maxWidth),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              },
            ),
          );
          final title = KeyedSubtree(
            key: ValueKey(track.id),
            child: _slot(
              context,
              'title',
              Text(
                studio.trial ? '试听 · ${track.title}' : track.title,
                style: type(22, weight: FontWeight.w700),
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.fade,
              ),
            ),
          );
          final artist = KeyedSubtree(
            key: ValueKey(track.id),
            child: _slot(
              context,
              'artist',
              ArtistByline(track, studio, flush: !touch, fadeOverflow: true),
            ),
          );
          final identity = softSwap(
            context,
            alignment: Alignment.centerLeft,
            child: Column(
              key: ValueKey(track.id),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title,
                KeyedSubtree(
                  key: const ValueKey('sheet-byline'),
                  child: artist,
                ),
              ],
            ),
          );
          final tools = Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              if (track.hasMv)
                RoundTool(
                  key: const ValueKey('player-mv'),
                  label: '观看 MV',
                  icon: CupertinoIcons.play_rectangle,
                  size: 40,
                  color: palette(context).accent,
                  onTap: () => openSongMv(context, studio, track),
                ),
              if (!track.isLocal)
                reveal(
                  context,
                  RoundTool(
                    key: const ValueKey('player-comments'),
                    label: '歌曲评论',
                    icon: CupertinoIcons.text_bubble,
                    size: 40,
                    color: palette(context).accent,
                    onTap: () => openSocial(
                      context,
                      SongCommentsPage(studio: studio, song: track),
                    ),
                  ),
                  axis: Axis.horizontal,
                ),
              _slot(
                context,
                'volume',
                VolumeButton(studio: studio, id: 'sheet', size: 40),
              ),
              _SheetLikeButton(
                key: const ValueKey('sheet-like'),
                liked: liked,
                countText: likeLabel,
                onTap: () => studio.toggleFavorite(track),
              ),
            ],
          );
          final metadata = Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 16, 0),
            child: Row(
              children: [
                Expanded(child: identity),
                const SizedBox(width: 8),
                tools,
              ],
            ),
          );
          final progress = PlayerProgress(
            key: ValueKey(track.id),
            studio: studio,
            transfer: true,
          );
          final transport = Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _slot(
                context,
                'previous',
                RoundTool(
                  label: '上一首',
                  icon: CupertinoIcons.backward_end_fill,
                  iconSize: 28,
                  onTap: studio.canSkip(-1) ? () => studio.skip(-1) : null,
                ),
              ),
              const SizedBox(width: 20),
              _slot(
                context,
                'play',
                RoundTool(
                  key: const ValueKey('sheet-play'),
                  label: studio.playing ? '暂停播放' : '继续播放',
                  icon: studio.playing
                      ? CupertinoIcons.pause_fill
                      : CupertinoIcons.play_fill,
                  fill: palette(context).ink,
                  color: palette(context).surface,
                  size: 54,
                  iconSize: 32,
                  onTap: studio.togglePlayback,
                ),
              ),
              const SizedBox(width: 20),
              _slot(
                context,
                'next',
                RoundTool(
                  label: '下一首',
                  icon: CupertinoIcons.forward_end_fill,
                  iconSize: 28,
                  onTap: studio.canSkip(1) ? () => studio.skip(1) : null,
                ),
              ),
            ],
          );
          final header = _SheetHeader(
            '正在播放',
            studio,
            widget.handle,
            widget.canFloat,
            widget.scene,
            showTranslate: (!touch || mode == 1) && studio.hasLyricTranslation,
            queue: !touch
                ? Builder(
                    builder: (button) => RoundTool(
                      key: const ValueKey('sheet-queue'),
                      label: '播放队列',
                      icon: CupertinoIcons.music_note_list,
                      onTap: () =>
                          openQueuePopover(button, anchorRect(button), studio),
                    ),
                  )
                : RoundTool(
                    key: const ValueKey('sheet-queue'),
                    label: mode == 2 ? '关闭队列' : '播放队列',
                    selected: mode == 2,
                    icon: CupertinoIcons.music_note_list,
                    color: mode == 2 ? palette(context).accent : null,
                    onTap: toggleQueue,
                  ),
          );
          final content = Column(
            children: [
              header,
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 7),
                  child: pane,
                ),
              ),
              metadata,
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: progress,
              ),
              transport,
              const SizedBox(height: 16),
            ],
          );
          final needed = MediaQuery.textScalerOf(context).scale(1) > 1.5
              ? 530.0
              : 430.0;
          final foreground = box.maxHeight >= needed
              ? content
              : SingleChildScrollView(
                  child: SizedBox(height: needed, child: content),
                );
          return LiquidSurface.opaque(
            key: const ValueKey('player-glass'),
            radius: 40,
            panel: true,
            child: Stack(
              children: [
                Positioned.fill(
                  child: AlbumBackdrop(
                    art: track.art,
                    panel: true,
                    playing: studio.playing,
                  ),
                ),
                Positioned.fill(
                  child: PlayerAmbience(
                    playing: studio.playing && !widget.resizing,
                  ),
                ),
                touch
                    ? foreground
                    : _DesktopPlayerSheet(
                        idle: widget.idle,
                        resizing: widget.resizing,
                        cover: _slot(
                          context,
                          'cover',
                          CoverSwipe.forStudio(
                            studio,
                            child: RecordSleeve(
                              key: ValueKey(track.id),
                              playing: studio.playing,
                              timeline: studio.timeline,
                              cover: cover(420, radius: 0),
                            ),
                          ),
                        ),
                        title: softSwap(
                          context,
                          alignment: Alignment.centerLeft,
                          child: title,
                        ),
                        artist: softSwap(
                          context,
                          alignment: Alignment.centerLeft,
                          child: artist,
                        ),
                        header: header,
                        tools: Align(
                          alignment: Alignment.centerRight,
                          child: tools,
                        ),
                        toolsWidth:
                            (track.isLocal
                                ? 90.0
                                : (track.hasMv ? 186.0 : 138.0)) +
                            (likeLabel == null
                                ? 0.0
                                : (likeLabel.length * 3.5 + 10.0).clamp(
                                    8.0,
                                    22.0,
                                  )),
                        score: TrackLyrics(
                          key: ValueKey(track.id),
                          studio: studio,
                          track: track,
                          centered: true,
                          density: box.maxWidth < 680
                              ? LyricDensity.compact
                              : LyricDensity.standard,
                        ),
                        progress: progress,
                        transport: transport,
                        resize: widget.resize,
                      ),
              ],
            ),
          );
        },
      );
    },
  );
}

class _SheetLikeButton extends StatelessWidget {
  const _SheetLikeButton({
    super.key,
    required this.liked,
    required this.onTap,
    this.countText,
  });

  final bool liked;
  final String? countText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final label = countText == null
        ? (liked ? '取消喜欢' : '喜欢这首歌')
        : '${liked ? '取消喜欢' : '喜欢这首歌'}，$countText';
    final width = countText == null
        ? 40.0
        : (36.0 + countText!.length * 3.5).clamp(44.0, 58.0);
    return SpringTap(
      label: label,
      selected: liked,
      radius: 20,
      onTap: onTap,
      child: SizedBox(
        width: width,
        height: 40,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Align(
              alignment: countText == null
                  ? Alignment.center
                  : const Alignment(-0.34, -0.22),
              child: softSwap(
                context,
                child: Icon(
                  liked ? CupertinoIcons.heart_fill : CupertinoIcons.heart,
                  key: ValueKey(liked),
                  size: 20,
                  color: colors.accent,
                ),
              ),
            ),
            if (countText != null)
              Positioned(
                right: 1,
                bottom: 2,
                child: IgnorePointer(
                  child: Text(
                    countText!,
                    key: const ValueKey('sheet-like-count'),
                    maxLines: 1,
                    softWrap: false,
                    style:
                        mono(
                          9.5,
                          color: liked ? colors.accent : colors.muted,
                        ).copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.0,
                          letterSpacing: -0.2,
                        ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class VolumeButton extends StatelessWidget {
  const VolumeButton({
    super.key,
    required this.studio,
    required this.id,
    this.size = 40,
  });
  final StudioController studio;
  final String id;
  final double size;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: studio.volume,
    builder: (button, level, _) => RoundTool(
      key: ValueKey('$id-volume'),
      label: '音量',
      size: size,
      iconSize: 18,
      icon: level == 0
          ? CupertinoIcons.speaker_slash_fill
          : level < .5
          ? CupertinoIcons.speaker_1_fill
          : CupertinoIcons.speaker_2_fill,
      onTap: () => glassPopover<void>(
        button,
        anchorRect(button),
        title: '音量',
        showTitle: false,
        width: 64,
        builder: (_) => PlayerProgress(
          studio: studio,
          volume: true,
          controlKey: '$id-volume-track',
        ),
      ),
    ),
  );
}

class PlayerProgress extends StatefulWidget {
  const PlayerProgress({
    super.key,
    required this.studio,
    this.volume = false,
    this.compact = false,
    this.slim = false,
    this.transfer = false,
    this.followSamples = false,
    this.controlKey,
  });
  final StudioController studio;
  final bool volume, compact, slim, transfer;
  final bool followSamples;
  final String? controlKey;
  @override
  State<PlayerProgress> createState() => _ProgressState();
}

class _ProgressState extends State<PlayerProgress>
    with TickerProviderStateMixin {
  late final thumb = AnimationController.unbounded(vsync: this),
      strain = AnimationController.unbounded(vsync: this);
  bool focus = false, scrubbing = false, hovered = false;
  void spring(AnimationController controller, double target, double bounce) {
    if (quiet(context)) {
      controller.value = target;
      return;
    }
    controller.animateWith(
      SpringSimulation(
        SpringDescription.withDurationAndBounce(
          duration: const Duration(milliseconds: 280),
          bounce: bounce,
        ),
        controller.value,
        target,
        controller.velocity,
        snapToEnd: true,
      ),
    );
  }

  void visibility() => spring(
    thumb,
    scrubbing
        ? 1
        : hovered || focus
        ? .62
        : 0,
    .18,
  );
  void contact(bool down) {
    if (scrubbing == down) return;
    setState(() => scrubbing = down);
    visibility();
    spring(strain, down && !quiet(context) ? .15 : 0, .15);
  }

  @override
  void dispose() {
    thumb.dispose();
    strain.dispose();
    super.dispose();
  }

  double? _drag;
  int _commit = 0;
  Future<void> _seek(double position) async {
    final serial = ++_commit;
    setState(() => _drag = position);
    if (widget.volume) {
      await widget.studio.setVolume(position / 100);
    } else {
      await widget.studio.seek(Duration(milliseconds: position.round()));
    }
    if (mounted && serial == _commit) setState(() => _drag = null);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.volume ? widget.studio.volume : widget.studio.timeline,
    builder: (context, child) {
      final value = widget.studio.timeline.value;
      final max = widget.volume
          ? 100.0
          : math.max(1, value.total.inMilliseconds).toDouble();
      final position =
          (_drag ??
                  (widget.volume
                      ? widget.studio.volume.value * 100
                      : value.position.inMilliseconds.toDouble()))
              .clamp(0.0, max);
      final step = widget.volume ? 5.0 : 5000.0;
      String label(double value) => widget.volume
          ? '${value.round()}%'
          : clockText(Duration(milliseconds: value.round()));
      final original = widget.studio.current?.duration ?? Duration.zero;
      final endLabel = widget.studio.trial
          ? '试听 ${clockText(value.total)}${original > value.total ? ' · 全曲 ${clockText(original)}' : ''}'
          : clockText(value.total);
      return Padding(
        padding: EdgeInsets.symmetric(
          horizontal: widget.volume || widget.compact ? 0 : 24,
          vertical: widget.compact ? 0 : 2,
        ),
        child: Column(
          children: [
            SizedBox(
              height: widget.volume
                  ? 154
                  : widget.slim
                  ? 14
                  : widget.compact
                  ? 22
                  : 44,
              width: double.infinity,
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final inset = widget.volume
                      ? 10.0
                      : widget.slim
                      ? 10.0
                      : widget.compact
                      ? 12.0
                      : 22.0;
                  final length = widget.volume
                      ? bounds.maxHeight
                      : bounds.maxWidth;
                  double at(Offset point) =>
                      (((widget.volume ? length - point.dy : point.dx) -
                                  inset) /
                              math.max(1, length - 2 * inset))
                          .clamp(0.0, 1.0) *
                      max;
                  final enabled = widget.volume || value.total > Duration.zero;
                  void start(DragStartDetails details) {
                    ++_commit;
                    contact(true);
                    setState(() => _drag = at(details.localPosition));
                  }

                  void update(DragUpdateDetails details) {
                    final next = at(details.localPosition);
                    spring(
                      strain,
                      quiet(context)
                          ? 0
                          : ((widget.volume
                                        ? -details.delta.dy
                                        : details.delta.dx) /
                                    15)
                                .clamp(-1, 1),
                      .12,
                    );
                    setState(() => _drag = next);
                    if (widget.volume) widget.studio.setVolume(next / 100);
                  }

                  void end(DragEndDetails details) {
                    contact(false);
                    _seek(_drag ?? position);
                  }

                  void cancel() {
                    contact(false);
                    setState(() => _drag = null);
                  }

                  return MouseRegion(
                    onEnter: enabled
                        ? (_) {
                            hovered = true;
                            visibility();
                          }
                        : null,
                    onExit: (_) {
                      hovered = false;
                      visibility();
                    },
                    cursor: enabled
                        ? SystemMouseCursors.click
                        : SystemMouseCursors.basic,
                    child: GestureDetector(
                      key: ValueKey(
                        widget.controlKey ??
                            (widget.volume ? 'volume-track' : 'playback-track'),
                      ),
                      behavior: HitTestBehavior.opaque,
                      excludeFromSemantics: true,
                      onTapDown: enabled ? (_) => contact(true) : null,
                      onTapCancel: enabled ? () => contact(false) : null,
                      onTapUp: enabled
                          ? (details) {
                              contact(false);
                              _seek(at(details.localPosition));
                            }
                          : null,
                      onHorizontalDragStart: enabled && !widget.volume
                          ? start
                          : null,
                      onHorizontalDragUpdate: enabled && !widget.volume
                          ? update
                          : null,
                      onHorizontalDragCancel: enabled && !widget.volume
                          ? cancel
                          : null,
                      onHorizontalDragEnd: enabled && !widget.volume
                          ? end
                          : null,
                      onVerticalDragStart: widget.volume ? start : null,
                      onVerticalDragUpdate: widget.volume ? update : null,
                      onVerticalDragCancel: widget.volume ? cancel : null,
                      onVerticalDragEnd: widget.volume ? end : null,
                      child: Semantics(
                        label: widget.volume ? '音量' : '播放进度',
                        slider: true,
                        increasedValue: enabled
                            ? label((position + step).clamp(0, max))
                            : null,
                        decreasedValue: enabled
                            ? label((position - step).clamp(0, max))
                            : null,
                        onIncrease: enabled
                            ? () => _seek((position + step).clamp(0, max))
                            : null,
                        onDecrease: enabled
                            ? () => _seek((position - step).clamp(0, max))
                            : null,
                        value: label(position),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(end: position),
                          duration: _drag != null || scrubbing || widget.followSamples
                              ? Duration.zero
                              : motionTime(context, 115),
                          curve: cleanEase,
                          builder: (context, displayed, _) => Focus(
                            onFocusChange: (value) {
                              setState(() => focus = value);
                              visibility();
                            },
                            onKeyEvent: (_, event) {
                              if (!enabled || event is KeyUpEvent) {
                                return KeyEventResult.ignored;
                              }
                              final delta =
                                  event.logicalKey ==
                                      (widget.volume
                                          ? LogicalKeyboardKey.arrowUp
                                          : LogicalKeyboardKey.arrowRight)
                                  ? step
                                  : event.logicalKey ==
                                        (widget.volume
                                            ? LogicalKeyboardKey.arrowDown
                                            : LogicalKeyboardKey.arrowLeft)
                                  ? -step
                                  : 0.0;
                              if (delta == 0) return KeyEventResult.ignored;
                              _seek((position + delta).clamp(0, max));
                              return KeyEventResult.handled;
                            },
                            child: Padding(
                              padding: widget.volume
                                  ? EdgeInsets.symmetric(vertical: inset)
                                  : EdgeInsets.symmetric(horizontal: inset),
                              child: RotatedBox(
                                quarterTurns: widget.volume ? 3 : 0,
                                child: AnimatedBuilder(
                                  animation: Listenable.merge([thumb, strain]),
                                  builder: (context, _) {
                                    final track = CustomPaint(
                                      key: widget.controlKey == 'mini-progress'
                                          ? const ValueKey('mini-rail')
                                          : null,
                                      painter: GlassTrackPaint(
                                        (displayed / max).clamp(0, 1),
                                        palette(context),
                                        thumb.value,
                                        strain.value,
                                        focus,
                                      ),
                                      size: const Size(double.infinity, 44),
                                    );
                                    return widget.transfer
                                        ? _slot(context, 'progress', track)
                                        : track;
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (!widget.volume && !widget.compact)
              FadeTransition(
                key: const ValueKey('progress-times'),
                opacity: widget.transfer
                    ? context
                              .dependOnInheritedWidgetOfExactType<
                                _TransferScope
                              >()
                              ?.flight
                              .drive(
                                CurveTween(
                                  curve: const Interval(
                                    .81,
                                    .98,
                                    curve: Curves.easeInOut,
                                  ),
                                ),
                              ) ??
                          kAlwaysCompleteAnimation
                    : kAlwaysCompleteAnimation,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      clockText(Duration(milliseconds: position.round())),
                      style: mono(11, color: palette(context).muted),
                    ),
                    Flexible(
                      child: Text(
                        endLabel,
                        textAlign: TextAlign.end,
                        style: mono(11, color: palette(context).muted),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );
}

class GlassTrackPaint extends CustomPainter {
  const GlassTrackPaint(
    this.fraction,
    this.colors,
    this.presence,
    this.strain,
    this.focused,
  );
  final double fraction, presence, strain;
  final StudioPalette colors;
  final bool focused;
  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2, end = size.width * fraction;
    final paint = Paint()
      ..strokeWidth = 2.6 + 3.2 * presence.clamp(0, 1.1)
      ..strokeCap = StrokeCap.round
      ..color = colors.ink.withValues(alpha: .16);
    canvas.drawLine(Offset(0, middle), Offset(size.width, middle), paint);
    canvas.drawLine(
      Offset(0, middle),
      Offset(end, middle),
      paint..color = colors.accent,
    );
    final center = Offset(end, middle);
    if (fraction > 0 && fraction < 1 && !colors.high) {
      canvas.drawCircle(center, 2.25, Paint()..color = colors.accent);
    }
    if (focused && presence <= .005) {
      canvas.drawCircle(center, 4, Paint()..color = colors.accent);
    }
    if (presence <= .005) return;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    final scale = presence.clamp(.01, 1.28), amount = strain.abs().clamp(0, 1);
    canvas.scale(scale * (1 + .35 * amount), scale * (1 - .22 * amount));
    canvas.translate(-center.dx + strain * 1.8, -center.dy);
    if (focused) {
      canvas.drawCircle(
        center,
        12,
        paint..color = colors.accent.withValues(alpha: .26),
      );
    }
    final lens = Rect.fromCircle(center: center, radius: 10);
    canvas.drawShadow(Path()..addOval(lens), const Color(0x550b1526), 3, true);
    canvas.save();
    canvas.clipPath(Path()..addOval(lens));
    canvas.drawLine(
      center.translate(-11, .6),
      center.translate(1.5, .6),
      paint
        ..strokeWidth = 7.5
        ..color = colors.accent.withValues(alpha: .8),
    );
    canvas.drawOval(
      lens,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            white.withValues(alpha: .92),
            white.withValues(alpha: .26),
            colors.surface.withValues(alpha: .12),
            white.withValues(alpha: .62),
          ],
          stops: const [0, .36, .63, 1],
        ).createShader(lens),
    );
    canvas.restore();
    canvas.drawOval(
      lens,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..color = colors.high ? colors.ink : white.withValues(alpha: .89),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(GlassTrackPaint oldDelegate) =>
      fraction != oldDelegate.fraction ||
      presence != oldDelegate.presence ||
      strain != oldDelegate.strain ||
      colors.dark != oldDelegate.colors.dark ||
      colors.high != oldDelegate.colors.high ||
      colors.accent != oldDelegate.colors.accent ||
      focused != oldDelegate.focused;
}

class TrackLyrics extends StatefulWidget {
  const TrackLyrics({
    super.key,
    required this.studio,
    required this.track,
    this.onBackToCover,
    this.density = LyricDensity.standard,
    this.centered = false,
    this.chromeVisible = true,
    this.classicTilt = false,
    this.classicGlow = true,
    this.classicMirror = false,
  });
  final StudioController studio;
  final StudioTrack track;
  final VoidCallback? onBackToCover;
  final LyricDensity density;
  final bool centered;
  final bool chromeVisible;
  final bool classicTilt;
  final bool classicGlow, classicMirror;
  @override
  State<TrackLyrics> createState() => _LyricsState();
}

class _LyricsState extends State<TrackLyrics> {
  late LyricRequestKey _key = widget.studio.lyricKeyFor(widget.track);
  late Future<List<LyricLine>> _lines = load();
  Future<List<LyricLine>> load({bool retry = false}) =>
      widget.studio.lyricsFor(widget.track, retry: retry).then(parseLyrics);

  @override
  void initState() {
    super.initState();
    widget.studio.addListener(_refreshLyrics);
  }

  void _refreshLyrics() {
    final key = widget.studio.lyricKeyFor(widget.track);
    if (key == _key) return;
    setState(() {
      _key = key;
      _lines = load();
    });
  }

  @override
  void didUpdateWidget(TrackLyrics oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.studio != oldWidget.studio) {
      oldWidget.studio.removeListener(_refreshLyrics);
      widget.studio.addListener(_refreshLyrics);
    }
    final key = widget.studio.lyricKeyFor(widget.track);
    if (key != _key || widget.studio != oldWidget.studio) {
      _key = key;
      _lines = load();
    }
  }

  @override
  void dispose() {
    widget.studio.removeListener(_refreshLyrics);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    key: const ValueKey('lyrics-pane'),
    behavior: HitTestBehavior.opaque,
    onTap: widget.onBackToCover,
    child: Semantics(
      label: widget.onBackToCover == null ? null : '显示封面',
      child: FutureBuilder(
        key: ValueKey(_key),
        future: _lines,
        builder: (context, result) {
          if (result.connectionState != ConnectionState.done) {
            return softSwap(
              context,
              expand: true,
              child: LyricsSkeleton(
                key: const ValueKey('lyrics-loading'),
                centered: widget.centered,
              ),
            );
          }
          if (result.hasError) {
            return softSwap(
              context,
              child: Center(
                key: const ValueKey('lyrics-error'),
                child: EmptyShelf(
                  icon: CupertinoIcons.text_quote,
                  text: '歌词读取失败',
                  action: '重试',
                  onTap: () {
                    setState(() {
                      _lines = load(retry: true);
                    });
                  },
                ),
              ),
            );
          }
          final lines = result.requireData;
          if (lines.isEmpty) {
            return softSwap(
              context,
              child: Center(
                key: const ValueKey('lyrics-empty'),
                child: Text(
                  '暂无歌词',
                  style: type(17, color: palette(context).muted),
                ),
              ),
            );
          }
          return softSwap(
            context,
            expand: true,
            child: LyricView(
              key: ValueKey(widget.track.id),
              lines: lines,
              studio: widget.studio,
              textHitOnly: widget.onBackToCover != null,
              density: widget.density,
              centered: widget.centered,
              chromeVisible: widget.chromeVisible,
              classicTilt: widget.classicTilt,
              classicGlow: widget.classicGlow,
              classicMirror: widget.classicMirror,
            ),
          );
        },
      ),
    ),
  );
}
