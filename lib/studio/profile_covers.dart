import 'dart:io';
import 'dart:typed_data';

import '../features/social.dart';
import 'still_artwork.dart';
import 'storage.dart';

class ProfileCovers {
  ProfileCovers(this.directory);
  final Directory? directory;
  static const maxBytes = maxArtworkBytes;
  final _stores = <String, AtomicStore>{};
  final _memory = <String, Uint8List>{};

  AtomicStore? _store(String uid) {
    if (socialId(uid) == null) throw ArgumentError.value(uid, 'uid');
    final root = directory;
    if (root == null) return null;
    return _stores.putIfAbsent(
      uid,
      () => AtomicStore(
        File.fromUri(root.uri.resolve('profile-covers/$uid.png')),
      ),
    );
  }

  Future<Uint8List?> read(String uid) async {
    final store = _store(uid);
    if (store == null) return _memory[uid];
    await store.settled;
    if (!await store.file.exists() || await store.file.length() > maxBytes) {
      return null;
    }
    return store.file.readAsBytes();
  }

  Future<void> set(String uid, Uint8List? bytes) async {
    final store = _store(uid);
    final png = bytes == null ? null : await encodeStillArtwork(bytes);
    if (store != null) {
      await store.write(png);
    } else if (png == null) {
      _memory.remove(uid);
    } else {
      _memory[uid] = png;
    }
  }
}
