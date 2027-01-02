import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:rooklab/documents/document.dart';

/// The files in an ePub, which is a zip file. Nothing in it is ever written anywhere.
final class EpubFile {
  EpubFile._(this._input, this._files);

  factory EpubFile.open(String path) {
    InputFileStream? input;
    try {
      input = InputFileStream(path);
      final files = <String, ArchiveFile>{
        for (final file in ZipDecoder().decodeStream(input).files)
          if (file.isFile && !file.isSymbolicLink) file.name.toLowerCase(): file,
      };
      return EpubFile._(input, files);
    } on Exception {
      input?.closeSync();
      throw const DocumentException(DocumentProblem.damaged);
    }
  }

  final InputFileStream _input;

  /// By their names in small letters, because some programs write them differently in different places.
  final Map<String, ArchiveFile> _files;

  /// Far more than any chapter or picture has. A zip file of a few kilobytes can have gigabytes in it.
  static const _maxSize = 48 * 1024 * 1024;

  bool has(String name) => _files.containsKey(name.toLowerCase());

  /// The only ways to pack a file that an ePub may use. Others may ask for as much memory as they like before there is
  /// anything to count.
  static const _packings = {CompressionType.none, CompressionType.deflate};

  /// Null if it is not there, damaged, or too large. `archive` counts while it unpacks, and stops when a file has more
  /// than it says that it has.
  Uint8List? read(String name) {
    final file = _files[name.toLowerCase()];
    if (file == null || file.size > _maxSize || !_packings.contains(file.compression)) return null;
    try {
      final bytes = OutputMemoryStream();
      file.decompress(bytes);
      return bytes.getBytes();
    } on Exception {
      return null;
    }
  }

  String? readText(String name) {
    final bytes = read(name);
    if (bytes == null) return null;
    switch (bytes) {
      case [0xFF, 0xFE, ...]:
        return _utf16(bytes, Endian.little);
      case [0xFE, 0xFF, ...]:
        return _utf16(bytes, Endian.big);
    }
    final start = latin1.decode(Uint8List.sublistView(bytes, 0, bytes.length.clamp(0, 200)));
    final isLatin = RegExp('encoding=["\'](iso-8859-1|windows-1252)', caseSensitive: false);
    return isLatin.hasMatch(start)
        ? latin1.decode(bytes)
        : utf8.decode(bytes, allowMalformed: true);
  }

  static String _utf16(Uint8List bytes, Endian order) {
    final data = ByteData.sublistView(bytes);
    return String.fromCharCodes([
      for (var at = 2; at + 1 < bytes.length; at += 2) data.getUint16(at, order),
    ]);
  }

  void close() => _input.closeSync();
}

/// The name of the file in the ePub to which [link] leads from the file [from], with what comes after a `#` if there is
/// anything. Null if it leads to the internet.
String? followLink(String link, {required String from}) {
  final [target, ...anchor] = link.trim().split('#');
  if (RegExp(r'^([a-zA-Z][\w+.-]*:|//)').hasMatch(target)) return null;
  var path = target;
  try {
    path = Uri.decodeFull(target);
  } on ArgumentError {
    // It has a % that means nothing else.
  }
  final folder = from.split('/')..removeLast();
  final parts = path.isEmpty ? from.split('/') : [if (!path.startsWith('/')) ...folder];
  for (final part in path.split('/')) {
    if (part == '..') {
      if (parts.isNotEmpty) parts.removeLast();
    } else if (part.isNotEmpty && part != '.') {
      parts.add(part);
    }
  }
  return [parts.join('/'), if (anchor.isNotEmpty) anchor.join('#')].join('#');
}
