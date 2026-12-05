import 'package:cupertino_ui/cupertino_ui.dart';

import '../studio/audio_fx.dart';
import '../studio/controller.dart';
import 'glass_popover.dart';

/// 两步选择：先选音效预设，再选强度（原声无需强度）。
Future<void> pickAudioFx(
  BuildContext context,
  StudioController studio,
  Rect anchor,
) async {
  final preset = await glassPopover<int>(
    context,
    anchor,
    title: '选择音效',
    width: 240,
    builder: (context) => Column(
      children: [
        for (final entry in audioFxPresets)
          MenuLine(
            entry.label,
            CupertinoIcons.hifispeaker,
            () => Navigator.pop(context, entry.id),
            selected: studio.fxPreset == entry.id,
          ),
      ],
    ),
  );
  if (preset == null || !context.mounted) return;
  if (preset == 0) {
    studio.setAudioFx(0, studio.fxIntensity);
    return;
  }
  final intensity = await glassPopover<double>(
    context,
    anchor,
    title: '音效强度',
    width: 200,
    builder: (context) => Column(
      children: [
        for (final level in audioFxIntensities)
          MenuLine(
            level.label,
            CupertinoIcons.slider_horizontal_3,
            () => Navigator.pop(context, level.value),
            selected: studio.fxIntensity == level.value,
          ),
      ],
    ),
  );
  studio.setAudioFx(preset, intensity ?? studio.fxIntensity);
}
