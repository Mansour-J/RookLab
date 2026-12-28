import 'dart:async';
import 'dart:convert' show ChunkedConversionSink;
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/online/online_game.dart' show OnlineException, OnlineProblem;
import 'package:rooklab/online/web.dart';
import 'package:rooklab/updates/app_release.dart';
import 'package:rooklab/updates/update_installer.dart';

/// How large files are loaded. Tests replace it.
final fetchPackageProvider = Provider<FetchFile>((ref) => fetchFile);

sealed class UpdateStatus {
  const UpdateStatus();
}

/// Nobody has asked yet, or the question at the start of the app was not answered.
final class NotChecked extends UpdateStatus {
  const NotChecked();
}

final class CheckingForUpdate extends UpdateStatus {
  const CheckingForUpdate();
}

final class UpToDate extends UpdateStatus {
  const UpToDate();
}

/// There is a newer version.
sealed class UpdateFound extends UpdateStatus {
  const UpdateFound(this.release);

  final AppRelease release;
}

/// The user has to get it without the help of the app.
final class UpdateByHand extends UpdateFound {
  const UpdateByHand(super.release, this.reason);

  final ByHand reason;
}

/// It can be installed from here.
sealed class UpdateHere extends UpdateFound {
  const UpdateHere(super.release, this.package);

  final ReleasePackage package;
}

final class UpdateAvailable extends UpdateHere {
  const UpdateAvailable(super.release, super.package);
}

final class UpdateArriving extends UpdateHere {
  const UpdateArriving(super.release, super.package, this.received);

  /// In bytes.
  final int received;
}

/// It has arrived, and is being checked and unpacked.
final class UpdatePreparing extends UpdateHere {
  const UpdatePreparing(super.release, super.package);
}

final class UpdateReady extends UpdateHere {
  const UpdateReady(super.release, super.package, {this.isInstalling = false});

  final bool isInstalling;
}

final class UpdateFailed extends UpdateStatus {
  const UpdateFailed(this.problem, this.before);

  final UpdateProblem problem;

  /// Where to go on. Without a value, by asking for a new version again.
  final UpdateHere? before;
}

final updatesProvider = NotifierProvider<Updates, UpdateStatus>(Updates.new);

/// Whether the settings point at the button for the update, because the user has just asked for it.
final updateHintProvider = NotifierProvider<UpdateHint, bool>(UpdateHint.new);

class UpdateHint extends Notifier<bool> {
  @override
  bool build() => false;

  void show() => state = true;

  void hide() => state = false;
}

/// Looks for a newer version, and puts it in the place of this one. Only the look at the start of the app
/// happens by itself. Every other step needs the user.
class Updates extends Notifier<UpdateStatus> {
  StreamSubscription<int>? _arriving;

  /// What was cancelled may still have to let go of its file.
  Future<void>? _ending;

  UpdateInstaller get _installer => ref.read(updateInstallerProvider);

  @override
  UpdateStatus build() {
    ref.onDispose(() => unawaited(_arriving?.cancel()));
    return const NotChecked();
  }

  void _set(UpdateStatus status) {
    if (ref.mounted) state = status;
  }

  /// Asks whether there is something newer than the [installed] version.
  Future<void> check(String installed) async {
    if (state is CheckingForUpdate || state is UpdateArriving || state is UpdatePreparing) return;
    state = const CheckingForUpdate();
    try {
      _set(await _look(installed));
    } on Object catch (error) {
      _set(UpdateFailed(_problemOf(error, otherwise: UpdateProblem.siteFailed), null));
    }
  }

  /// Like [check], but nobody has asked for it. So nobody hears of it if it does not work, for example
  /// without the internet. Returns what it found, or null if there is nothing to tell.
  Future<UpdateFound?> lookQuietly(String installed) async {
    if (state is! NotChecked) return null;
    try {
      final found = await _look(installed);
      // The user may have asked meanwhile, and gets the answer to that.
      if (!ref.mounted || state is! NotChecked) return null;
      state = found;
      return found is UpdateFound ? found : null;
    } on Object {
      return null;
    }
  }

  Future<UpdateStatus> _look(String installed) async {
    final text = await ref.read(getTextProvider)(
      latestReleaseAddress,
      accept: 'application/vnd.github+json',
    );
    final release = readRelease(text);
    if (release == null || release.version.compareTo(Version.parse(installed)) <= 0) {
      return const UpToDate();
    }
    final plan = await _installer.plan();
    final package = release.packages[plan.package];
    return plan.byHand == null && package != null
        ? UpdateAvailable(release, package)
        : UpdateByHand(release, plan.byHand ?? ByHand.noPackage);
  }

  /// The first time, or again after it has failed.
  void download() {
    final now = switch (state) {
      UpdateFailed(:final before) => before,
      final now => now,
    };
    if (now is! UpdateAvailable) return;
    final UpdateAvailable(:release, :package) = now;
    state = UpdateArriving(release, package, 0);
    _arriving = _fetch(release, package).listen(
      (received) => _set(
        received < package.bytes
            ? UpdateArriving(release, package, received)
            : UpdatePreparing(release, package),
      ),
      onError: (Object error) {
        _arriving = null;
        _set(UpdateFailed(_problemOf(error, otherwise: UpdateProblem.notSaved), now));
      },
      onDone: () {
        // An error has been told already.
        if (_arriving == null) return;
        _arriving = null;
        _set(UpdateReady(release, package));
      },
      cancelOnError: true,
    );
  }

  void cancel() {
    if (state case UpdateArriving(:final release, :final package)) {
      // If it fails, there is nothing more to wait for either.
      _ending = _arriving?.cancel().catchError((_) {});
      _arriving = null;
      state = UpdateAvailable(release, package);
    }
  }

  /// Ends this version of the app and starts the new one, or lets the system take over. The first time, or
  /// again after it has failed.
  Future<void> install() async {
    final now = switch (state) {
      UpdateFailed(:final before) => before,
      final now => now,
    };
    if (now is! UpdateReady) return;
    final UpdateReady(:release, :package) = now;
    final ready = UpdateReady(release, package);
    state = UpdateReady(release, package, isInstalling: true);
    try {
      if (_installer.restarts) {
        // As if the user closed the window: whatever is not saved yet is saved now.
        final answer = await WidgetsBinding.instance.handleRequestAppExit();
        if (answer == AppExitResponse.cancel) {
          _set(ready);
          return;
        }
      }
      await _installer.install();
      _set(ready);
    } on Object catch (error) {
      _set(UpdateFailed(_problemOf(error, otherwise: UpdateProblem.refused), ready));
    }
  }

  /// Says how many bytes have arrived. Everything is ready when the stream ends.
  Stream<int> _fetch(AppRelease release, ReleasePackage package) async* {
    await _ending;
    final expected = await _checksumOf(release, package);
    final file = await _installer.placeFor(package.name);
    if (!await _isRight(file, package.bytes, expected)) {
      // Not `yield*`, which passes on errors without throwing them here.
      await for (final received in _write(package, expected, file)) {
        yield received;
      }
    }
    yield package.bytes;
    await _installer.prepare(file, release.version);
  }

  Future<String> _checksumOf(AppRelease release, ReleasePackage package) async {
    final list = release.packages[checksumsName];
    if (list == null) throw const UpdateException(UpdateProblem.oddAnswer);
    final checksums = readChecksums(await ref.read(getTextProvider)(list.address, accept: '*/*'));
    final checksum = checksums[package.name];
    if (checksum == null) throw const UpdateException(UpdateProblem.oddAnswer);
    // GitHub works out its own when a file is uploaded.
    if (package.sha256 != null && package.sha256 != checksum) {
      throw const UpdateException(UpdateProblem.wrongFile);
    }
    return checksum;
  }

  /// Whether it is there from an earlier attempt.
  Future<bool> _isRight(File file, int bytes, String expected) async =>
      file.existsSync() &&
      file.lengthSync() == bytes &&
      '${await sha256.bind(file.openRead()).first}' == expected;

  /// The file is only left there if it is complete and right.
  Stream<int> _write(ReleasePackage package, String expected, File file) async* {
    Digest? digest;
    final hash = sha256.startChunkedConversion(
      ChunkedConversionSink.withCallback((digests) => digest = digests.single),
    );
    final out = await file.open(mode: FileMode.write);
    var received = 0;
    var told = 0;
    var isRight = false;
    try {
      await for (final bytes in ref.read(fetchPackageProvider)(package.address)) {
        received += bytes.length;
        // Nobody can fill the disk by sending something else.
        if (received > package.bytes) throw const UpdateException(UpdateProblem.wrongFile);
        hash.add(bytes);
        await out.writeFrom(bytes);
        // Often enough for a bar that moves smoothly.
        if (received - told > package.bytes / 200 && received < package.bytes) {
          yield told = received;
        }
      }
      hash.close();
      isRight = received == package.bytes && '$digest' == expected;
      if (!isRight) throw const UpdateException(UpdateProblem.wrongFile);
    } finally {
      await out.close();
      if (!isRight) await file.delete();
    }
  }

  static UpdateProblem _problemOf(Object error, {required UpdateProblem otherwise}) =>
      switch (error) {
        UpdateException(:final problem) => problem,
        OnlineException(problem: OnlineProblem.notConnected) => UpdateProblem.notConnected,
        OnlineException() => UpdateProblem.siteFailed,
        FormatException() => UpdateProblem.oddAnswer,
        FileSystemException() => UpdateProblem.notSaved,
        PlatformException() => UpdateProblem.refused,
        _ => otherwise,
      };
}
