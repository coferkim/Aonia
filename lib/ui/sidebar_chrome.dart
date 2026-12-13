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
      density: colors.dark ? .55 : .54,
      elevation: .26,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              colors.accent.withValues(alpha: colors.high ? 0 : .054),
              clear,
              colors.ink.withValues(alpha: colors.high ? 0 : .014),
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
      density: colors.dark ? .41 : .57,
      diffusion: 3,
      elevation: .25,
      child: ColoredBox(
        color: colors.accent.withValues(alpha: colors.dark ? .09 : .055),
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
                          color: selected ? colors.accent : colors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  CupertinoIcons.chevron_forward,
                  size: 13,
                  color: colors.muted,
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
