import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/updates/app_release.dart';
import 'package:rooklab/updates/update_installer.dart';

import '../support/files.dart';

void main() {
  test('nothing is replaced in a build of one\'s own', () async {
    useTemporaryFolder();
    final installer = await UpdateInstaller.forThisDevice();
    // On a Mac no app can replace itself.
    final byHand = Platform.isMacOS ? ByHand.system : ByHand.development;
    expect(await installer.plan(), (package: null, byHand: byHand));
    expect(installer.restarts, !Platform.isMacOS);
  });

  test('where the system does not allow it, there is only the page', () async {
    const installer = NoInstaller();
    await installer.start();
    await installer.confirm();
    expect(await installer.plan(), (package: null, byHand: ByHand.system));
    expect(installer.restarts, isFalse);
    expect(() => installer.placeFor('RookLab-macos.zip'), throwsUnsupportedError);
    expect(
      () => installer.prepare(File('RookLab-macos.zip'), const Version(9, 0, 0)),
      throwsUnsupportedError,
    );
    expect(installer.install, throwsUnsupportedError);
  });

  test('a report of an error says what the problem was', () {
    expect('${const UpdateException(UpdateProblem.notSaved)}', contains('notSaved'));
  });
}
