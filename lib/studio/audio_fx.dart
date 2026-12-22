/// 实时音效预设（与 windows/runner/portable_audio_fx 引擎的预设编号一致）。
const audioFxPresets = <({int id, String label})>[
  (id: 0, label: '原声'),
  (id: 1, label: '杜比全景音风格'),
  (id: 2, label: '7.1 全景'),
  (id: 3, label: '3D 全景'),
  (id: 4, label: '低频++'),
  (id: 5, label: '高频++'),
  (id: 6, label: '人声突出'),
  (id: 7, label: '乐器突出'),
];

String audioFxLabel(int preset) => audioFxPresets
    .firstWhere(
      (entry) => entry.id == preset,
      orElse: () => audioFxPresets.first,
    )
    .label;
