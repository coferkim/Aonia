import 'package:cupertino_ui/cupertino_ui.dart';

import 'design.dart';
import 'frosted.dart';
import 'water_scene.dart';
import '../studio/controller.dart';
import 'record_widgets.dart' show MiniPlayer;
import 'sheets.dart' show openPlayer;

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
    this.maxWidth = 860,
  });
  final String name;
  final Widget child;
  final Widget? trailing;
  final StudioController? player;
  final double maxWidth;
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
  Widget build(BuildContext context) {
    final colors = palette(context);
    final page = GlassPage(
      color: colors.paper,
      embedded: widget.onBack != null,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: widget.maxWidth),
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
                          fill: colors.surface,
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
                Expanded(child: widget.child),
              ],
            ),
          ),
        ),
      ),
    );
    final controller = widget.player;
    if (controller == null) return page;
    final scene = _ensureScene();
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
                constraints: BoxConstraints(maxWidth: widget.maxWidth),
                child: SizedBox(
                  width: double.infinity,
                  child: ListenableBuilder(
                    listenable: controller,
                    builder: (context, _) => softSwap(
                      context,
                      child:
                          controller.current == null ||
                              MediaQuery.viewInsetsOf(context).bottom > 0
                          ? const SizedBox.shrink()
                          : Padding(
                              key: const ValueKey('detail-miniplayer'),
                              padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
                              child: MiniPlayer(
                                studio: controller,
                                scene: scene,
                                onOpen: () => openPlayer(
                                  context,
                                  controller,
                                  scene: SceneScope.maybeOf(context) ?? scene,
                                ),
                              ),
                            ),
                    ),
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

/// Non-overlapping floating-style MiniPlayer slot for pages with a bottom
/// text composer (such as private-message chat or comment threads).
/// Automatically hides while the on-screen keyboard is open.
class DockedMiniPlayer extends StatelessWidget {
  const DockedMiniPlayer({super.key, required this.studio});
  final StudioController studio;

  @override
  Widget build(BuildContext context) {
    final scene = SceneScope.maybeOf(context);
    return ListenableBuilder(
      listenable: studio,
      builder: (context, _) {
        final visible =
            studio.current != null &&
            MediaQuery.viewInsetsOf(context).bottom == 0;
        return reveal(
          context,
          !visible
              ? null
              : Padding(
                  key: const ValueKey('detail-miniplayer'),
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
                  child: MiniPlayer(
                    studio: studio,
                    scene: scene,
                    onOpen: () => openPlayer(context, studio, scene: scene),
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
  String detail = '将使用当前会话向网易云提交。',
  String submit = '确认提交',
}) async =>
    await Navigator.of(context).push(
      RawDialogRoute<bool>(
        barrierLabel: '取消',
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
                  strength: .89,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '确认$name？',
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
                              '取消',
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
