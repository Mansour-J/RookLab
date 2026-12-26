import 'dart:convert';

const _repository = 'Mansour-J/RookLab';

/// GitHub leaves out drafts and trial versions here.
final latestReleaseAddress = Uri.https('api.github.com', '/repos/$_repository/releases/latest');

/// The file of a release with the checksums of all the others.
const checksumsName = 'SHA256SUMS';

/// Three numbers. The text of a version cannot be compared: 1.10.0 is newer than 1.9.0.
class Version implements Comparable<Version> {
  const Version(this.major, this.minor, this.patch);

  /// Throws a [FormatException] for anything but `1.2.3`, so also for trial versions such as `1.2.3-beta`.
  factory Version.parse(String text) {
    final match = RegExp(r'^(\d{1,6})\.(\d{1,6})\.(\d{1,6})$').firstMatch(text);
    if (match == null) throw FormatException('Not a version', text);
    return Version(int.parse(match[1]!), int.parse(match[2]!), int.parse(match[3]!));
  }

  final int major;
  final int minor;
  final int patch;

  @override
  int compareTo(Version other) => major != other.major
      ? major.compareTo(other.major)
      : minor != other.minor
      ? minor.compareTo(other.minor)
      : patch.compareTo(other.patch);

  @override
  bool operator ==(Object other) => other is Version && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch);

  @override
  String toString() => '$major.$minor.$patch';
}

/// A file of a release.
typedef ReleasePackage = ({
  String name,
  Uri address,
  int bytes,

  /// What GitHub says, if it does.
  String? sha256,
});

/// A version of the app that was published.
class AppRelease {
  const AppRelease({required this.version, required this.notes, required this.packages});

  final Version version;

  /// What is new, as plain text.
  final String notes;

  /// The files by their names.
  final Map<String, ReleasePackage> packages;

  /// The page about it, for people.
  Uri get page => Uri.https('github.com', '/$_repository/releases/tag/v$version');
}

/// Nothing we publish comes near this.
const _largest = 1 << 30;

/// Reads the answer of [latestReleaseAddress]. Null if it is a draft or a trial version. Throws a
/// [FormatException] if it is anything else than expected, such as a file at another place.
AppRelease? readRelease(String text) {
  final Object? json = jsonDecode(text);
  if (json case {
    'tag_name': final String tag,
    'draft': final bool isDraft,
    'prerelease': final bool isTrial,
    'assets': final List<Object?> assets,
  }) {
    if (isDraft || isTrial) return null;
    if (!tag.startsWith('v')) throw FormatException('Not a version', tag);
    final version = Version.parse(tag.substring(1));
    final body = json['body'];
    return AppRelease(
      version: version,
      notes: body is String ? plainText(body) : '',
      packages: {
        for (final asset in assets)
          for (final package in [?_readPackage(asset, version)]) package.name: package,
      },
    );
  }
  throw const FormatException('Not a release');
}

ReleasePackage? _readPackage(Object? json, Version version) {
  if (json case {
    'name': final String name,
    'size': final int bytes,
    'browser_download_url': final String address,
  }) {
    // Still on its way to GitHub.
    if (json['state'] case final String state when state != 'uploaded') return null;
    final expected = Uri.https('github.com', '/$_repository/releases/download/v$version/$name');
    // The app never gets a program from anywhere else, whatever the answer says.
    if (address != '$expected') throw FormatException('A file at another place', address);
    if (bytes <= 0 || bytes > _largest) throw FormatException('An impossible size', '$bytes');
    final digest = json['digest'];
    return (
      name: name,
      address: expected,
      bytes: bytes,
      sha256: digest is String && digest.startsWith('sha256:')
          ? digest.substring('sha256:'.length).toLowerCase()
          : null,
    );
  }
  throw const FormatException('Not a file of a release');
}

/// Reads what `sha256sum` writes: the checksums by the names of the files. Throws a [FormatException] if
/// a line is anything else.
Map<String, String> readChecksums(String text) {
  final checksums = <String, String>{};
  for (final line in const LineSplitter().convert(text)) {
    if (line.trim().isEmpty) continue;
    final match = RegExp(r'^([0-9a-fA-F]{64}) [ *](\S+)$').firstMatch(line.trimRight());
    if (match == null) throw FormatException('Not a checksum', line);
    if (checksums.containsKey(match[2])) throw FormatException('Two checksums', line);
    checksums[match[2]!] = match[1]!.toLowerCase();
  }
  return checksums;
}

/// Characters that nobody can see. Some of them turn around the direction of the text after them.
final _invisible = RegExp(
  r'[\u0000-\u0008\u000b-\u001f\u007f-\u009f\u200b-\u200f\u2028-\u202e\u2060-\u206f\ufeff]',
);

const _longestNotes = 5000;

/// The text of [markdown], without its signs. It is only ever shown, never followed: a link becomes its
/// text.
String plainText(String markdown) {
  final lines = <String>[];
  var isParagraph = false;
  for (final raw in const LineSplitter().convert(markdown)) {
    final line = raw.replaceAll('\t', ' ').replaceAll(_invisible, '').trim();
    if (line.isEmpty) {
      isParagraph = false;
      continue;
    }
    final heading = RegExp(r'^#{1,6} +(.*?)#*$').firstMatch(line);
    final item = RegExp(r'^[-*+] +(.*)$').firstMatch(line);
    final text = _withoutSigns(heading?[1] ?? item?[1] ?? line).trim();
    if (text.isEmpty) continue;
    if (item != null) {
      lines.add('• $text');
    } else if (heading != null || !isParagraph || RegExp(r'^\d+[.)] ').hasMatch(line)) {
      lines.add(text);
    } else {
      // The lines in the changelog are short so that it can be edited.
      lines.last = '${lines.last} $text';
    }
    isParagraph = heading == null;
  }
  final text = lines.join('\n');
  if (text.length <= _longestNotes) return text;
  final end = text.lastIndexOf(RegExp(r'\s'), _longestNotes);
  return '${text.substring(0, end < 0 ? _longestNotes : end)} …';
}

String _withoutSigns(String text) => text
    .replaceAllMapped(RegExp(r'!?\[([^\]]*)\]\([^)]*\)'), (match) => match[1]!)
    .replaceAll(RegExp(r'\*\*|__|`'), '')
    .replaceAllMapped(RegExp(r'(?<![\w*])\*(?! )([^*]+)(?<! )\*(?![\w*])'), (match) => match[1]!);
