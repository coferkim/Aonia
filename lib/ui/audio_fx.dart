import 'package:cupertino_ui/cupertino_ui.dart';

import '../studio/audio_fx.dart';
import '../studio/controller.dart';
import 'glass_popover.dart';

/// 选中后立即应用，所有音效统一使用强档。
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
  studio.setAudioFx(preset);
}
