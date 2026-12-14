import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../studio/still_artwork.dart';

const _photos = MethodChannel('aonia/photos');

/// Returns a self-contained photo on Android. No gallery permission or
/// temporary path is needed once the picker returns.
Future<XFile?> pickPhoto() async {
  if (defaultTargetPlatform != TargetPlatform.android) {
    return openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: '图片',
          extensions: ['jpg', 'jpeg', 'png', 'webp'],
          mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
          uniformTypeIdentifiers: [
            'public.jpeg',
            'public.png',
            'org.webmproject.webp',
          ],
        ),
      ],
    );
  }

  final Map<String, String>? picked;
  try {
    picked = await _photos.invokeMapMethod<String, String>('pick');
  } on PlatformException catch (error) {
    throw FormatException(error.message ?? '无法打开系统相册');
  }
  if (picked == null) return null;
  final path = picked['path'];
  if (path == null || path.isEmpty) throw const FormatException('无法读取图片');
  final file = File(path);
  try {
    final mime = picked['mime'];
    final extension = switch (mime) {
      'image/jpeg' => 'jpg',
      'image/png' => 'png',
      'image/webp' => 'webp',
      _ => throw const FormatException('请选择 JPG、PNG 或 WebP 图片'),
    };
    final size = await file.length();
    if (size == 0) throw const FormatException('所选图片为空');
    if (size > maxArtworkBytes) throw const FormatException('请选择 20 MB 以内的图片');
    return XFile.fromData(
      await file.readAsBytes(),
      path: 'photo.$extension',
      mimeType: mime,
    );
  } finally {
    try {
      await file.delete();
    } on FileSystemException {
      // Android can evict cached files at any time.
    }
  }
}
