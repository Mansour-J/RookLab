import 'dart:io';

import 'package:flutter/services.dart';
import 'package:rooklab/updates/app_release.dart';
import 'package:rooklab/updates/update_installer.dart';

/// The other side is in Updates.kt. It opens pages on iOS and macOS too, there with its own code.
const updatesChannel = MethodChannel('app.rooklab/updates');

/// Hands the package to Android, which asks the user, and checks that it is signed with the same key as
/// this app.
class AndroidInstaller implements UpdateInstaller {
  AndroidInstaller(Directory cache) : _folder = Directory('${cache.path}/update');

  /// In the cache, so it is in no backup, and Android deletes it when it needs the room.
  final Directory _folder;

  File? _package;

  @override
  bool get restarts => false;

  @override
  Future<void> start() async {
    if (!_folder.existsSync()) return;
    // Android may close the app when the user allows it to install something. Then the file is still
    // needed. Later it is not.
    final age = DateTime.now().difference(_folder.statSync().modified);
    if (age > const Duration(hours: 1)) await _folder.delete(recursive: true);
  }

  @override
  Future<void> confirm() async {}

  @override
  Future<UpdatePlan> plan() async {
    final app = await updatesChannel.invokeMapMethod<String, Object?>('describe');
    return planFor(
      installer: app?['installer'] as String?,
      processors: (app?['processors'] as List<Object?>? ?? const []).cast<String>(),
    );
  }

  /// [installer] is the app that has installed this one, and [processors] are those that this one is made
  /// for. The new version is of the same kind.
  static UpdatePlan planFor({required String? installer, required List<String> processors}) {
    // Phones open a downloaded file with an app like com.google.android.packageinstaller.
    final isStore =
        installer != null &&
        installer != 'app.rooklab' &&
        installer != 'com.android.shell' &&
        !installer.contains('packageinstaller');
    if (isStore) return (package: null, byHand: ByHand.store);
    return (
      package: switch (processors) {
        ['arm64-v8a'] => 'RookLab-android-arm64.apk',
        ['armeabi-v7a'] => 'RookLab-android-arm32.apk',
        _ => 'RookLab-android.apk',
      },
      byHand: null,
    );
  }

  @override
  Future<File> placeFor(String package) async {
    await _folder.create(recursive: true);
    return File('${_folder.path}/$package');
  }

  @override
  Future<void> prepare(File package, Version version) async {
    final isRight = await updatesChannel.invokeMethod<bool>('check', {
      'path': package.path,
      'version': '$version',
    });
    if (isRight != true) throw const UpdateException(UpdateProblem.wrongFile);
    _package = package;
  }

  @override
  Future<bool> install() async {
    try {
      return await updatesChannel.invokeMethod<bool>('install', {'path': _package!.path}) ?? false;
    } on PlatformException catch (error) {
      throw UpdateException(switch (error.code) {
        'blocked' => UpdateProblem.blocked,
        'conflict' => UpdateProblem.conflict,
        'incompatible' => UpdateProblem.incompatible,
        'invalid' => UpdateProblem.wrongFile,
        'storage' => UpdateProblem.notSaved,
        _ => UpdateProblem.refused,
      });
    }
  }
}
