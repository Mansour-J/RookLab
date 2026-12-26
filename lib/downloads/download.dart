import 'dart:ffi' show Abi;

/// What a [Download] is for. They are listed in this order.
enum DownloadGroup {
  /// The engine and the bots.
  players,

  /// Collections of puzzles. Nothing in the app needs them, so nobody is asked for them.
  puzzles,
}

/// Something large that is not part of the app, and is downloaded when the user wants it.
enum Download {
  /// The engine, on computers. Phones do not let an app run a program that was downloaded, so there it is a
  /// part of the app, as it is on a Mac.
  stockfish('Stockfish', folder: 'stockfish-19'),

  /// The network of Maia, which plays like a person.
  maia('Maia', folder: 'maia3-5m'),

  // The puzzles of Lichess, made smaller by `tool/build_puzzle_files.py`. For a newer version, change the
  // folder and what [sourceOf] says. Whoever has the older one can go on with that until they update.
  puzzles100k(
    'Lichess 100K',
    folder: 'puzzles-small-2026-12',
    olderFolders: 'puzzles-small-',
    puzzles: 100000,
  ),
  puzzles1m(
    'Lichess 1M',
    folder: 'puzzles-medium-2026-12',
    olderFolders: 'puzzles-medium-',
    puzzles: 1000000,
  ),
  puzzlesAll(
    'Lichess 6M',
    folder: 'puzzles-all-2026-12',
    olderFolders: 'puzzles-all-',
    puzzles: 6217718,
  );

  const Download(this.name, {required this.folder, this.olderFolders, this.puzzles});

  /// The same in every language.
  final String name;

  /// Where it is kept. Has the version in it, so that a new one is not taken for the old one.
  final String folder;

  /// How the folders of all versions start. Null if older versions are of no use.
  final String? olderFolders;

  /// How many puzzles there are in it.
  final int? puzzles;

  DownloadGroup get group => puzzles == null ? DownloadGroup.players : DownloadGroup.puzzles;

  static Iterable<Download> of(DownloadGroup group) => values.where((it) => it.group == group);
}

/// Where a file comes from, and how to know that it is the right one.
typedef DownloadSource = ({
  Uri address,
  int bytes,
  String sha256,

  /// The path of the file that is needed, inside an archive. Null if it is the file itself.
  String? member,

  /// How large the [member] is, if the file is nothing but that, packed with gzip.
  int? unpackedBytes,
});

/// Null if there is none for this kind of computer.
DownloadSource? sourceOf(Download download, Abi abi) => switch (download) {
  // This is where it was in the last version of the app that had it inside.
  Download.maia => (
    address: Uri.https(
      'raw.githubusercontent.com',
      '/Mansour-J/RookLab/v1.1.0/assets/maia/maia3-5m.bin',
    ),
    bytes: 10193920,
    sha256: '3b7a3e727aee41af418c7e634e55952832d38a95288cccec5558fcad04106251',
    member: null,
    unpackedBytes: null,
  ),
  Download.puzzles100k => _puzzles(
    'small-2026-12',
    bytes: 5954617,
    unpackedBytes: 11825152,
    sha256: '26b27d17ce9bdc98d537e20b9215148736161d3b5df21a26011fe5582a7b8c24',
  ),
  Download.puzzles1m => _puzzles(
    'medium-2026-12',
    bytes: 55161608,
    unpackedBytes: 110473216,
    sha256: '2438f639f3750926ffedf4567993d371f0bed59e9971c92a5d3864969e1efa37',
  ),
  Download.puzzlesAll => _puzzles(
    'all-2026-12',
    bytes: 333711859,
    unpackedBytes: 670040064,
    sha256: '36b077dfb4856ee93eb1a7bf3389e39272515c3ff33887b46716a59be365d493',
  ),
  // The checksums are those of the release on GitHub.
  Download.stockfish => switch (abi) {
    Abi.windowsX64 => _stockfish(
      'windows-x86-64',
      isZip: true,
      bytes: 81431614,
      sha256: '3c8bf1f9ea66a09350a40df4f632288285ac206d99f33ab5842c408fc30b48a7',
    ),
    Abi.windowsArm64 => _stockfish(
      'windows-arm64',
      isZip: true,
      bytes: 80190536,
      sha256: '8372ad3f0d7276deb2c70f801f541ec7db463219fc6d9c7592864e542aa4f401',
    ),
    Abi.linuxX64 => _stockfish(
      'linux-x86-64',
      isZip: false,
      bytes: 81388977,
      sha256: '9defc0d4e55d49c65a6d042f3e571a39fcea499ade6dbe741b53b8c65e03611f',
    ),
    Abi.linuxArm64 => _stockfish(
      'linux-arm64',
      isZip: false,
      bytes: 80181250,
      sha256: 'fe26cfd1d9db4c8af3d21e24d9ff34cacb31c1f940085a7583da11796f2bac01',
    ),
    _ => null,
  },
};

/// The official program. The version is also in `tool/stockfish/bundle_macos.sh` and
/// THIRD_PARTY_NOTICES.md.
const stockfishVersion = '19';

DownloadSource _stockfish(
  String system, {
  required bool isZip,
  required int bytes,
  required String sha256,
}) {
  final name = 'stockfish-$system-universal';
  return (
    address: Uri.https(
      'github.com',
      '/official-stockfish/Stockfish/releases/download/sf_$stockfishVersion/'
          '$name${isZip ? '.zip' : '.tar.gz'}',
    ),
    bytes: bytes,
    sha256: sha256,
    member: 'stockfish/$name${isZip ? '.exe' : ''}',
    unpackedBytes: null,
  );
}

/// The files are kept with a release of their own, because they do not change with the app.
DownloadSource _puzzles(
  String version, {
  required int bytes,
  required int unpackedBytes,
  required String sha256,
}) => (
  address: Uri.https(
    'github.com',
    '/Mansour-J/RookLab/releases/download/puzzles-2026-12/rooklab-puzzles-$version.db.gz',
  ),
  bytes: bytes,
  sha256: sha256,
  member: 'puzzles.db',
  unpackedBytes: unpackedBytes,
);
