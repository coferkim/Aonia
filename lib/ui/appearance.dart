import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:crypto/crypto.dart';

import '../studio/support_directory.dart';
import '../studio/still_artwork.dart';
import '../studio/storage.dart';
import 'refresh_rate.dart';

enum StudioTint {
  rose('玫瑰', Color(0xffbf2951), Color(0xffff819e)),
  blossom('烟粉', Color(0xff94526e), Color(0xffe6aabd)),
  vermilion('朱红', Color(0xffa82d32), Color(0xfff9978d)),
  persimmon('柿橙', Color(0xffa33f16), Color(0xffffaa80)),
  copper('赤铜', Color(0xff845635), Color(0xffddb69a)),
  amber('琥珀', Color(0xff805b00), Color(0xffeac978)),
  olive('橄榄', Color(0xff566627), Color(0xffc7d680)),
  jade('翡翠', Color(0xff16743e), Color(0xff88e2a2)),
  fern('松绿', Color(0xff176e52), Color(0xff79d9b4)),
  lagoon('青瓷', Color(0xff00686d), Color(0xff78d9d8)),
  ocean('海蓝', Color(0xff00649b), Color(0xff80caff)),
  cobalt('钴蓝', Color(0xff354fa2), Color(0xff9cb4fd)),
  iris('鸢尾', Color(0xff6c42ac), Color(0xffc8a6ff)),
  orchid('兰紫', Color(0xff8b397d), Color(0xffeaa4dc)),
  graphite('石墨', Color(0xff43516a), Color(0xffc4cddf)),
  silver('银灰', Color(0xff5d5c61), Color(0xffbfc0c2)),
  pureBlack('纯黑', Color(0xff000000), Color(0xff000000)),
  pureWhite('纯白', Color(0xffffffff), Color(0xffffffff));

  const StudioTint(this.label, this.light, this.dark);
  final String label;
  final Color light, dark;
}

enum GlassFinish {
  airy('通透', -.22),
  balanced('均衡', -.13),
  rich('浓郁', 0);

  const GlassFinish(this.label, this.densityOffset);
  final String label;
  final double densityOffset;
  bool get liquid => this == GlassFinish.airy;
}

enum AppBackgroundMode {
  none('默认'),
  cover('歌曲封面'),
  custom('自定义');

  const AppBackgroundMode(this.label);
  final String label;
}

enum BuiltInFont {
  maiyuan('Maiyuan', '荆南麦圆体'),
  serif('SerifSC', '雅致宋体');

  const BuiltInFont(this.id, this.label);
  final String id, label;
  String get family => 'Aonia-$id';

  static BuiltInFont? fromId(String? id) => id == 'SansSC'
      ? maiyuan
      : values.where((font) => font.id == id).firstOrNull;
}

enum FullVinylStyle {
  classic('默认'),
  right('唱片居右'),
  topRight('唱片右上');

  const FullVinylStyle(this.label);
  final String label;
}

enum LyricScene {
  classic('逐行'),
  focus('双句'),
  orbit('星轨'),
  chat('对话'),
  paper('纸面歌词'),
  snow('雪幕');

  const LyricScene(this.label);
  final String label;

  bool get isDynamic => background != null;

  /// Scenes that hang their lines on a tilted depth plane.
  bool get depth => this == paper;

  /// Full-bleed theatre scenes: lyrics may flow under the glass panel instead
  /// of being inset into a reading column.
  bool get immersive => isDynamic || depth || this == snow;

  LyricArt? get background => switch (this) {
    LyricScene.orbit => LyricArt.orbitBackground,
    LyricScene.chat => LyricArt.chatBackground,
    _ => null,
  };
}

enum LyricArt {
  orbitBackground('星轨背景', '歌曲封面'),
  chatBackground('对话背景', '歌曲封面'),
  leftAvatar('左侧头像', 'Aonia'),
  rightAvatar('右侧头像', '歌曲封面');

  const LyricArt(this.label, this.defaultLabel);
  final String label, defaultLabel;
  bool get avatar => this == leftAvatar || this == rightAvatar;
}

/// FileImage may keep a memory mapping alive on Windows. Decode our private
/// copy from a short-lived read so editing it during playback stays possible.
class _ArtworkFile extends FileImage {
  const _ArtworkFile(super.file);

  @override
  ImageStreamCompleter loadImage(FileImage key, ImageDecoderCallback decode) {
    Future<ui.Codec> load() async {
      final data = await file.readAsBytes();
      return decode(await ui.ImmutableBuffer.fromUint8List(data));
    }

    return MultiFrameImageStreamCompleter(codec: load(), scale: scale);
  }
}

class Appearance extends ChangeNotifier {
  Appearance({this.directory});
  final Directory? directory;
  Future<Directory> get _support async =>
      directory ?? await studioSupportDirectory();
  Brightness? brightness;
  StudioTint tint = StudioTint.graphite;
  GlassFinish finish = GlassFinish.balanced;
  int? rgb;
  double fontScale = 1;
  FullVinylStyle fullVinyl = FullVinylStyle.classic;
  int refreshRate = 60;
  bool spatial = false;
  bool reduceMotion = false;
  bool antiGhosting = false;
  LyricScene lyricScene = LyricScene.classic;
  Brightness? lyricTone;
  bool orbitGlow = true, orbitBlur = true, orbitEcho = true, orbitSweep = true;
  static const defaultOrbitBackgroundBlur = 12.0;
  static const maxOrbitBackgroundBlur = 36.0;
  // Scrubbing only repaints the backdrop and its control. Commit once on release.
  final orbitBackgroundBlur = ValueNotifier<double>(defaultOrbitBackgroundBlur);
  bool classicTilt = false;
  bool classicGlow = true;
  static const double maxLyricMargin = 120;
  double classicMargin = 0;
  bool snowBlur = true, snowflakes = true;
  bool orbitSyncAppBackground = false;
  bool chatSyncAppBackground = false;
  AppBackgroundMode appBackgroundMode = AppBackgroundMode.none;
  bool _hasExplicitBackgroundMode = false;
  double appBackgroundBlur = 14.0;

  bool get canSyncLyricWithAppBackground =>
      appBackgroundMode != AppBackgroundMode.cover;

  bool isLyricSyncingAppBackground(LyricArt slot) => switch (slot) {
    LyricArt.orbitBackground => orbitSyncAppBackground,
    LyricArt.chatBackground => chatSyncAppBackground,
    _ => false,
  };

  void setLyricSyncAppBackground(LyricArt slot, bool value) {
    if (slot == LyricArt.orbitBackground) {
      if (orbitSyncAppBackground == value) return;
      orbitSyncAppBackground = value;
      save();
    } else if (slot == LyricArt.chatBackground) {
      if (chatSyncAppBackground == value) return;
      chatSyncAppBackground = value;
      save();
    }
  }

  void setAppBackgroundMode(AppBackgroundMode mode) {
    if (appBackgroundMode == mode && _hasExplicitBackgroundMode) return;
    _hasExplicitBackgroundMode = true;
    appBackgroundMode = mode;
    save();
  }

  void setAppBackgroundBlur(double value, {bool persist = true}) {
    final next = value.clamp(0.0, 36.0);
    if ((next - appBackgroundBlur).abs() < 1e-4) {
      if (persist) save();
      return;
    }
    appBackgroundBlur = next;
    if (persist) {
      save();
    } else {
      notifyListeners();
    }
  }

  void setOrbitEffects({bool? glow, bool? blur, bool? echo, bool? sweep}) {
    orbitGlow = glow ?? orbitGlow;
    orbitBlur = blur ?? orbitBlur;
    orbitEcho = echo ?? orbitEcho;
    orbitSweep = sweep ?? orbitSweep;
    save();
  }

  void setOrbitBackgroundBlur(double value, {bool persist = true}) {
    if (!value.isFinite) return;
    orbitBackgroundBlur.value = value.clamp(0.0, maxOrbitBackgroundBlur);
    if (persist) save();
  }

  void setClassicTilt(bool value) {
    if (classicTilt == value) return;
    classicTilt = value;
    save();
  }

  void setClassicGlow(bool value) {
    if (classicGlow == value) return;
    classicGlow = value;
    save();
  }

  void setClassicMargin(double value, {bool persist = true}) {
    final next = value.clamp(0.0, maxLyricMargin);
    if (!persist && next == classicMargin) return;
    classicMargin = next;
    if (persist) {
      save();
    } else {
      notifyListeners();
    }
  }

  void setSnowEffects({bool? blur, bool? flakes}) {
    snowBlur = blur ?? snowBlur;
    snowflakes = flakes ?? snowflakes;
    save();
  }

  final _lyricArt = <LyricArt, FileImage>{};
  final _editingArt = <LyricArt>{};
  FileImage? _appBackground;
  bool _editingAppBackground = false;
  // A song change only invalidates wallpaper consumers, not CupertinoApp
  // and every widget using the theme.
  final coverBackground = ValueNotifier<ImageProvider?>(null);
  String? _trackCoverKey;
  FileImage? lyricArt(LyricArt slot) => _lyricArt[slot];
  FileImage? get appBackground => _appBackground;
  ImageProvider? get trackCoverBackground => coverBackground.value;
  ImageProvider? get activeAppBackground => switch (appBackgroundMode) {
    AppBackgroundMode.none => null,
    AppBackgroundMode.cover => trackCoverBackground,
    AppBackgroundMode.custom => _appBackground,
  };

  void setTrackCoverBackground(String? key, ImageProvider? image) {
    if (_closed) return;
    if (_trackCoverKey == key && trackCoverBackground == image) return;
    _trackCoverKey = key;
    coverBackground.value = image;
  }

  // One private, bounded PNG per slot. Its presence is the preference, so
  // replacing or resetting an image can never leave a dangling JSON path.
  File _artFile(Directory root, LyricArt slot) =>
      File.fromUri(root.uri.resolve('lyric-artwork/${slot.name}.png'));

  File _appBackgroundFile(Directory root) =>
      File.fromUri(root.uri.resolve('lyric-artwork/appBackground.png'));

  Future<void> _restoreArt() async {
    try {
      final root = await _support;
      final found = <LyricArt, FileImage>{};
      for (final slot in LyricArt.values) {
        final file = _artFile(root, slot);
        final size = (await file.stat()).size;
        if (size > 0 && size <= maxArtworkBytes) {
          found[slot] = _ArtworkFile(file);
        }
      }
      FileImage? foundBg;
      final bgFile = _appBackgroundFile(root);
      final bgSize = (await bgFile.stat()).size;
      if (bgSize > 0 && bgSize <= maxArtworkBytes) {
        foundBg = _ArtworkFile(bgFile);
      }
      if (_closed) return;
      for (final slot in _editingArt) {
        found.remove(slot);
      }
      var changed = false;
      if (found.isNotEmpty) {
        _lyricArt.addAll(found);
        changed = true;
      }
      if (!_editingAppBackground && foundBg != null) {
        _appBackground = foundBg;
        if (!_hasExplicitBackgroundMode) {
          appBackgroundMode = AppBackgroundMode.custom;
        }
        changed = true;
      }
      if (changed) notifyListeners();
    } on FileSystemException {
      // An unavailable image folder must not prevent preference restoration.
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  Future<void> importLyricArt(LyricArt slot, Uint8List bytes) =>
      _writeArt(slot, bytes);

  Future<void> resetLyricArt(LyricArt slot) => _writeArt(slot, null);

  Future<void> importAppBackground(Uint8List bytes) =>
      _writeAppBackground(bytes);

  Future<void> resetAppBackground() => _writeAppBackground(null);

  Future<void> _artWrites = Future.value();
  Future<void> _writeArt(LyricArt slot, Uint8List? bytes) {
    _editingArt.add(slot);
    final next = _artWrites.then((_) async {
      final png = bytes == null
          ? null
          : await encodeStillArtwork(bytes, maxEdge: slot.avatar ? 384 : 2048);
      final file = _artFile(await _support, slot);
      await AtomicStore(file).write(png);
      final provider = _ArtworkFile(file);
      await provider.evict();
      if (_closed) return;
      if (png == null) {
        _lyricArt.remove(slot);
      } else {
        _lyricArt[slot] = provider;
        if (slot == LyricArt.orbitBackground && orbitSyncAppBackground) {
          orbitSyncAppBackground = false;
          _revision++;
          await _writeSettingsFile(_encodeSettings());
        } else if (slot == LyricArt.chatBackground && chatSyncAppBackground) {
          chatSyncAppBackground = false;
          _revision++;
          await _writeSettingsFile(_encodeSettings());
        }
      }
      notifyListeners();
    });
    _artWrites = next.catchError((Object _) {});
    return next;
  }

  Future<void> _writeAppBackground(Uint8List? bytes) {
    _editingAppBackground = true;
    final next = _artWrites.then((_) async {
      final png = bytes == null
          ? null
          : await encodeStillArtwork(bytes, maxEdge: 2048);
      final file = _appBackgroundFile(await _support);
      await AtomicStore(file).write(png);
      final provider = _ArtworkFile(file);
      await provider.evict();
      final nextMode = png != null
          ? AppBackgroundMode.custom
          : (appBackgroundMode == AppBackgroundMode.custom
                ? AppBackgroundMode.none
                : appBackgroundMode);
      final modeChanged =
          nextMode != appBackgroundMode || !_hasExplicitBackgroundMode;
      if (modeChanged) {
        appBackgroundMode = nextMode;
        _hasExplicitBackgroundMode = true;
        _revision++;
        await _writeSettingsFile(_encodeSettings());
      }
      if (_closed) return;
      _appBackground = png == null ? null : provider;
      notifyListeners();
    });
    _artWrites = next.catchError((Object _) {});
    return next;
  }

  bool get focusLyrics => lyricScene != LyricScene.classic;
  void setLyricScene(LyricScene next) {
    if (next == lyricScene) return;
    lyricScene = next;
    save();
  }

  void setLyricTone(Brightness? next) {
    if (next == lyricTone) return;
    lyricTone = next;
    save();
  }

  void setReduceMotion(bool value) {
    if (reduceMotion == value) return;
    reduceMotion = value;
    save();
  }

  void setFocusLyrics(bool value) {
    setLyricScene(value ? LyricScene.focus : LyricScene.classic);
  }

  final spatialPlaylists = <String, String>{};
  String? fontId, fontName;
  String? _importedId, _importedName;
  String? get importedFontName => _importedName;
  bool get usingImportedFont => fontId != null && fontId == _importedId;
  String? get fontFamily => fontId == null ? null : 'Aonia-$fontId';
  static final _fontHash = RegExp(r'^[0-9a-f]{64}$');
  static String? activeFont;
  static final _loaded = <String>{};
  Color accent(bool dark) =>
      rgb == null ? (dark ? tint.dark : tint.light) : Color(0xff000000 | rgb!);
  static int? parseRgb(String value) {
    final text = value.trim();
    if (RegExp(r'^#?[\da-fA-F]{6}$').hasMatch(text)) {
      return int.parse(text.replaceFirst('#', ''), radix: 16);
    }
    final match = RegExp(
      r'^(?:rgb\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})\s*\)|(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3}))$',
      caseSensitive: false,
    ).firstMatch(text);
    if (match == null) return null;
    final channels = [
      for (var index = 1; index <= 6; index++)
        if (match[index] != null) int.parse(match[index]!),
    ];
    return channels.any((value) => value > 255)
        ? null
        : channels[0] << 16 | channels[1] << 8 | channels[2];
  }

  static Future<String?> loadFont(String? id, {Directory? directory}) async {
    // Packaged fonts are already registered in all Flutter engines,
    // including the separate desktop lyrics window.
    if (BuiltInFont.fromId(id) case final font?) return font.family;
    if (id == null || !_fontHash.hasMatch(id)) return null;
    final family = 'Aonia-$id';
    if (!_loaded.contains(id)) {
      final file = File.fromUri(
        (directory ?? await studioSupportDirectory()).uri.resolve(
          'fonts/$id.font',
        ),
      );
      final bytes = await file.readAsBytes();
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
      _loaded.add(id);
    }
    return family;
  }

  Future<void> importFont(Uint8List bytes, String name) async {
    if (bytes.length < 12 ||
        bytes.length > 48 * 1024 * 1024 ||
        ![
          0x00010000,
          0x4f54544f,
        ].contains(ByteData.sublistView(bytes).getUint32(0))) {
      throw const FormatException('请选择 TTF 或 OTF 字体');
    }
    final id = sha256.convert(bytes).toString();
    final file = File.fromUri((await _support).uri.resolve('fonts/$id.font'));
    await AtomicStore(file).write(bytes);
    await loadFont(id, directory: directory);
    if (_closed) return;
    fontId = _importedId = id;
    fontName = _importedName = name;
    save();
  }

  Future<void> selectImportedFont() async {
    final id = _importedId;
    if (id == null || usingImportedFont) return;
    await loadFont(id, directory: directory);
    if (_closed || id != _importedId) return;
    fontId = id;
    fontName = _importedName;
    save();
  }

  void selectFont(BuiltInFont? font) {
    if (fontId == font?.id) return;
    fontId = font?.id;
    fontName = font?.label;
    save();
  }

  void resetFont() => selectFont(null);

  void setScale(double scale) {
    fontScale = scale.clamp(.8, 1.5);
    save();
  }

  void setRgb(int? value) {
    rgb = value;
    save();
  }

  void setFullVinyl(FullVinylStyle value) {
    fullVinyl = value;
    save();
  }

  void setRefreshRate(int value) {
    refreshRate = value.clamp(60, 480);
    unawaited(DisplayRefresh.instance.apply(refreshRate));
    save();
  }

  void setSpatial(bool value) {
    spatial = value;
    save();
  }

  void setAntiGhosting(bool value) {
    if (antiGhosting == value) return;
    antiGhosting = value;
    save();
  }

  void setSpatialPlaylist(String id, String name, bool selected) {
    if (selected) {
      spatialPlaylists[id] = name;
    } else {
      spatialPlaylists.remove(id);
    }
    save();
  }

  int _revision = 0;
  bool _closed = false;
  Future<void> _writes = Future.value();
  Future<void> get settled async {
    await Future.wait([_writes, _artWrites]);
  }

  Future<File> _file() async =>
      File.fromUri((await _support).uri.resolve('appearance.json'));
  Future<void> restore() async {
    await Future.wait([_restoreArt(), _restoreSettings()]);
  }

  Future<void> _restoreSettings() async {
    try {
      final data = jsonDecode(await (await _file()).readAsString());
      if (_revision != 0 || _closed || data is! Map) return;
      brightness = Brightness.values
          .where((value) => value.name == data['brightness'])
          .firstOrNull;
      tint =
          StudioTint.values
              .where((value) => value.name == data['tint'])
              .firstOrNull ??
          StudioTint.graphite;
      finish =
          GlassFinish.values
              .where((value) => value.name == data['finish'])
              .firstOrNull ??
          GlassFinish.balanced;
      rgb = data['rgb'] is int && data['rgb'] >= 0 && data['rgb'] <= 0xffffff
          ? data['rgb']
          : null;
      fontScale = data['fontScale'] is num
          ? (data['fontScale'] as num).toDouble().clamp(.8, 1.5)
          : 1;
      fullVinyl =
          FullVinylStyle.values
              .where((value) => value.name == data['fullVinyl'])
              .firstOrNull ??
          FullVinylStyle.classic;
      refreshRate = data['refreshRate'] is num
          ? (data['refreshRate'] as num).round().clamp(60, 480)
          : 60;
      unawaited(DisplayRefresh.instance.apply(refreshRate));
      spatial = data['spatial'] == true;
      reduceMotion = data['reduceMotion'] == true;
      antiGhosting = data['antiGhosting'] == true;
      lyricScene =
          LyricScene.values
              .where((scene) => scene.name == data['lyricScene'])
              .firstOrNull ??
          // Retired standalone tilted 3D themes now live inside 逐行 (`classicTilt`).
          (data['lyricScene'] == 'depthLeft' ||
                  data['lyricScene'] == 'depthRight'
              ? LyricScene.classic
              : null) ??
          // The 3D scene shipped as `depth3d` before it was renamed to 纸面歌词.
          (data['lyricScene'] == 'depth3d' ? LyricScene.paper : null) ??
          (data['focusLyrics'] == true ? LyricScene.focus : LyricScene.classic);
      classicTilt = data['classicTilt'] == true;
      classicGlow = data['classicGlow'] != false;
      classicMargin = data['classicMargin'] is num
          ? (data['classicMargin'] as num).toDouble().clamp(0.0, maxLyricMargin)
          : 0;
      snowBlur = data['snowBlur'] != false;
      snowflakes = data['snowflakes'] != false;
      orbitGlow = data['orbitGlow'] != false;
      orbitBlur = data['orbitBlur'] != false;
      orbitEcho = data['orbitEcho'] != false;
      orbitSweep = data['orbitSweep'] != false;
      final orbitAmount = data['orbitBackgroundBlur'];
      orbitBackgroundBlur.value = orbitAmount is num && orbitAmount.isFinite
          ? orbitAmount.toDouble().clamp(0.0, maxOrbitBackgroundBlur)
          : defaultOrbitBackgroundBlur;
      orbitSyncAppBackground = data['orbitSyncAppBackground'] == true;
      chatSyncAppBackground = data['chatSyncAppBackground'] == true;
      appBackgroundBlur = data['appBackgroundBlur'] is num
          ? (data['appBackgroundBlur'] as num).toDouble().clamp(0.0, 36.0)
          : 14.0;
      if (data['appBackgroundMode'] case final String modeName) {
        final parsed = AppBackgroundMode.values
            .where((mode) => mode.name == modeName)
            .firstOrNull;
        if (parsed != null) {
          _hasExplicitBackgroundMode = true;
          appBackgroundMode = parsed;
        }
      } else if (_appBackground != null) {
        appBackgroundMode = AppBackgroundMode.custom;
      }
      lyricTone = Brightness.values
          .where((tone) => tone.name == data['lyricTone'])
          .firstOrNull;
      if (data['spatialPlaylists'] case final Map lists) {
        spatialPlaylists
          ..clear()
          ..addAll({
            for (final entry in lists.entries)
              if (entry.key is String && entry.value is String)
                '${entry.key}': '${entry.value}',
          });
      }
      // Older installations only stored the active import. Keep the last
      // import available when switching away, loading its bytes only on use.
      // 1.7.6 wrote the default Maiyuan id on every settings save, even
      // when the font picker had never been used. New selections round-trip
      // explicitly, including a deliberate choice of Maiyuan.
      final saved = data['fontId'];
      final id =
          saved == BuiltInFont.maiyuan.id && data['systemFontDefault'] != true
          ? null
          : saved;
      if (id == null) fontId = fontName = null;
      final imported = data['importedFontId'] ?? id;
      final name = data['importedFontName'] ?? data['fontName'];
      if (imported is String &&
          _fontHash.hasMatch(imported) &&
          name is String) {
        _importedId = imported;
        _importedName = name;
      }
      if (id is String) {
        if (BuiltInFont.fromId(id) case final font?) {
          fontId = font.id;
          fontName = font.label;
        } else if (id == _importedId) {
          try {
            await loadFont(id, directory: directory);
            if (_closed || _revision != 0) return;
            fontId = id;
            fontName = _importedName;
          } catch (_) {
            // An unavailable user font should never block startup.
            _importedId = _importedName = null;
          }
        }
      }
      if (_closed || _revision != 0) return;
      notifyListeners();
    } catch (_) {
      return;
    }
  }

  void change(
    Brightness? mode,
    StudioTint color, {
    GlassFinish? material,
    bool preset = false,
  }) {
    brightness = mode;
    if (preset || color != tint) rgb = null;
    tint = color;
    finish = material ?? finish;
    save();
  }

  String _encodeSettings() => jsonEncode({
    'brightness': brightness?.name,
    'tint': tint.name,
    'finish': finish.name,
    'rgb': rgb,
    'fontScale': fontScale,
    'fullVinyl': fullVinyl.name,
    'refreshRate': refreshRate,
    'spatial': spatial,
    'reduceMotion': reduceMotion,
    'antiGhosting': antiGhosting,
    'focusLyrics': focusLyrics,
    'lyricScene': lyricScene.name,
    'lyricTone': lyricTone?.name,
    'classicTilt': classicTilt,
    'classicGlow': classicGlow,
    'classicMargin': classicMargin,
    'snowBlur': snowBlur,
    'snowflakes': snowflakes,
    'orbitGlow': orbitGlow,
    'orbitBlur': orbitBlur,
    'orbitEcho': orbitEcho,
    'orbitSweep': orbitSweep,
    'orbitBackgroundBlur': orbitBackgroundBlur.value,
    'orbitSyncAppBackground': orbitSyncAppBackground,
    'chatSyncAppBackground': chatSyncAppBackground,
    'appBackgroundMode': appBackgroundMode.name,
    'appBackgroundBlur': appBackgroundBlur,
    'spatialPlaylists': spatialPlaylists,
    'systemFontDefault': true,
    'fontId': fontId,
    'fontName': fontName,
    'importedFontId': _importedId,
    'importedFontName': _importedName,
  });

  Future<void> _writeSettingsFile(String json) async {
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      final stage = File('${file.path}.tmp');
      await stage.writeAsString(json, flush: true);
      await stage.rename(file.path);
    } catch (_) {}
  }

  void save() {
    _revision++;
    notifyListeners();
    final json = _encodeSettings();
    _writes = _writes
        .then((_) => _writeSettingsFile(json))
        .catchError((Object _) {});
  }

  @override
  void dispose() {
    _closed = true;
    orbitBackgroundBlur.dispose();
    coverBackground.dispose();
    super.dispose();
  }
}

class ThemeTypography extends StatelessWidget {
  const ThemeTypography(this.look, {super.key, required this.child});
  final Appearance look;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    Appearance.activeFont = look.fontFamily;
    final query = MediaQuery.of(context);
    return MediaQuery(
      data: query.copyWith(
        disableAnimations: query.disableAnimations || look.reduceMotion,
        textScaler: _FontScale(query.textScaler, look.fontScale),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(fontFamily: Appearance.activeFont),
        child: child,
      ),
    );
  }
}

class _FontScale extends TextScaler {
  const _FontScale(this.system, this.factor);
  final TextScaler system;
  final double factor;
  @override
  double scale(double size) => system.scale(size) * factor;
  @override
  double get textScaleFactor => scale(14) / 14;
  @override
  bool operator ==(Object other) =>
      other is _FontScale && other.system == system && other.factor == factor;
  @override
  int get hashCode => Object.hash(system, factor);
}

class AppearanceScope extends InheritedNotifier<Appearance> {
  const AppearanceScope({
    super.key,
    required Appearance appearance,
    required super.child,
  }) : super(notifier: appearance);
  static Appearance? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppearanceScope>()?.notifier;
}
