import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the user can save a file and say where. There is no such dialog on iOS yet.
bool get canSaveFiles => defaultTargetPlatform != TargetPlatform.iOS;

/// Asks where to save a file that should be called [name], and writes it there. Returns whether that was
/// done: the user can also change their mind. Tests replace it.
final saveFileProvider = Provider<Future<bool> Function(String name, Uint8List bytes)>(
  (ref) => _saveFile,
);

/// Asks for one file, and returns what is in it, or null if none was chosen. Tests replace it.
final openFileProvider = Provider<Future<Uint8List?> Function()>(
  (ref) =>
      () async => (await openFile())?.readAsBytes(),
);

/// The other side is in MainActivity.kt.
const _channel = MethodChannel('app.rooklab/files');

Future<bool> _saveFile(String name, Uint8List bytes) async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    return await _channel.invokeMethod<bool>('save', {'name': name, 'bytes': bytes}) ?? false;
  }
  final extension = name.split('.').last;
  final location = await getSaveLocation(
    suggestedName: name,
    acceptedTypeGroups: [
      XTypeGroup(label: extension.toUpperCase(), extensions: [extension]),
    ],
  );
  if (location == null) return false;
  // Not every system adds the end of the name.
  final path = location.path.contains(RegExp(r'\.[^\\/.]+$'))
      ? location.path
      : '${location.path}.$extension';
  await XFile.fromData(bytes, name: name).saveTo(path);
  return true;
}
