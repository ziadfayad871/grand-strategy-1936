// One save slot on the device. The engine hands over the bytes; this is the only
// place that writes them down, so a campaign survives closing the app.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show MethodChannel;

class SaveStore {
  SaveStore({Future<Directory> Function()? directory})
      : _directory = directory ?? _appFilesDirectory;

  static const MethodChannel _channel = MethodChannel('imperium/storage');

  /// The app's own files directory, from the host. A host that cannot answer
  /// (a widget test, for instance) reads as "no directory", which SaveStore
  /// treats as "no campaign yet" instead of failing the launch.
  static Future<Directory> _appFilesDirectory() async {
    final String? path = await _channel.invokeMethod<String>('filesDir');
    if (path == null || path.isEmpty) throw StateError('no files directory');
    return Directory(path);
  }

  final Future<Directory> Function() _directory;

  static const String fileName = 'imperium-save.bin';

  Future<File> slot() async => File('${(await _directory()).path}/$fileName');

  /// Writes beside the slot and swaps it in, so a kill mid-write cannot leave
  /// half a campaign behind.
  Future<void> write(Uint8List bytes) async {
    final File target = await slot();
    final File temp = File('${target.path}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(target.path);
  }

  /// A missing slot, an unreadable one, or a host with no files directory at
  /// all all read as "no campaign yet" rather than as a crash on launch.
  Future<Uint8List?> read() async {
    try {
      final File target = await slot();
      if (!await target.exists()) return null;
      return await target.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() async {
    final File target = await slot();
    if (await target.exists()) await target.delete();
  }
}
