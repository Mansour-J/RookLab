import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rooklab/updates/android_installer.dart';
import 'package:rooklab/updates/app_release.dart';
import 'package:rooklab/updates/folder_installer.dart';

/// Why the user has to get a new version without the help of the app.
enum ByHand {
  /// The system does not let an app replace itself: macOS, which keeps ours in a sandbox, and iOS.
  system,

  /// A store or a package manager installed the app, and would lose track of it.
  store,

  /// The app may not write in its own folder.
  folder,

  /// It was built from the source on this computer.
  development,

  /// There is none for this kind of device.
  noPackage,
}

/// Why something about an update did not work.
enum UpdateProblem {
  notConnected,
  siteFailed,

  /// The site said something that makes no sense.
  oddAnswer,

  /// It arrived, but is not what it should be.
  wrongFile,

  /// It could not be written, most likely because there is no room.
  notSaved,

  /// The app is open twice.
  otherWindow,

  /// The files of the app could not be replaced. Everything is as it was.
  notReplaced,

  /// The new version was in place, but did not start. Everything is as it was.
  notStarted,

  /// The files could neither be replaced nor all be put back.
  broken,

  /// The system did not install it, and does not say why.
  refused,

  /// Something on the device forbids it, such as a rule of whoever manages it, or Play Protect.
  blocked,

  /// The app that is here is signed with another key, so it comes from somewhere else.
  conflict,

  /// It is not for this device.
  incompatible,
}

class UpdateException implements Exception {
  const UpdateException(this.problem);

  final UpdateProblem problem;

  @override
  String toString() => 'UpdateException: ${problem.name}';
}

/// The name of the package that fits, or why the app cannot install one.
typedef UpdatePlan = ({String? package, ByHand? byHand});

/// Google Play forbids its apps to replace themselves, so the package for it is built with this. The Gradle
/// script looks at it too, and leaves the permission out.
const isForPlay = bool.fromEnvironment('PLAY');

/// Puts a new version in the place of this one. Every kind of system has its own way. Tests replace it.
abstract class UpdateInstaller {
  static Future<UpdateInstaller> forThisDevice() async {
    if (isForPlay) return const NoInstaller();
    if (Platform.isAndroid) return AndroidInstaller(await getTemporaryDirectory());
    if (Platform.isWindows || Platform.isLinux) {
      return FolderInstaller(
        program: File(Platform.resolvedExecutable),
        package: switch (Abi.current()) {
          Abi.windowsX64 => 'RookLab-windows-x64.zip',
          Abi.linuxX64 => 'RookLab-linux-x64.tar.gz',
          _ => null,
        },
        lock: File('${(await getApplicationCacheDirectory()).path}/open'),
        isDevelopment: !kReleaseMode,
        environment: Platform.environment,
      );
    }
    return const NoInstaller();
  }

  /// Whether the app is started again to finish. Otherwise the system takes over.
  bool get restarts;

  /// Called when the app starts, before anything else: puts in order what an earlier attempt left behind.
  Future<void> start();

  /// Called when everything that the app needs is loaded, so this version works.
  Future<void> confirm();

  Future<UpdatePlan> plan();

  /// Where the package is to be downloaded to.
  Future<File> placeFor(String package);

  /// Makes everything ready with the [package], whose checksum was right.
  Future<void> prepare(File package, Version version);

  /// Does not return if the app is started again. Returns false if the user does not want it.
  Future<bool> install();
}

/// For systems on which an app cannot replace itself.
class NoInstaller implements UpdateInstaller {
  const NoInstaller();

  @override
  bool get restarts => false;

  @override
  Future<void> start() async {}

  @override
  Future<void> confirm() async {}

  @override
  Future<UpdatePlan> plan() async => (package: null, byHand: ByHand.system);

  @override
  Future<File> placeFor(String package) => throw UnsupportedError('Nothing can be installed here');

  @override
  Future<void> prepare(File package, Version version) =>
      throw UnsupportedError('Nothing can be installed here');

  @override
  Future<bool> install() => throw UnsupportedError('Nothing can be installed here');
}

/// Overridden in `loadApp`.
final updateInstallerProvider = Provider<UpdateInstaller>((ref) => const NoInstaller());

/// Whether the settings offer updates. Tests replace it.
final offersUpdatesProvider = Provider<bool>((ref) => !isForPlay);

/// Whether the app looks for a new version when it starts. Tests replace it.
final looksForUpdatesProvider = Provider<bool>((ref) => ref.watch(offersUpdatesProvider));
