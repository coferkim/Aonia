import 'package:cupertino_ui/cupertino_ui.dart';

import '../features/social.dart';
import '../studio/controller.dart';
import 'design.dart';
import 'liquid_surface.dart';
import 'social_widgets.dart';
import 'water_scene.dart';

class SidebarPlate extends StatelessWidget {
  const SidebarPlate({super.key, required this.scene});
  final WaterSceneLink scene;
  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return LiquidSurface(
      scene: scene,
      radius: 23,
      diffusion: 10,
      density: colors.dark ? .60 : .46,
      elevation: .3,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(colors.accent, colors.line, .38)!.withValues(
                alpha: colors.high
                    ? 0
                    : colors.dark
                    ? .106
                    : .066,
              ),
              colors.surface.withValues(
                alpha: colors.high
                    ? 0
                    : colors.dark
                    ? .08
                    : .035,
              ),
              colors.ink.withValues(
                alpha: colors.high
                    ? 0
                    : colors.dark
                    ? .016
                    : .04,
              ),
            ],
            stops: const [0, .41, 1],
          ),
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class RailSelection extends StatelessWidget {
  const RailSelection({super.key, this.scene, this.movement});
  final WaterSceneLink? scene;
  final Listenable? movement;
  @override
  Widget build(BuildContext context) {
    final colors = palette(context);
    return LiquidSurface(
      scene: scene,
      movement: movement,
      radius: 16,
      density: colors.dark ? .41 : .31,
      diffusion: 3,
      elevation: .25,
      child: ColoredBox(
        color: colors.accent.withValues(alpha: colors.dark ? .17 : .14),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class SidebarAccount extends StatelessWidget {
  const SidebarAccount({
    super.key,
    required this.studio,
    required this.onProfile,
    required this.selected,
  });
  final StudioController studio;
  final VoidCallback onProfile;
  final bool selected;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: studio.libraryRevision,
    builder: (context, revision, _) => FutureBuilder<SocialUser?>(
      future: studio.viewer,
      builder: (context, snapshot) {
        final user = snapshot.data,
            ready = snapshot.connectionState == ConnectionState.done,
            colors = palette(context);
        final name =
            user?.name ?? (ready && !snapshot.hasError ? '登录网易云' : '网易云账号');
        return SpringTap(
          key: const ValueKey('sidebar-account'),
          label: '$name，个人主页',
          onTap: onProfile,
          selected: selected,
          hint: false,
          radius: 18,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                SocialImage(user?.avatar, size: 38),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: type(15, weight: FontWeight.w700),
                      ),
                      Text(
                        user == null ? '点击登录' : '个人主页',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: type(
                          12,
                          color: selected ? colors.lyricInk : colors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  CupertinoIcons.chevron_forward,
                  size: 13,
                  color: colors.lyricInk,
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
