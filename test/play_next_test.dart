import 'package:aonia/features/social.dart';
import 'package:aonia/library/local_player.dart' show PlaybackPhase;
import 'package:aonia/studio/controller.dart';
import 'package:aonia/studio/track.dart';
import 'package:aonia/ui/record_widgets.dart';
import 'package:aonia/ui/social_post.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/studio_fixture.dart';

void main() {
  const a = StudioTrack(id: 'cloud:1', title: '第一首', artist: '歌手A');
  const b = StudioTrack(id: 'cloud:2', title: '第二首', artist: '歌手B');
  const c = StudioTrack(id: 'cloud:3', title: '第三首', artist: '歌手C');
  const d = StudioTrack(id: 'cloud:4', title: '第四首', artist: '歌手D');
  const momentSong = StudioTrack(
    id: 'cloud:99',
    title: '朋友圈的歌',
    artist: '好友分享',
  );

  test('playNext inserts after current, deduplicates, and is respected in sequential, shuffle and repeatOne', () async {
    final backend = TestStudio();
    final studio = StudioController(backend);
    addTearDown(studio.dispose);

    await studio.play(b, const [a, b, c]);
    expect(studio.queue.map((t) => t.id), ['cloud:1', 'cloud:2', 'cloud:3']);

    // Insert a brand-new track right after current (b).
    await studio.playNext(d);
    expect(studio.current!.id, 'cloud:2');
    expect(studio.queue.map((t) => t.id), [
      'cloud:1',
      'cloud:2',
      'cloud:4',
      'cloud:3',
    ]);
    expect(studio.notice, '已添加到下一首播放');

    // Calling playNext on a track already in queue moves it without duplicates.
    await studio.playNext(a);
    expect(studio.queue.map((t) => t.id), [
      'cloud:2',
      'cloud:1',
      'cloud:4',
      'cloud:3',
    ]);

    // In shuffle mode, pinned playNext tracks still play first (LIFO matching queue order).
    studio.setMode(QueueMode.shuffle);
    await studio.skip(1);
    expect(studio.current!.id, 'cloud:1');
    await studio.skip(1);
    expect(studio.current!.id, 'cloud:4');

    // In repeatOne mode, an explicit playNext overrides single-track repeat once.
    studio.setMode(QueueMode.repeatOne);
    await studio.playNext(c);
    backend.output.phases.add(PlaybackPhase.completed);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(studio.current!.id, 'cloud:3');
  });

  test('playNext starts playback immediately when queue is empty and ignores current track', () async {
    final backend = TestStudio();
    final studio = StudioController(backend);
    addTearDown(studio.dispose);

    await studio.playNext(a);
    expect(studio.current!.id, 'cloud:1');
    expect(studio.queue.map((t) => t.id), ['cloud:1']);

    await studio.playNext(a);
    expect(studio.queue.map((t) => t.id), ['cloud:1']);
    expect(studio.notice, '这首歌正在播放');
  });

  test('playInsertedNext inserts song right after current and switches immediately while keeping queue intact', () async {
    final backend = TestStudio();
    final studio = StudioController(backend);
    addTearDown(studio.dispose);

    await studio.play(b, const [a, b, c]);
    await studio.playInsertedNext(momentSong);

    expect(studio.queue.map((t) => t.id), [
      'cloud:1',
      'cloud:2',
      'cloud:99',
      'cloud:3',
    ]);
    expect(studio.current!.id, 'cloud:99');
    expect(studio.playing, isTrue);

    // Next goes to c, previous goes back to b.
    await studio.skip(1);
    expect(studio.current!.id, 'cloud:3');
    await studio.skip(-1);
    expect(studio.current!.id, 'cloud:99');
    await studio.skip(-1);
    expect(studio.current!.id, 'cloud:2');
  });

  test('playInsertedNext rolls back queue if playback fails', () async {
    final backend = TestStudio();
    final studio = StudioController(backend);
    addTearDown(studio.dispose);

    await studio.play(a, const [a, b]);
    backend.denyPlayback = true;
    await studio.playInsertedNext(momentSong);

    expect(studio.current!.id, 'cloud:1');
    expect(studio.queue.map((t) => t.id), ['cloud:1', 'cloud:2']);
  });

  testWidgets('TrackRow play-next button, right-click menu and Moments PostRow direct insert-play work', (tester) async {
    final backend = TestStudio();
    final studio = StudioController(backend);
    addTearDown(studio.dispose);

    await studio.play(a, const [a, b, c]);
    await tester.binding.setSurfaceSize(const Size(1000, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final post = SocialPost(
      '501',
      const SocialUser('9', '好友小雨'),
      1700000000000,
      '推荐这首歌',
      const [],
      '',
      '',
      song: momentSong,
      likes: 3,
      comments: 1,
      liked: false,
      threadId: 'A_EV_2_501_9',
    );

    await tester.pumpWidget(
      CupertinoApp(
        home: CupertinoPageScaffold(
          child: ListView(
            children: [
              TrackRow(
                track: a,
                order: 0,
                studio: studio,
                playlist: const [a, b, c],
              ),
              TrackRow(
                track: c,
                order: 2,
                studio: studio,
                playlist: const [a, b, c],
              ),
              TrackRow(
                track: d,
                order: 3,
                studio: studio,
                playlist: const [d],
              ),
              PostRow(post, studio: studio),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Clicking TrackRow play-next button on c moves c right after a without switching.
    await tester.tap(find.byKey(const ValueKey('play-next-cloud:3')));
    await tester.pumpAndSettle();
    expect(studio.current!.id, 'cloud:1');
    expect(studio.queue.map((t) => t.id), ['cloud:1', 'cloud:3', 'cloud:2']);

    // 2. Right-clicking d opens songTools with '下一首播放' and inserts d right after a.
    await tester.tapAt(
      tester.getCenter(find.text('第四首')),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    expect(find.text('下一首播放'), findsOneWidget);
    await tester.tap(find.text('下一首播放'));
    await tester.pumpAndSettle();
    expect(studio.current!.id, 'cloud:1');
    expect(studio.queue.map((t) => t.id), [
      'cloud:1',
      'cloud:4',
      'cloud:3',
      'cloud:2',
    ]);

    // 3. Clicking the song in Moments (朋友圈) directly inserts it after current (a) and switches to it immediately.
    await tester.tap(find.byKey(const ValueKey('post-song-501')));
    await tester.pumpAndSettle();
    expect(studio.current!.id, 'cloud:99');
    expect(studio.queue.map((t) => t.id), [
      'cloud:1',
      'cloud:99',
      'cloud:4',
      'cloud:3',
      'cloud:2',
    ]);
  });
}
