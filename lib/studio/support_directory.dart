import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Preview sessions keep their library, preferences and playback state separate.
Future<Directory> studioSupportDirectory() async {
  final root = await getApplicationSupportDirectory();
  if (!const bool.fromEnvironment('AONIA_DESIGN_PREVIEW')) return root;
  return Directory.fromUri(root.uri.resolve('studio-preview/'))
      .create(recursive: true);
}
