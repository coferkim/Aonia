import 'dart:io';

import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/lyrics.dart';
import 'package:aonia/studio/playback_memory.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/full_player.dart';
import 'package:aonia/ui/sheets.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';

class _BilingualTestStudio extends TestStudio {
  _BilingualTestStudio(this.lyricMap);
  final Map<String, String> lyricMap;

  @override
  Future<String> lyrics(StudioTrack track) async => lyricMap[track.id] ?? '';
}

void main() {
  test('parseLyrics aligns Chinese translations with timestamp drift and filters duplicates/non-Chinese', () {
    // Plain lyric without translation remains unchanged.
    expect(encodeLyricSource('[00:01.00]中文原词', ''), '[00:01.00]中文原词');

    // Foreign lyric (Japanese) + Chinese translation with small millisecond drift.
    final bundled = encodeLyricSource(
      '[00:05.000]夜に駆ける\n[00:10.500]沈むように溶けてゆくように\n[00:15.000]La la la',
      '[by:翻译君]\n[00:05.04]向夜晚奔去\n[00:10.42]如同沉溺 如同融化一般\n[00:15.00]La la la',
    );
    final lines = parseLyrics(bundled);
    expect(lines, hasLength(3));
    expect(hasChineseTranslation(lines), isTrue);
    expect(lines[0].text, '夜に駆ける');
    expect(lines[0].translation, '向夜晚奔去');
    expect(lines[1].text, '沈むように溶けてゆくように');
    expect(lines[1].translation, '如同沉溺 如同融化一般');
    // Identical / non-Chinese line does not attach duplicate translation.
    expect(lines[2].translation, isNull);

    // Chinese song with duplicated tlyric should NOT claim foreign translation.
    final chineseDup = encodeLyricSource(
      '[00:02.00]花骨朵\n[00:06.00]错过但不肯罢休',
      '[00:02.00]花骨朵\n[00:06.00]错过但不肯罢休',
    );
    expect(hasChineseTranslation(parseLyrics(chineseDup)), isFalse);

    // Chinese song with English tlyric should NOT trigger Chinese translation button.
    final englishTrans = encodeLyricSource(
      '[00:02.00]你好世界',
      '[00:02.00]Hello World',
    );
    expect(hasChineseTranslation(parseLyrics(englishTrans)), isFalse);
  });

  test('PlaybackMemory persists lyricTranslation preference and defaults to true', () async {
    final dir = await Directory.systemTemp.createTemp('aonia-tlyric-mem-');
    addTearDown(() => dir.delete(recursive: true));
    final memory = PlaybackMemory(dir);
    const track = StudioTrack(id: 'cloud:1', title: 'Song', artist: 'Artist');

    await memory.write(
      const [track],
      track,
      Duration.zero,
      QueueMode.sequential,
      false,
      lyricTranslation: false,
    );
    final loaded = await memory.read();
    expect(loaded, isNotNull);
    expect(loaded!.lyricTranslation, isFalse);

    await memory.write(
      const [track],
      track,
      Duration.zero,
      QueueMode.sequential,
      false,
      lyricTranslation: true,
    );
    final loadedOn = await memory.read();
    expect(loadedOn!.lyricTranslation, isTrue);
  });

  testWidgets(
    'PlayerSheet shows top-right translate toggle for foreign songs, pairs bilingual layout rationally and hides for Chinese songs',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      const foreignTrack = StudioTrack(
        id: 'cloud:201',
        title: '夜に駆ける',
        artist: 'YOASOBI',
        duration: Duration(minutes: 4, seconds: 20),
        mvId: '5001',
      );
      const chineseTrack = StudioTrack(
        id: 'cloud:202',
        title: '花骨朵',
        artist: '洛天依',
        duration: Duration(minutes: 3, seconds: 20),
      );

      final backend = _BilingualTestStudio({
        foreignTrack.id: encodeLyricSource(
          '[00:00.00]沈むように溶けてゆくように\n[00:08.00]二人だけの空が広がる夜に',
          '[00:00.00]如同沉溺 如同融化一般\n[00:08.00]在只属于两人的夜空之中',
        ),
        chineseTrack.id: '[00:00.00]像不像那晚春的花骨朵\n[00:08.00]错过但不肯罢休',
      });
      final studio = StudioController(backend);
      addTearDown(studio.dispose);

      await studio.play(foreignTrack, const [foreignTrack, chineseTrack]);
      await tester.binding.setSurfaceSize(const Size(960, 620));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(
            child: PlayerSheet(studio: studio, canFloat: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Top-right translate button appears to the left of queue/fullscreen/close.
      final translateBtn = find.byKey(const ValueKey('sheet-lyric-translate'));
      expect(translateBtn, findsOneWidget);
      final btnRect = tester.getRect(translateBtn);
      final titleRect = tester.getRect(find.text('正在播放'));
      final closeRect = tester.getRect(find.byKey(const ValueKey('close-sheet')));
      expect(btnRect.left, greaterThan(titleRect.left));
      expect(btnRect.right, lessThan(closeRect.left));
      expect((btnRect.center.dy - closeRect.center.dy).abs(), lessThan(4));

      // 2. Bilingual layout renders original + Chinese translation with tight pairing
      //    and generous stanza separation, and smaller subordinate translation font.
      final orig1 = find.text('沈むように溶けてゆくように');
      final trans1 = find.text('如同沉溺 如同融化一般');
      final orig2 = find.text('二人だけの空が広がる夜に');
      expect(orig1, findsOneWidget);
      expect(trans1, findsOneWidget);
      expect(orig2, findsOneWidget);

      final orig1Rect = tester.getRect(orig1);
      final trans1Rect = tester.getRect(trans1);
      final orig2Rect = tester.getRect(orig2);
      final innerGap = trans1Rect.top - orig1Rect.bottom;
      final outerGap = orig2Rect.top - trans1Rect.bottom;
      expect(innerGap, greaterThanOrEqualTo(2));
      expect(innerGap, lessThanOrEqualTo(12));
      expect(outerGap, greaterThan(innerGap * 2));

      final origStyle = tester
          .widget<AnimatedDefaultTextStyle>(
            find
                .ancestor(
                  of: orig1,
                  matching: find.byType(AnimatedDefaultTextStyle),
                )
                .first,
          )
          .style;
      final transStyle = tester
          .widget<AnimatedDefaultTextStyle>(
            find
                .ancestor(
                  of: trans1,
                  matching: find.byType(AnimatedDefaultTextStyle),
                )
                .first,
          )
          .style;
      expect(transStyle.fontSize!, lessThan(origStyle.fontSize! * 0.72));

      // 3. Tapping '译' hides Chinese translation; tapping again restores it.
      await tester.tap(translateBtn);
      await tester.pumpAndSettle();
      expect(studio.lyricTranslation, isFalse);
      expect(trans1, findsNothing);
      expect(orig1, findsOneWidget);

      await tester.tap(translateBtn);
      await tester.pumpAndSettle();
      expect(studio.lyricTranslation, isTrue);
      expect(trans1, findsOneWidget);

      // 4. Switching to a Chinese song without translation hides the '译' toggle.
      await studio.play(chineseTrack, const [foreignTrack, chineseTrack]);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('sheet-lyric-translate')), findsNothing);
      expect(find.text('像不像那晚春的花骨朵'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('FullPlayer shows top-right translate toggle for foreign songs and toggles translation live', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    const foreignTrack = StudioTrack(
      id: 'cloud:301',
      title: 'Lemon',
      artist: '米津玄師',
      duration: Duration(minutes: 4, seconds: 15),
    );
    final backend = _BilingualTestStudio({
      foreignTrack.id: encodeLyricSource(
        '[00:00.00]夢ならばどれほどよかったでしょう',
        '[00:00.00]如果这一切都是梦境该有多好',
      ),
    });
    final studio = StudioController(backend);
    addTearDown(studio.dispose);
    await studio.play(foreignTrack, const [foreignTrack]);
    await tester.binding.setSurfaceSize(const Size(1200, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      CupertinoApp(
        home: Builder(
          builder: (context) => CupertinoPageScaffold(
            child: Center(
              child: CupertinoButton(
                key: const ValueKey('launch-full'),
                onPressed: () => openFullPlayer(context, studio),
                child: const Text('打开全屏'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('launch-full')));
    await tester.pumpAndSettle();

    final fullBtn = find.byKey(const ValueKey('full-player-translate'));
    expect(fullBtn, findsOneWidget);
    expect(find.text('如果这一切都是梦境该有多好'), findsOneWidget);

    await tester.tap(fullBtn);
    await tester.pumpAndSettle();
    expect(find.text('如果这一切都是梦境该有多好'), findsNothing);
    expect(find.text('夢ならばどれほどよかったでしょう'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('exit-fullscreen')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
