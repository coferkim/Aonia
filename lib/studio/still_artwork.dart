import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

const maxArtworkBytes = 20 * 1024 * 1024;

/// Decode a bounded first frame and store only the pixels. Original files,
/// embedded metadata and external paths never become part of the library.
Future<Uint8List> encodeStillArtwork(
  Uint8List bytes, {
  int maxEdge = 2048,
}) async {
  if (bytes.isEmpty || bytes.length > maxArtworkBytes) {
    throw const FormatException('请选择 20 MB 以内的图片');
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      if (descriptor.width * descriptor.height > 64 * 1024 * 1024) {
        throw const FormatException('图片尺寸过大');
      }
      final scale = math.min(
        1.0,
        maxEdge / math.max(descriptor.width, descriptor.height),
      );
      final codec = await descriptor.instantiateCodec(
        targetWidth: math.max(1, (descriptor.width * scale).round()),
        targetHeight: math.max(1, (descriptor.height * scale).round()),
      );
      try {
        final frame = await codec.getNextFrame();
        try {
          final data = await frame.image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (data == null) throw const FormatException('无法读取图片');
          return Uint8List.sublistView(data);
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
}
