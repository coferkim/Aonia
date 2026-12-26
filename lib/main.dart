import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import 'studio/backend.dart';
import 'features/social.dart';
import 'studio/controller.dart';
import 'studio/system_playback.dart';
import 'studio/together.dart';
import 'studio/track.dart';
import 'ui/cloud_pages.dart';
import 'ui/appearance.dart';
import 'ui/appearance_page.dart';
import 'ui/refresh_rate.dart';
import 'ui/release_settings.dart';
import 'updates/releases.dart';
import 'ui/design.dart';
import 'ui/design_mode.dart';
import 'ui/download_widgets.dart';
import 'ui/feature_layout.dart';
import 'ui/frosted.dart';
import 'ui/glass_nav.dart';
import 'ui/workspace_geometry.dart';
import 'ui/playlist_tools.dart';
import 'ui/playlist_flight.dart';
import 'ui/room_destination.dart';
import 'ui/sidebar_chrome.dart';
import 'ui/listening_shelves_page.dart';
import 'ui/local_music_page.dart';
import 'ui/window_chrome.dart';
import 'ui/dynamic_island.dart';
import 'ui/floating_player.dart';
import 'ui/playback_shortcuts.dart';
import 'ui/record_widgets.dart';
import 'ui/sheets.dart';
import 'ui/social_messages.dart';
import 'ui/social_profile.dart';
import 'ui/social_widgets.dart' show socialError;
import 'ui/water_scene.dart';

void main([List<String> arguments = const []]) {
  if (Platform.isLinux && arguments.firstOrNull == '--aonia-dynamic-island') {
    dynamicIslandMain();
    return;
  }
  AoniaWidgetsBinding.ensureInitialized();
  StudioController.lyricPulseInterval = () =>
      DisplayRefresh.instance.syncInterval;
  if (Platform.isAndroid) {
    // Leave room for the decoder even after browsing cover-heavy pages.
    PaintingBinding.instance.imageCache
      ..maximumSizeBytes = 40 * 1024 * 1024
      ..maximumSize = 160;
    androidPlayback().ignore();
  } else {
    PaintingBinding.instance.imageCache
      ..maximumSizeBytes = 80 * 1024 * 1024
      ..maximumSize = 240;
  }
  runApp(const AoniaApp());
  // Apply the Orbit resource-cache limit after startup. Android also needs
  // the generated plugin registrant and JNI libraries in every release APK.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    SystemChannels.skia
        .invokeMethod<void>('Skia.setResourceCacheMaxBytes', 96 * 1024 * 1024)
        .ignore();
  });
}

@pragma('vm:entry-point')
void floatingMain() {
  AoniaWidgetsBinding.ensureInitialized();
  StudioController.lyricPulseInterval = () =>
      DisplayRefresh.instance.syncInterval;
  runApp(const FloatingPlayerApp());
}

@pragma('vm:entry-point')
void dynamicIslandMain() {
  AoniaWidgetsBinding.ensureInitialized();
  StudioController.lyricPulseInterval = () =>
      DisplayRefresh.instance.syncInterval;
  runApp(const DynamicIslandApp());
}

class AoniaApp extends StatefulWidget {
  const AoniaApp({super.key, this.connect = openStudio, this.updates});
  final ReleaseUpdates? updates;
  final Future<StudioBackend> Function() connect;
  @override
  State<AoniaApp> createState() => _AoniaAppState();
}

class _AoniaAppState extends State<AoniaApp> with WidgetsBindingObserver {
  final appearance = Appearance();
  late final releases = widget.updates ?? ReleaseUpdates();
  final navigator = GlobalKey<NavigatorState>();
  final room = GlobalKey<_ListeningRoomState>();
  final scrim = WindowScrim();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(DisplayRefresh.instance.refreshCapabilities());
    unawaited(appearance.restore());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(DisplayRefresh.instance.refreshCapabilities());
    });
    if (designPreview) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final upgraded = await releases.recordLaunch();
      if (!mounted) return;
      if (upgraded) {
        // Show bundled notes even offline. Still refresh the settings page
        // without stacking a second update dialog on this launch.
        unawaited(releases.check());
        final context = navigator.currentState?.overlay?.context;
        if (context != null && context.mounted) {
          await showReleaseNotes(context, releases);
        }
        return;
      }
      if (await releases.check() != UpdateStatus.available ||
          !mounted ||
          releases.muted ||
          releases.manualRequested) {
        return;
      }
      final context = navigator.currentState?.overlay?.context;
      if (context != null && context.mounted) {
        await showReleaseNotice(context, releases);
      }
    });
  }

  @override
  void didChangeMetrics() {
    unawaited(DisplayRefresh.instance.refreshCapabilities());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      room.currentState?._onAppResumed();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    scrim.dispose();
    appearance.dispose();
    if (widget.updates == null) releases.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ReleaseScope(
    model: releases,
    child: AppearanceScope(
      appearance: appearance,
      child: ListenableBuilder(
        listenable: appearance,
        builder: (_, _) => CupertinoApp(
          navigatorKey: navigator,
          navigatorObservers: [scrim],
          title: designPreview ? 'Aonia · 视觉预览' : 'Aonia',
          scrollBehavior: const StudioScrollBehavior(),
          debugShowCheckedModeBanner: false,
          localizationsDelegates: GlobalCupertinoLocalizations.delegates,
          supportedLocales: const [Locale('zh'), Locale('en')],
          theme: CupertinoThemeData(
            brightness: appearance.brightness,
            primaryColor: CupertinoDynamicColor.withBrightness(
              color: appearance.accent(false),
              darkColor: appearance.accent(true),
            ),
            textTheme: CupertinoTextThemeData(
              textStyle: type(
                16,
                color: CupertinoColors.label,
              ).copyWith(fontFamily: appearance.fontFamily ?? systemFace),
            ),
          ),
          builder: (context, child) => ThemeTypography(
            appearance,
            child: DefaultTextStyle(
              style: type(
                16,
                color: palette(context).ink,
              ).copyWith(fontFamily: appearance.fontFamily ?? systemFace),
              child: WindowChrome(
                scrim: scrim,
                child: PlaybackShortcuts(
                  toggle: () => room.currentState?._togglePlayback() ?? false,
                  child: child!,
                ),
              ),
            ),
          ),
          home: _ListeningRoom(
            key: room,
            navigator: navigator,
            connect: widget.connect,
            releases: releases,
          ),
        ),
      ),
    ),
  );
}

class _ListeningRoom extends StatefulWidget {
  const _ListeningRoom({
    super.key,
    required this.navigator,
    required this.connect,
    required this.releases,
  });
  final GlobalKey<NavigatorState> navigator;
  final ReleaseUpdates releases;
  final Future<StudioBackend> Function() connect;
  @override
  State<_ListeningRoom> createState() => _ListeningRoomState();
}

class _ListeningRoomState extends State<_ListeningRoom>
    with WidgetsBindingObserver {
  final _scene = WaterSceneLink();
  static const _workspace = MethodChannel('aonia/workspace');

  Future<void> _workspaceAction(MethodCall call) async {
    if (call.method != 'search' ||
        !mounted ||
        _studio?.ready != true ||
        _studio?.loadError != null ||
        _failed ||
        ModalRoute.isCurrentOf(context) != true) {
      return;
    }
    _select(RoomDestination.search, focusSearch: true);
  }

  StudioController? _studio;
  SystemPlayback? _system;
  WindowsTransport? _windows;
  bool _shared = false;
  SocialPlaylist? _collection;
  bool _librarySelection = false;
  bool _failed = false;
  RoomDestination _page = RoomDestination.recommend;
  bool _showFriends = false;
  int _searchRequest = 0;
  int _recommendReveal = 0;
  bool _focusSearch = false;
  int _notice = 0, _accountRevision = 0;
  Timer? _timer;
  String? _message;
  Appearance? _look;
  String _spatialSignature = '';
  String? _coverArtKey;
  int _coverArtRequest = 0;
  final Set<String> _promptedInvites = {};
  bool _showingInviteDialog = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (Platform.isWindows) _workspace.setMethodCallHandler(_workspaceAction);
    widget.releases.beforeInstall = () async {
      final studio = _studio;
      if (studio == null) return;
      if (Platform.isWindows) FloatingBridge.release(studio);
      await studio.flush();
    };
    _start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = AppearanceScope.of(context);
    if (identical(next, _look)) return;
    _look?.removeListener(_syncSpatial);
    _look = next;
    DynamicIslandBridge.instance.appearance = next;
    _look?.addListener(_syncSpatial);
    _syncSpatial();
    _syncTrackCover();
  }

  void _syncTrackCover() {
    final look = _look;
    if (look == null) return;
    final studio = _studio;
    final track = studio?.current;
    if (studio == null || track == null) {
      if (_coverArtKey != null) {
        _coverArtKey = null;
        _coverArtRequest++;
        look.setTrackCoverBackground(null, null);
      }
      return;
    }
    final key = '${track.id}|${track.art ?? ''}|${track.hasLocalCover}';
    if (_coverArtKey == key) return;
    _coverArtKey = key;
    final request = ++_coverArtRequest;
    final thumb = cloudImageCandidates(
      cloudThumbnail(track.art, 1080),
    ).firstOrNull;
    final fallback = thumb == null
        ? null
        : NetworkImage(thumb, headers: cloudImageHeaders);
    if (!track.isLocal) {
      look.setTrackCoverBackground(key, fallback);
      return;
    }
    unawaited(
      studio.backend
          .artwork(track, online: true)
          .then((uri) {
            if (!mounted || request != _coverArtRequest) return;
            final ImageProvider? resolved = uri != null && uri.scheme == 'file'
                ? FileImage(File.fromUri(uri))
                : fallback;
            _look?.setTrackCoverBackground(key, resolved);
          })
          .catchError((Object _) {
            if (!mounted || request != _coverArtRequest) return;
            _look?.setTrackCoverBackground(key, fallback);
          }),
    );
  }

  void _syncSpatial() {
    final studio = _studio, look = _look;
    if (studio == null || look == null) return;
    studio.setSpatial(look.spatial);
    final signature = look.spatial
        ? look.spatialPlaylists.entries
              .map((entry) => '${entry.key}:${entry.value}')
              .join('|')
        : '';
    if (signature == _spatialSignature) return;
    _spatialSignature = signature;
    unawaited(studio.syncSpatialPlaylists(look.spatialPlaylists));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(_studio?.flush());
  }

  bool _togglePlayback() {
    final studio = _studio;
    if (studio == null || studio.current == null) return false;
    unawaited(studio.togglePlayback());
    return true;
  }

  Future<void> _start() async {
    if (_failed) setState(() => _failed = false);
    try {
      if (widget.connect == openStudio && Platform.isAndroid) {
        final studio = await androidPlayback();
        if (!mounted) return;
        _shared = true;
        _studio = studio;
        studio.addListener(_changed);
        studio.together.addListener(_onTogetherChanged);
        _changed();
        _onTogetherChanged();
        return;
      }
      final backend = await widget.connect();
      if (!mounted) {
        await backend.close();
        return;
      }
      final studio = _studio = StudioController(backend);
      DynamicIslandBridge.instance.studio = studio;
      if (widget.connect == openStudio && Platform.isWindows) {
        _system = SystemPlayback(studio, _windows = WindowsTransport(studio));
      }
      studio.addListener(_changed);
      studio.together.addListener(_onTogetherChanged);
      await studio.initialize();
      _syncSpatial();
      _syncTrackCover();
      _onTogetherChanged();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _changed() {
    if (!mounted) return;
    final studio = _studio!;
    if (_accountRevision != studio.accountRevision) {
      _accountRevision = studio.accountRevision;
      _collection = null;
      _librarySelection = false;
      _showFriends = false;
      _promptedInvites.clear();
    }
    if (_notice != studio.noticeNumber) {
      _notice = studio.noticeNumber;
      _message = studio.notice;
      _timer?.cancel();
      _timer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _message = null);
      });
    }
    _syncTrackCover();
    setState(() {});
  }

  void _onTogetherChanged() {
    if (!mounted) return;
    final studio = _studio;
    if (studio == null) return;
    final together = studio.together;
    final pending = together.incomingInvite;
    if (pending == null || together.room != null) return;
    final roomId = pending.invite.roomId;
    if (_showingInviteDialog || !_promptedInvites.add(roomId)) return;
    _showingInviteDialog = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_showTogetherInviteDialog(studio, pending));
    });
  }

  Future<void> _showTogetherInviteDialog(
    StudioController studio,
    TogetherIncomingInvite pending,
  ) async {
    try {
      if (!mounted) return;
      final together = studio.together;
      if (together.room != null || !pending.sameAs(together.incomingInvite)) {
        return;
      }
      final dialogContext = widget.navigator.currentState?.overlay?.context;
      if (dialogContext == null || !dialogContext.mounted) {
        _promptedInvites.remove(pending.invite.roomId);
        return;
      }
      final accepted = await confirmFeature(
        dialogContext,
        '加入一起听',
        title: '收到一起听邀请',
        detail: '${pending.sender.name} 邀请你一起听歌，加入后将同步播放进度与队列。',
        cancel: '暂不加入',
        submit: '加入一起听',
        dialogKey: const ValueKey('together-invite-dialog'),
      );
      if (!mounted) return;
      if (accepted) {
        try {
          await together.acceptIncomingInvite(pending);
          if (mounted) {
            studio.notifyUser('已加入 ${pending.sender.name} 的一起听房间');
          }
        } catch (error) {
          if (mounted) studio.notifyUser(socialError(error));
        }
      } else if (pending.sameAs(together.incomingInvite)) {
        together.dismissIncomingInvite(pending.invite.roomId);
      }
    } finally {
      _showingInviteDialog = false;
      if (mounted) _onTogetherChanged();
    }
  }

  void _onAppResumed() {
    final studio = _studio;
    if (studio != null && studio.together.enabled) {
      unawaited(studio.together.reconnectIfEnabled());
    }
  }

  void _push(Widget page) =>
      Navigator.of(context).push(featureRoute(context, page));

  void _select(RoomDestination page, {bool focusSearch = false}) =>
      setState(() {
        if (_page != page || _collection != null) _showFriends = false;
        _page = page;
        _focusSearch = focusSearch;
        if (focusSearch) _searchRequest++;
        if (page == RoomDestination.recommend) _recommendReveal++;
        _collection = null;
        _librarySelection = false;
      });

  void _openList(SocialPlaylist list, {bool fromLibrary = false}) =>
      setState(() {
        _collection = list;
        _librarySelection = fromLibrary;
      });

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (Platform.isWindows) _workspace.setMethodCallHandler(null);
    widget.releases.beforeInstall = null;
    if (_studio case final StudioController studio) {
      FloatingBridge.release(studio);
    }
    DynamicIslandBridge.instance
      ..close()
      ..studio = null
      ..appearance = null;
    _timer?.cancel();
    _look?.removeListener(_syncSpatial);
    _studio?.together.removeListener(_onTogetherChanged);
    _studio?.removeListener(_changed);
    _system?.dispose();
    _windows?.dispose();
    if (!_shared) _studio?.dispose();
    _scene.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final studio = _studio, colors = palette(context);
    final ready =
        studio != null && studio.ready && studio.loadError == null && !_failed;
    final overlay = colors.dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(
        statusBarColor: clear,
        systemNavigationBarColor: colors.paper,
      ),
      child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          if (ready)
            const SingleActivator(
              LogicalKeyboardKey.f3,
              includeRepeats: false,
            ): () =>
                _select(RoomDestination.search, focusSearch: true),
          if (ready)
            const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
                _select(RoomDestination.search, focusSearch: true),
          if (ready)
            const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
                _select(RoomDestination.search, focusSearch: true),
        },
        child: Focus(
          autofocus: true,
          skipTraversal: true,
          child: GlassPage(
            color: colors.paper,
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints.expand(),
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final side = pageInset(box.maxWidth);
                      final size = box.biggest,
                          desktop = desktopWorkspace(size);
                      return TweenAnimationBuilder<double>(
                        tween: Tween(end: desktop ? 1 : 0),
                        duration: motionTime(context, 320),
                        curve: cleanEase,
                        builder: (context, morph, _) {
                          final railWidth = sidebarWidth(size.width);
                          final railHeight = (size.height * .36).clamp(
                            188.0,
                            40.0 * RoomDestination.desktop.length + 22.0,
                          );
                          final brandInCaption = BrandInCaption.of(context);
                          final brandSpace = brandInCaption ? 0.0 : 44.0;
                          final railTop = 73.0 + brandSpace;
                          final desktopItems = morph >= .5;
                          final destinations = desktopItems
                              ? RoomDestination.desktop
                              : RoomDestination.mobile;
                          final navIndex = destinations.indexOf(_page);
                          final contentLeft =
                              math.min(
                                railWidth + 20,
                                math.max(0.0, size.width - 322),
                              ) *
                              morph;
                          final gutter = pageGutter(size.width - contentLeft);
                          final mobileNavWidth = math.max(
                            0.0,
                            math.min(size.width - 32, 728.0),
                          );
                          final mobilePlayerWidth = math.max(
                            0.0,
                            mobileNavWidth - 58.0,
                          );
                          final navRect = Rect.lerp(
                            Rect.fromCenter(
                              center: Offset(size.width / 2, size.height - 48),
                              width: mobileNavWidth,
                              height: 88,
                            ),
                            Rect.fromLTWH(
                              20,
                              railTop,
                              railWidth - 16,
                              railHeight,
                            ),
                            morph,
                          )!;
                          return PlaylistWorkspace(
                            selection: _collection,
                            children: [
                              Positioned.fill(
                                key: const ValueKey('workspace-content'),
                                child: WaterScene(
                                  link: _scene,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      if (AppearanceScope.of(
                                                context,
                                              )?.activeAppBackground
                                          case final wallpaper?
                                          when !colors.high)
                                        Positioned.fill(
                                          child: RepaintBoundary(
                                            child: AppWallpaperBackdrop(
                                              image: wallpaper,
                                              blur:
                                                  AppearanceScope.of(
                                                    context,
                                                  )?.appBackgroundBlur ??
                                                  0.0,
                                              colors: colors,
                                              captionOffset: brandInCaption
                                                  ? windowCaptionHeight
                                                  : 0.0,
                                            ),
                                          ),
                                        )
                                      else
                                        Positioned.fill(
                                          child: AnimatedContainer(
                                            duration: motionTime(context, 260),
                                            decoration: BoxDecoration(
                                              gradient: colors.background,
                                            ),
                                          ),
                                        ),
                                      Padding(
                                        padding: EdgeInsets.only(
                                          left: contentLeft,
                                        ),
                                          child: PageBody(
                                            key: const ValueKey(
                                              'workspace-pane',
                                            ),
                                            child: Column(
                                              children: [
                                                _WorkspaceToolbar(
                                                  inset: side,
                                                  page: _page,
                                                  desktop: desktopItems,
                                                  brandInCaption:
                                                      brandInCaption,
                                                  playlist: _collection != null,
                                                  back: () => _select(_page),
                                                  inbox: ready
                                                      ? () => _select(
                                                          RoomDestination.inbox,
                                                        )
                                                      : null,
                                                  search: ready
                                                      ? () => _select(
                                                          RoomDestination
                                                              .search,
                                                          focusSearch: true,
                                                        )
                                                      : null,
                                                  settings: () => _push(
                                                    AppearancePage(
                                                      studio: studio,
                                                    ),
                                                  ),
                                                ),
                                                Expanded(
                                                  child: softSwap(
                                                    context,
                                                    expand: true,
                                                    page: true,
                                                    child: !ready
                                                        ? (_failed ||
                                                                  studio?.loadError !=
                                                                      null
                                                              ? Center(
                                                                  key:
                                                                      const ValueKey(
                                                                        true,
                                                                      ),
                                                                  child: EmptyShelf(
                                                                    icon: CupertinoIcons
                                                                        .music_albums,
                                                                    text:
                                                                        studio
                                                                            ?.loadError ??
                                                                        '播放器暂不可用',
                                                                    action:
                                                                        '重试',
                                                                    onTap:
                                                                        studio
                                                                            ?.initialize ??
                                                                        _start,
                                                                  ),
                                                                )
                                                              : const WorkspaceSkeleton(
                                                                  key: ValueKey(
                                                                    false,
                                                                  ),
                                                                ))
                                                        : _collection != null
                                                        ? SocialPlaylistPage(
                                                            key: ValueKey(
                                                              _collection!.id,
                                                            ),
                                                            studio: studio,
                                                            playlist:
                                                                _collection!,
                                                            showHeading:
                                                                !desktopItems,
                                                            onBack: () =>
                                                                _select(_page),
                                                          )
                                                        : switch (_page) {
                                                            RoomDestination.recommend => RecommendationPage(
                                                              key: ValueKey(
                                                                studio
                                                                    .accountRevision,
                                                              ),
                                                              studio: studio,
                                                              revealSignal:
                                                                  _recommendReveal,
                                                              onOpenFm: desktop
                                                                  ? () => _select(
                                                                      RoomDestination
                                                                          .fm,
                                                                    )
                                                                  : () => _push(
                                                                      FeatureFrame(
                                                                        name: '个人心动',
                                                                        player:
                                                                            studio,
                                                                        child: ListeningShelvesPage(
                                                                          destination:
                                                                              RoomDestination.fm,
                                                                          studio:
                                                                              studio,
                                                                          onPlaylist:
                                                                              _openList,
                                                                          showHeading:
                                                                              false,
                                                                        ),
                                                                      ),
                                                                    ),
                                                              showHeading:
                                                                  !desktopItems,
                                                            ),
                                                            RoomDestination
                                                                .local =>
                                                              LocalMusicPage(
                                                                key: ValueKey(
                                                                  'local-${studio.accountRevision}',
                                                                ),
                                                                studio: studio,
                                                                embedded: true,
                                                                showHeading:
                                                                    !desktopItems,
                                                              ),
                                                            RoomDestination
                                                                .search =>
                                                              SearchPage(
                                                                studio: studio,
                                                                showHeading:
                                                                    !desktopItems,
                                                                openSignal:
                                                                    _focusSearch
                                                                    ? _searchRequest
                                                                    : 0,
                                                              ),
                                                            RoomDestination
                                                                .inbox =>
                                                              MessagesPage(
                                                                showFriends:
                                                                    _showFriends,
                                                                onShowFriendsChanged:
                                                                    (
                                                                      value,
                                                                    ) => setState(
                                                                      () => _showFriends =
                                                                          value,
                                                                    ),
                                                                showHeading:
                                                                    !desktopItems,
                                                                key: ValueKey(
                                                                  studio
                                                                      .accountRevision,
                                                                ),
                                                                studio: studio,
                                                              ),
                                                            RoomDestination
                                                                .profile =>
                                                              ProfilePage(
                                                                key: ValueKey(
                                                                  studio
                                                                      .accountRevision,
                                                                ),
                                                                studio: studio,
                                                                embedded: true,
                                                                showHeading:
                                                                    !desktopItems,
                                                              ),
                                                            _ => ListeningShelvesPage(
                                                              key: ValueKey((
                                                                _page,
                                                                studio
                                                                    .accountRevision,
                                                              )),
                                                              destination:
                                                                  _page,
                                                              showHeading:
                                                                  !desktopItems,
                                                              studio: studio,
                                                              onPlaylist:
                                                                  _openList,
                                                            ),
                                                          },
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              if (ready && morph > 0) ...[
                                Positioned(
                                  top: 10 + brandSpace,
                                  bottom: 12,
                                  left: 12 - (1 - morph) * railWidth,
                                  width: railWidth,
                                  child: IgnorePointer(
                                    child: Opacity(
                                      opacity: morph,
                                      child: SidebarPlate(scene: _scene),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 17 + brandSpace,
                                  height: 50,
                                  left: 20 - (1 - morph) * railWidth,
                                  width: railWidth - 16,
                                  child: IgnorePointer(
                                    ignoring: morph < .94,
                                    child: Opacity(
                                      opacity: morph,
                                      child: SidebarAccount(
                                        studio: studio,
                                        selected:
                                            _collection == null &&
                                            _page == RoomDestination.profile,
                                        onProfile: () =>
                                            _select(RoomDestination.profile),
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  key: const ValueKey('workspace-library'),
                                  left: 20 - (1 - morph) * railWidth,
                                  width: railWidth - 16,
                                  top: math.min(
                                    railTop + railHeight + 13,
                                    size.height - 12,
                                  ),
                                  bottom: 12,
                                  child: IgnorePointer(
                                    ignoring: morph < .94,
                                    child: Opacity(
                                      opacity: morph,
                                      child: PlaylistSidebar(
                                        studio: studio,
                                        scene: _scene,
                                        active: _librarySelection
                                            ? _collection?.id
                                            : null,
                                        onOpen: (list) =>
                                            _openList(list, fromLibrary: true),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                              Positioned(
                                key: const ValueKey('workspace-miniplayer'),
                                bottom: 76 - 62 * morph,
                                left: 16 + (contentLeft + gutter) * morph,
                                right: 16 + gutter * morph,
                                child: softSwap(
                                  context,
                                  child: !ready
                                      ? const SizedBox.shrink()
                                      : Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            DownloadProgressBanner(
                                              studio: studio,
                                            ),
                                            reveal(
                                              context,
                                              _message == null
                                                  ? null
                                                  : Padding(
                                                      key: ValueKey(_message),
                                                      padding:
                                                          const EdgeInsets.only(
                                                            bottom: 8,
                                                          ),
                                                      child: IgnorePointer(
                                                        child: Semantics(
                                                          liveRegion: true,
                                                          child: FrostedSurface(
                                                            child: Padding(
                                                              padding:
                                                                  const EdgeInsets.symmetric(
                                                                    horizontal:
                                                                        18,
                                                                    vertical: 8,
                                                                  ),
                                                              child: Text(
                                                                _message!,
                                                                style: type(14),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                            ),
                                            softSwap(
                                              context,
                                              child: studio.current == null
                                                  ? const SizedBox.shrink()
                                                  : Padding(
                                                      padding:
                                                          EdgeInsets.only(
                                                            bottom: 8 * morph,
                                                          ),
                                                      child: SizedBox(
                                                        width:
                                                            mobilePlayerWidth *
                                                                (1 - morph) +
                                                            (box.maxWidth -
                                                                    contentLeft -
                                                                    2 * gutter -
                                                                    32) *
                                                                morph,
                                                        child: MiniPlayer(
                                                          studio: studio,
                                                          scene: _scene,
                                                          attachedBottom:
                                                              !desktopItems,
                                                        ),
                                                      ),
                                                    ),
                                            ),
                                          ],
                                        ),
                                ),
                              ),
                              if (!brandInCaption && desktopItems)
                                const Positioned(
                                  left: 18,
                                  top: 14,
                                  child: IgnorePointer(
                                    child: WindowBrand(compact: true),
                                  ),
                                ),
                              if (ready)
                                Positioned.fromRect(
                                  key: const ValueKey('workspace-nav'),
                                  rect: navRect,
                                  child: GlassNav(
                                    index: math.max(navIndex, 0),
                                    desktopItems: desktopItems,
                                    showSelection:
                                        navIndex >= 0 &&
                                        (!desktopItems || !_librarySelection),
                                    onSelect: (slot) =>
                                        _select(destinations[slot]),
                                    onReselect: () => _select(
                                      destinations[math.max(navIndex, 0)],
                                    ),
                                    scene: _scene,
                                    side: morph,
                                  ),
                                ),
                            ],
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WorkspaceToolbar extends StatelessWidget {
  const _WorkspaceToolbar({
    required this.inset,
    required this.page,
    required this.desktop,
    required this.brandInCaption,
    required this.playlist,
    required this.back,
    required this.inbox,
    required this.search,
    required this.settings,
  });

  final double inset;
  final RoomDestination page;
  final bool desktop, brandInCaption, playlist;
  final VoidCallback back, settings;
  final VoidCallback? inbox, search;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final title = playlist
        ? '歌单'
        : switch (page) {
            RoomDestination.inbox => '消息',
            RoomDestination.profile => '我的主页',
            _ => page.label,
          };
    return Padding(
      padding: EdgeInsets.fromLTRB(
        inset,
        desktop ? 13 : 7,
        inset,
        desktop ? 10 : 4,
      ),
      child: Row(
        children: [
          if (desktop && playlist)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: RoundTool(
                key: const ValueKey('workspace-playlist-back'),
                label: '返回',
                icon: CupertinoIcons.chevron_back,
                color: colors.lyricInk,
                fill: colors.accentWash,
                onTap: back,
              ),
            ),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: desktop
                  ? softSwap(
                      context,
                      alignment: Alignment.centerLeft,
                      child: Semantics(
                        key: ValueKey(playlist ? 'playlist-title' : page.name),
                        header: true,
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type(28, weight: FontWeight.w700),
                        ),
                      ),
                    )
                  : brandInCaption
                  ? const SizedBox.shrink()
                  : const FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: WindowBrand(),
                    ),
            ),
          ),
          if (Platform.isMacOS || Platform.isLinux) ...[
            const IslandButton(),
            const SizedBox(width: 8),
          ],
          if (desktop) ...[
            RoundTool(
              key: const ValueKey('desktop-inbox'),
              label: '私信与朋友圈',
              icon: CupertinoIcons.bubble_left_bubble_right,
              color: colors.lyricInk,
              fill: page == RoomDestination.inbox
                  ? colors.accentWash
                  : colors.navWash,
              onTap: inbox,
            ),
            const SizedBox(width: 8),
          ],
          RoundTool(
            key: const ValueKey('app-settings'),
            label: '设置',
            icon: CupertinoIcons.slider_horizontal_3,
            color: colors.lyricInk,
            fill: colors.navWash,
            onTap: settings,
          ),
          const SizedBox(width: 8),
          if (desktop &&
              MediaQuery.sizeOf(context).width >= 960 &&
              MediaQuery.textScalerOf(context).scale(14) <= 20 &&
              page != RoomDestination.search)
            _SearchEntry(onTap: search)
          else
            RoundTool(
              key: const ValueKey('search'),
              label: '搜索',
              icon: CupertinoIcons.search,
              fill: page == RoomDestination.search
                  ? colors.accentWash
                  : colors.navWash,
              color: colors.lyricInk,
              onTap: search,
            ),
        ],
      ),
    );
  }
}

class _SearchEntry extends StatelessWidget {
  const _SearchEntry({required this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    final shortcut = Platform.isMacOS ? '⌘ K' : 'F3';
    return SpringTap(
      key: const ValueKey('search'),
      label: '搜索歌曲、歌手或用户，$shortcut',
      hint: false,
      onTap: onTap,
      child: Container(
        height: 39,
        width: (MediaQuery.sizeOf(context).width * .22).clamp(208, 284),
        padding: const EdgeInsets.only(left: 14, right: 9),
        decoration: BoxDecoration(
          color: colors.surface.withValues(alpha: .82),
          borderRadius: BorderRadius.circular(21),
          border: Border.all(color: colors.high ? colors.line : colors.rule),
        ),
        child: Row(
          children: [
            Icon(CupertinoIcons.search, size: 17, color: colors.lyricInk),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                '歌曲、歌手或用户',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: type(13, color: colors.muted),
              ),
            ),
            const SizedBox(width: 6),
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.fill.withValues(alpha: .72),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                child: Text(shortcut, style: mono(11, color: colors.muted)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
