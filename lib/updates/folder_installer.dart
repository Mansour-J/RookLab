import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:rooklab/updates/app_release.dart';
import 'package:rooklab/updates/file_swap.dart';
import 'package:rooklab/updates/package_files.dart';
import 'package:rooklab/updates/update_installer.dart';

/// Replaces the app where it is a folder that the user has unpacked: on Windows and Linux.
///
/// The running app does it all by itself. A script that waits for the app to end would have to be started
/// with the paths of the user in it, and nobody would be there to notice when it fails. This way the old
/// version is still running when the new one starts, and puts itself back if that does not work.
class FolderInstaller implements UpdateInstaller {
  FolderInstaller({
    required this._program,
    required this._package,
    required File lock,
    required this._isDevelopment,
    required this._environment,
    Future<Process> Function(File program)? launch,
    void Function()? leave,
    this._patience = const Duration(minutes: 1),
  }) : _lockFile = lock,
       _launch = launch ?? _launchProgram,
       _leave = leave ?? _endThis;

  /// Found out when the app starts. Once its file has been moved, Linux would tell the new place.
  final File _program;
  final String? _package;
  final File _lockFile;
  final bool _isDevelopment;
  final Map<String, String> _environment;
  final Future<Process> Function(File program) _launch;
  final void Function() _leave;

  /// How long the new version may take to start.
  final Duration _patience;

  late final _swap = FileSwap(_program.parent);

  /// The files of the version that is ready.
  List<String>? _files;

  /// Every open window of the app has a share in this.
  RandomAccessFile? _lock;

  // Not detached, because then it could not be seen that it has ended at once.
  static Future<Process> _launchProgram(File program) => Process.start(
    program.path,
    const [],
    workingDirectory: program.parent.path,
    mode: ProcessStartMode.inheritStdio,
  );

  static void _endThis() => exit(0);

  @override
  bool get restarts => true;

  @override
  Future<void> start() async {
    await _share();
    if (!_swap.work.existsSync() || _swap.isReplaced) return;
    // Another window may be in the middle of it.
    if (!await _isAlone()) return;
    try {
      if (!_swap.isInterrupted) {
        // The user has closed the app instead of finishing the update.
        await _swap.clear();
      } else if (await _swap.undo()) {
        await _swap.clear();
        await _share();
        // This process was started from files of both versions.
        await _launch(_program);
        _leave();
      }
    } finally {
      await _share();
    }
  }

  @override
  Future<void> confirm() async {
    if (!_swap.isReplaced) return;
    _swap.confirm();
    unawaited(_clearSoon());
  }

  /// The old version is about to end. If it takes longer, the next start has another chance.
  Future<void> _clearSoon() async {
    for (var attempt = 0; attempt < 20 && !await _swap.clear(); attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }

  @override
  Future<UpdatePlan> plan() async => switch (_byHand ?? await _tryFolder()) {
    final byHand? => (package: null, byHand: byHand),
    null when _package == null => (package: null, byHand: ByHand.noPackage),
    null => (package: _package, byHand: null),
  };

  ByHand? get _byHand {
    final path = '${_program.path.replaceAll(r'\', '/')}/';
    if (_isDevelopment || RegExp('/build/(windows|linux)/').hasMatch(path)) {
      return ByHand.development;
    }
    const markers = {'APPIMAGE', 'FLATPAK_ID', 'SNAP'};
    final isManaged = Platform.isWindows
        ? RegExp(
            '/(scoop/apps|chocolatey|winget/packages|windowsapps)/',
            caseSensitive: false,
          ).hasMatch(path)
        : RegExp('^/(usr(?!/local/)|nix|gnu|snap|app)/').hasMatch(path) ||
              markers.any(_environment.containsKey);
    return isManaged ? ByHand.store : null;
  }

  /// Whether the app may write there can only be found out by doing it.
  Future<ByHand?> _tryFolder() async {
    try {
      final isInUse = _swap.work.existsSync();
      await _swap.work.create();
      final file = File('${_swap.work.path}/try');
      await file.writeAsString('');
      await file.delete();
      // Another window may be downloading to it, or it has old files that could not be put back yet.
      if (!isInUse) await _swap.work.delete();
      return null;
    } on FileSystemException {
      return ByHand.folder;
    }
  }

  @override
  Future<File> placeFor(String package) async {
    // Another window may just be doing the same.
    if (!await _isAlone()) throw const UpdateException(UpdateProblem.otherWindow);
    await _share();
    _files = null;
    // After an update that stopped halfway, the old files in there are the only ones.
    if (_swap.isInterrupted && !await _swap.undo()) {
      throw const UpdateException(UpdateProblem.broken);
    }
    await _swap.clear();
    await _swap.work.create();
    return File('${_swap.work.path}/$package');
  }

  @override
  Future<void> prepare(File package, Version version) async {
    try {
      final files = await unpackPackage(
        _swap.work,
        package.uri.pathSegments.last,
        FileSwap.unpacked,
      );
      if (!files.contains(_program.uri.pathSegments.last)) {
        throw const UpdateException(UpdateProblem.wrongFile);
      }
      await package.delete();
      _files = files;
    } on FileSystemException {
      throw const UpdateException(UpdateProblem.notSaved);
    }
  }

  @override
  Future<bool> install() async {
    // The other window would go on with the files of the new version.
    if (!await _isAlone()) throw const UpdateException(UpdateProblem.otherWindow);
    try {
      await _swap.replace(_files!);
    } on FileSystemException {
      await _undo(UpdateProblem.notReplaced);
    }
    // The new version takes its own share.
    await _share();
    final Process next;
    try {
      next = await _launch(_program);
    } on ProcessException {
      await _undo(UpdateProblem.notStarted);
    }
    if (!await _isConfirmed(next)) {
      next.kill();
      await next.exitCode;
      // It may have been a moment too late to say so. Then the old files are gone.
      if (!_swap.isConfirmed) await _undo(UpdateProblem.notStarted);
    }
    _leave();
    return true;
  }

  Future<bool> _isConfirmed(Process next) async {
    var hasEnded = false;
    unawaited(next.exitCode.then((_) => hasEnded = true));
    final watch = Stopwatch()..start();
    while (!_swap.isConfirmed) {
      if (hasEnded || watch.elapsed > _patience) return false;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    return true;
  }

  Future<Never> _undo(UpdateProblem problem) async {
    final isRestored = await _swap.undo();
    await _share();
    throw UpdateException(isRestored ? problem : UpdateProblem.broken);
  }

  Future<void> _share() => _takeLock(FileLock.shared);

  /// Lets go of what tells other windows that this one is open. The app does so by ending.
  @visibleForTesting
  Future<void> close() async {
    await _lock?.close();
    _lock = null;
  }

  Future<bool> _isAlone() async {
    // Without that file there is no way to tell, which should not keep anybody from updating.
    if (await _takeLock(FileLock.exclusive) || _lock == null) return true;
    await _share();
    return false;
  }

  Future<bool> _takeLock(FileLock kind) async {
    try {
      final lock = _lock ??= await (await _lockFile.create(recursive: true))
          .open(mode: FileMode.append);
      try {
        await lock.unlock();
      } on FileSystemException {
        // It was not locked.
      }
      await lock.lock(kind);
      return true;
    } on FileSystemException {
      return false;
    }
  }
}
