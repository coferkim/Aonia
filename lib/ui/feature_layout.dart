import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import 'design.dart';
import 'download_widgets.dart';
import 'frosted.dart';
import 'water_scene.dart';
import '../studio/controller.dart';
import 'record_widgets.dart' show MiniPlayer;
import 'workspace_geometry.dart' show desktopWorkspace;

Route<void> featureRoute(BuildContext context, Widget view) => quiet(context)
    ? PageRouteBuilder<void>(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, animation, secondary) => RouteScene(child: view),
      )
    : CupertinoPageRoute<void>(builder: (_) => RouteScene(child: view));

class FeatureFrame extends StatefulWidget {
  const FeatureFrame({
    super.key,
    required this.name,
    required this.child,
    this.trailing,
    this.onBack,
    this.showHeading = true,
    this.player,
    this.dockedPlayer = false,
    this.maxWidth,
  });
  final String name;
  final Widget child;
  final Widget? trailing;
  final StudioController? player;
  final bool dockedPlayer;
  final double? maxWidth;
  final VoidCallback? onBack;
  final bool showHeading;
  @override
  State<FeatureFrame> createState() => _FeatureFrameState();
}

class _FeatureFrameState extends State<FeatureFrame> {
  WaterSceneLink? _scene;

  WaterSceneLink _ensureScene() => _scene ??= WaterSceneLink();

  @override
  void dispose() {
    _scene?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.hasBoundedWidth ? constraints.maxWidth : 860.0;
      // An embedded page already shares the workspace's page gutters.
      final body = widget.onBack != null
          ? width
          : pageBodyWidth(width, readingWidth: 860);
      return _buildPage(context, widget.maxWidth ?? body);
    },
  );

  Widget _buildPage(BuildContext context, double width) {
    final colors = palette(context);
    final controller = widget.player;
    // GlassPage applies the keyboard inset and consumes it for its children.
    final keyboardOpen =
        controller != null && MediaQuery.viewInsetsOf(context).bottom > 0;
    final page = GlassPage(
      color: colors.paper,
      embedded: widget.onBack != null,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width),
            child: Column(
              children: [
                if (widget.showHeading)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Row(
                      children: [
                        RoundTool(
                          label: '返回',
                          icon: CupertinoIcons.chevron_back,
                          fill: colors.navWash,
                          color: colors.lyricInk,
                          onTap:
                              widget.onBack ??
                              () => Navigator.maybePop(context),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              widget.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: type(24, weight: FontWeight.w700),
                            ),
                          ),
                        ),
                        ?widget.trailing,
                      ],
                    ),
                  ),
                if (controller != null && widget.dockedPlayer && !keyboardOpen)
                  _DockedMiniPlayer(studio: controller),
                Expanded(child: widget.child),
              ],
            ),
          ),
        ),
      ),
    );
    if (controller == null || widget.dockedPlayer) return page;
    final scene = _ensureScene();
    final playerWidth = desktopWorkspace(MediaQuery.sizeOf(context))
        ? width
        : math.min(width, MiniPlayer.mobileMaxWidth + 32);
    return Stack(
      children: [
        Positioned.fill(
          child: WaterScene(link: scene, child: page),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: playerWidth),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!keyboardOpen)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: DownloadProgressBanner(studio: controller),
                        ),
                      ListenableBuilder(
                        listenable: controller,
                        builder: (context, _) => softSwap(
                          context,
                          child: controller.current == null || keyboardOpen
                              ? const SizedBox.shrink()
                              : Padding(
                                  key: const ValueKey('detail-miniplayer'),
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    0,
                                    16,
                                    14,
                                  ),
                                  child: MiniPlayer(
                                    studio: controller,
                                    scene: scene,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// In-flow player under the heading on pages with a bottom text composer.
class _DockedMiniPlayer extends StatelessWidget {
  const _DockedMiniPlayer({required this.studio});
  final StudioController studio;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: studio,
      builder: (context, _) {
        if (studio.current == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: MiniPlayer.mobileMaxWidth,
              ),
              // The route scene contains this slot. Use the live backdrop here
              // and let the player sheet sample the route scene when opened.
              child: MiniPlayer(
                key: const ValueKey('detail-miniplayer'),
                studio: studio,
                docked: true,
              ),
            ),
          ),
        );
      },
    );
  }
}

Future<bool> confirmFeature(
  BuildContext context,
  String name, {
  String? title,
  String detail = '将使用当前会话向网易云提交。',
  String cancel = '取消',
  String submit = '确认提交',
  Key? dialogKey,
}) async =>
    await Navigator.of(context).push(
      RawDialogRoute<bool>(
        barrierLabel: cancel,
        barrierColor: const Color(0x690b1017),
        transitionDuration: motionTime(context),
        transitionBuilder: (_, animation, secondary, child) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween(
              begin: .97,
              end: 1.0,
            ).animate(CurvedAnimation(parent: animation, curve: cleanEase)),
            child: child,
          ),
        ),
        pageBuilder: (context, animation, secondary) => SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: FrostedSurface(
                  key: dialogKey,
                  strength: .89,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title ?? '确认$name？',
                          style: type(21, weight: FontWeight.w700),
                        ),
                        const SizedBox(height: 9),
                        Text(
                          detail,
                          textAlign: TextAlign.center,
                          style: type(15, color: palette(context).muted),
                        ),
                        const SizedBox(height: 18),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          alignment: WrapAlignment.center,
                          children: [
                            ActionPill(
                              cancel,
                              onTap: () => Navigator.pop(context, false),
                            ),
                            ActionPill(
                              submit,
                              key: const ValueKey('feature-confirm'),
                              primary: true,
                              onTap: () => Navigator.pop(context, true),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ) ??
    false;
