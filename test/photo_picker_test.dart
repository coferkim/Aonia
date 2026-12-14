import 'dart:io';

import 'package:aonia/features/service.dart';
import 'package:aonia/studio/still_artwork.dart';
import 'package:aonia/ui/feature_form.dart';
import 'package:aonia/ui/lyric_artwork.dart';
import 'package:aonia/ui/appearance.dart';
import 'package:aonia/ui/photo_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('aonia/photos');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory cache;
  late File staged;

  setUp(() async {
    cache = await Directory.systemTemp.createTemp('aonia-photo-');
    staged = File.fromUri(cache.uri.resolve('image.tmp'));
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
    await cache.delete(recursive: true);
  });

  void respond(Object? value) {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'pick');
      if (value is PlatformException) throw value;
      return value;
    });
  }

  test('Android album cancellation is silent for lyrics and uploads', () async {
    respond(null);
    const editor = LyricArtworkEditor(scene: LyricScene.orbit);
    expect(await editor.pick(), isNull);
    expect(await pickFeatureFile('imgFile'), isNull);
  });

  test('an uploaded photo outlives its private temporary file', () async {
    const bytes = [137, 80, 78, 71];
    await staged.writeAsBytes(bytes);
    respond({'path': staged.path, 'mime': 'image/png'});
    final file = await pickFeatureFile('imgFile');
    expect(file!.contentType, 'image/png');
    expect(file.name, 'photo.png');
    expect(await staged.exists(), isFalse);
    expect(file.bytes, orderedEquals(bytes));
  });

  test('invalid or oversized photos cannot leave temporary files', () async {
    respond({'path': staged.path, 'mime': 'image/webp'});
    await staged.create();
    await expectLater(pickPhoto(), throwsFormatException);
    expect(await staged.exists(), isFalse);
    final handle = await staged.open(mode: FileMode.write);
    await handle.truncate(maxArtworkBytes + 1);
    await handle.close();
    await expectLater(pickPhoto(), throwsFormatException);
    expect(await staged.exists(), isFalse);
    await staged.writeAsBytes([0, 1]);
    respond({'path': staged.path, 'mime': 'video/mp4'});
    await expectLater(pickPhoto(), throwsFormatException);
    expect(await staged.exists(), isFalse);
  });

  test('native album errors remain actionable in upload forms', () async {
    respond(PlatformException(code: 'image', message: '图片尺寸过大'));
    await expectLater(
      pickFeatureFile('imgFile'),
      throwsA(
        isA<FeatureFailure>().having((e) => e.message, 'message', '图片尺寸过大'),
      ),
    );
  });
}
