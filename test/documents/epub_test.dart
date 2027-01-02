import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:archive/archive.dart' hide ZLibEncoder;
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/documents/document.dart';
import 'package:rooklab/documents/documents.dart';
import 'package:rooklab/documents/epub/epub_file.dart';
import 'package:rooklab/documents/picture_size.dart';
import 'package:rooklab/documents/text_document.dart';

import '../support/epub_books.dart';

late Directory _folder;

Future<TextDocument> _open(Uint8List bytes) async {
  final file = File('${_folder.path}/Büch ♞.epub')..writeAsBytesSync(bytes);
  final document = await openDocument(file.path, DocumentFormat.epub);
  addTearDown(document.close);
  return document as TextDocument;
}

/// The blocks of a book with one chapter.
Future<List<Block>> _read(
  String body, {
  String css = '',
  Map<String, Uint8List> files = const {},
}) async {
  final document = await _open(makeEpub(chapters: {'one.xhtml': body}, css: css, files: files));
  return [for (var page = 1; page <= document.length; page++) ...document.blocksOf(page)];
}

/// Shows blocks as short texts, so that one can see at a glance what was read.
String _show(Block block) => switch (block) {
  Paragraph(:final words, :final heading, :final indent, :final marker, :final isCentred) => [
    if (heading > 0) 'h$heading ',
    if (isCentred) 'centre ',
    '>' * indent,
    ?marker,
    _inline(words),
  ].join(),
  PictureBlock(:final name, :final description) => 'picture $name ${description ?? ''}'.trim(),
  BoardBlock(:final fen) => 'board $fen',
  TableBlock(:final rows) => rows.map((row) => row.map(_inline).join(' | ')).join(' / '),
  RuleBlock() => '---',
};

String _inline(List<Words> words) => [
  for (final (:text, :isBold, :isItalic, :isRaised, :link, :picture) in words)
    [
      if (isBold) '*',
      if (isItalic) '_',
      if (isRaised) '^',
      if (link != null) '[$link]',
      if (picture != null) '{$picture}',
      text,
    ].join(),
].join('·');

Matcher _fails(DocumentProblem problem) =>
    throwsA(isA<DocumentException>().having((it) => it.problem, 'problem', problem));

void main() {
  setUp(() {
    _folder = Directory.systemTemp.createTempSync('rooklab_test_');
    addTearDown(() => _folder.deleteSync(recursive: true));
  });

  group('the text', () {
    Future<void> shows(String body, List<String> blocks, {String css = ''}) async =>
        expect((await _read(body, css: css)).map(_show), blocks);

    test('has headings, paragraphs, emphasis and lines', () async {
      await shows(
        '<h1>Kings</h1><p>The <b>king</b> is an <i>active</i>\n  piece&nbsp;in the\tending<sup>2</sup>. </p>'
        '<hr/><div>Loose <span>words</span><p>A paragraph in it</p> and after it</div>',
        [
          'h1 Kings',
          'The ·*king· is an ·_active· piece\u00A0in the ending·^2·.',
          '---',
          'Loose words',
          'A paragraph in it',
          'and after it',
        ],
      );
    });

    test('has lists in lists, quotations and definitions', () async {
      await shows(
        '<ul><li>One</li><li><p>Two</p><p>More</p><ol start="3"><li>Inner</li><li>Next</li></ol></li></ul>'
        '<blockquote>Quoted</blockquote><dl><dt>Zugzwang</dt><dd>Having to move</dd></dl>',
        [
          '>•One',
          '>•Two',
          '>More',
          '>>3.Inner',
          '>>4.Next',
          '>Quoted',
          '*Zugzwang',
          '>Having to move',
        ],
      );
    });

    test('has lines as they were written where the book wants that', () async {
      await shows('<pre>1. e4  e5\n2. Nf3</pre><p><br/>White<br/>Black<br/></p>', [
        '1. e4  e5\n2. Nf3',
        'White\nBlack',
      ]);
    });

    test('looks as the style sheet says', () async {
      await shows(
        '<p class="title">Rooks</p><p class="T2">Files</p><p class="calibre3 move">1. e4</p>'
        '<p style="text-align: center">***</p><p class="gone">Secret</p><p>A <span class="move">move</span></p>'
        '<p class="title"><span class="normal">Not</span> bold</p>',
        ['h2 *Rooks', 'h3 Files', '*1. e4', 'centre ***', 'A ·*move', 'h2 Not·* bold'],
        css: '''
          /* .move { display: none } */
          .title, h7 { font-size: 200%; font-weight: bold !important }
          p.t2 { font-size: 1.3em; color: red }
          .move { font-weight: 700 }
          .gone { display: none }
          .normal { font-weight: normal }
          @media print { p { display: none } }
        ''',
      );
    });

    test('has simple tables, and nothing in a table that is only there for the layout', () async {
      await shows(
        '<table><tr><th>Name</th><th>Score</th></tr><tr><td>Anna</td><td>3</td></tr></table>'
        '<table><tr><td>Alone</td></tr></table>'
        '<table><tr><td><p>One</p><p>Two</p></td><td>Three</td></tr></table>',
        ['*Name | *Score / Anna | 3', 'Alone', 'One', 'Two', 'Three'],
      );
    });

    test('has nothing that could do something', () async {
      await shows(
        '<script src="a.js"/><script>alert(1)</script><style>p {}</style><iframe src="https://example.com">x</iframe>'
        '<p hidden="">Hidden</p><p><a id="empty"/>Seen <a href="https://example.com">outside</a>'
        '<img src="https://example.com/a.png"/></p>',
        ['Seen outside'],
      );
    });

    test('stands everything that is not as it should be', () async {
      await shows('<p>Not closed<p>Nor <b>this', ['Not closed', 'Nor ·*this']);
      final deep = '<div>' * 3000;
      expect(await _read('<p>Before</p>$deep<p>Deep</p>'), hasLength(1));
      // A paragraph without an end is cut between two words.
      final long = await _read('<p>${'pawn ' * 5000}</p>');
      expect(long, hasLength(greaterThan(5)));
      expect(long.map((it) => (it as Paragraph).text).join(' ').split(' '), hasLength(5000));
      expect(await _read('<p>${'x' * 9000}</p>'), hasLength(3));
    });
  });

  group('pictures', () {
    test('are blocks, and small ones are between the words', () async {
      final blocks = await _read(
        '<p>Before <img src="board%201.png" alt="White wins"/> after</p>'
        '<p>1. <img src="../OEBPS/knight.png" alt="N"/>f3</p>'
        '<svg><image width="10" xlink:href="board 1.png"/></svg><p><img src="none.png"/></p>',
        files: {'board 1.png': makePng(300, 300), 'knight.png': makePng(20, 24)},
      );
      expect(blocks.map(_show), [
        'Before',
        'picture OEBPS/board 1.png White wins',
        'after',
        '1. ·{OEBPS/knight.png}N·f3',
        'picture OEBPS/board 1.png',
        'picture OEBPS/none.png',
      ]);
    });

    test('can be looked at for diagrams', () async {
      final document = await _open(
        makeEpub(
          chapters: {
            'a.xhtml': '<p><img src="a.png"/><img src="bad.png"/><img src="text.txt"/></p>',
          },
          files: {
            'a.png': makePng(64, 48),
            'bad.png': Uint8List.fromList([...makePng(64, 64).take(40), 1, 2, 3]),
            'text.txt': utf8.encode('No picture'),
          },
          cover: 'a.png',
        ),
      );
      final pictures = await document.picturesOf(1).toList();
      expect(pictures.map((it) => it?.width), [64, null, null]);
      expect(pictures.first!.height, 48);
      expect(document.cover, 'OEBPS/a.png');
      // Twice, because the first time must not use it up.
      expect(document.pictureFile('OEBPS/a.png'), document.pictureFile('OEBPS/a.png'));
      expect(await drawCover(document), isNotNull);
      await document.close();
      await document.close();
      expect(document.pictureFile('OEBPS/a.png'), isNull);
    });

    test('have their size at the start of the file', () {
      Uint8List bytes(List<Object> parts) => Uint8List.fromList([
        for (final part in parts)
          if (part is String) ...part.codeUnits else part as int,
      ]);
      expect(sizeOfPicture(makePng(7, 9)), const Size(7, 9));
      expect(sizeOfPicture(bytes(['GIF89a', 7, 0, 9, 1])), const Size(7, 265));
      expect(
        sizeOfPicture(bytes(['BM', ...List.filled(16, 0), 7, 0, 0, 0, 0xF7, 255, 255, 255])),
        const Size(7, 9),
      );
      expect(
        sizeOfPicture(bytes(['RIFF', 0, 0, 0, 0, 'WEBPVP8 ', ...List.filled(10, 0), 7, 0, 9, 0])),
        const Size(7, 9),
      );
      expect(
        sizeOfPicture(bytes(['RIFF', 0, 0, 0, 0, 'WEBPVP8L', 0, 0, 0, 0, 47, 6, 0, 2, 0])),
        const Size(7, 9),
      );
      expect(
        sizeOfPicture(
          bytes(['RIFF', 0, 0, 0, 0, 'WEBPVP8X', ...List.filled(8, 0), 6, 0, 0, 8, 0, 0]),
        ),
        const Size(7, 9),
      );
      expect(sizeOfPicture(bytes(['RIFF', 0, 0, 0, 0, 'WEBPVP9 '])), isNull);

      final frame = [255, 255, 0xC2, 0, 11, 8, 0, 9, 0, 7];
      List<Object> exif(String order, List<int> offset, List<int> entry) => [
        ...[255, 0xE1, 0, 36, 'Exif', 0, 0, order, 0, 42, ...offset, ...entry],
        ...List.filled(8, 0),
      ];
      expect(sizeOfPicture(bytes([255, 0xD8, 255, 0xC4, 0, 4, 1, 2, ...frame])), const Size(7, 9));
      expect(
        sizeOfPicture(
          bytes([
            ...[255, 0xD8],
            ...exif('MM', [0, 0, 0, 8], [0, 1, 1, 0x12, 0, 3, 0, 0, 0, 1, 0, 6]),
            ...frame,
          ]),
        ),
        const Size(9, 7),
      );
      expect(
        sizeOfPicture(
          bytes([
            ...[255, 0xD8],
            ...exif('II', [8, 0, 0, 0], [1, 0, 0x12, 1, 3, 0, 1, 0, 0, 0, 1, 0]),
            ...frame,
          ]),
        ),
        const Size(7, 9),
      );
      expect(sizeOfPicture(bytes([255, 0xD8, 1])), isNull);
      expect(sizeOfPicture(bytes([255, 0xD8, 255, 0xC4, 0, 2])), isNull);
      expect(sizeOfPicture(bytes(['text'])), isNull);
      // A small file with a picture that would need gigabytes.
      final monster = makePng(1, 1)..setRange(16, 24, [0, 1, 0, 0, 0, 1, 0, 0]);
      expect(sizeOfPicture(monster), isNull);
    });
  });

  group('a diagram in a font for chess', () {
    const fen = 'r1bqkbnr/pppp1ppp/2n5/1B2p3/4P3/5N2/PPPP1PPP/RNBQK2R';
    const rows = [
      't+vWlVmT',
      'OoOo+oOo',
      ' +m+ + +',
      '+b+ O + ',
      ' + +p+ +',
      '+ + +n+ ',
      'pPpP PpP',
      'RnBqK +r', //
    ];
    Future<void> isBoard(String body) async => expect(
      (await _read('<p>Look:</p>$body<p>White has won.</p>')).map(_show),
      ['Look:', 'board $fen', 'White has won.'],
    );

    test('is a board', () async {
      await isBoard('<pre>${rows.join('\n')}</pre>');
      await isBoard('<p>${rows.join('<br/>')}</p>');
      await isBoard([for (final row in rows) '<p class="chess">$row</p>'].join());
      await isBoard(
        '<p>${['1222222223', for (final row in rows) '4${row.replaceAll(' ', '\u00A0')}5', '7ÈÉÊËÌÍÎÏ9'].join('<br/>')}</p>',
      );
    });

    test('is not any other text of eight lines', () async {
      final blocks = await _read(
        '${[for (final row in rows.reversed) '<p>$row</p>'].join()}<p>${List.filled(8, 'Nxe4 was').join('<br/>')}</p>'
        '<p>${List.filled(8, ' + + + +').join('<br/>')}</p>',
      );
      expect(blocks.whereType<BoardBlock>(), isEmpty);
      expect(blocks, hasLength(10));
    });
  });

  group('the book', () {
    String paragraphs(int count) =>
        [for (var i = 0; i < count; i++) '<p id="p$i">${'pawn ' * 60}</p>'].join();

    test('has pages, contents and links that lead to them', () async {
      final document = await _open(
        makeEpub(
          title: 'Kings &amp; pawns',
          chapters: {
            'one.xhtml':
                '${paragraphs(20)}<p><a href="two%20b.xhtml#p15">Later</a> <a href="#p0">Back</a></p>',
            'two b.xhtml': '<h2>Two</h2>${paragraphs(20)}',
            'empty.xhtml': '<p> </p>',
          },
          contents:
              '<li><a href="one.xhtml">One</a><ol><li><a href="one.xhtml#p10">In the  middle</a></li></ol></li>'
              '<li><span>No link</span></li><li><a href="two%20b.xhtml">Two</a></li>'
              '<li><a href="gone.xhtml">Gone</a></li><li><a href="empty.xhtml">Empty</a></li>',
        ),
      );
      expect(document.title, 'Kings & pawns');
      expect(document.length, 8);
      expect(document.chapters, [
        (title: 'One', page: 1, depth: 0),
        (title: 'In the middle', page: 2, depth: 1),
        (title: 'Two', page: 5, depth: 0),
        (title: 'Empty', page: 8, depth: 0),
      ]);
      final links = (document.blocksOf(4).last as Paragraph).words;
      expect(document.pageOfLink(links.first.link!), 7);
      expect(document.pageOfLink(links.last.link!), 1);
      expect(document.pageOfLink('OEBPS/gone.xhtml'), isNull);
    });

    test('has the contents of an older book', () async {
      final document = await _open(
        makeEpub(
          chapters: {'one.xhtml': paragraphs(20), 'two.xhtml': '<p>Two</p>'},
          olderContents:
              '<navPoint id="a"><navLabel><text>One</text></navLabel><content src="one.xhtml"/>'
              '<navPoint id="b"><navLabel><text>Middle</text></navLabel><content src="one.xhtml#p10"/></navPoint>'
              '</navPoint><navPoint id="c"><navLabel><text>Two</text></navLabel><content src="two.xhtml"/></navPoint>',
        ),
      );
      expect(document.chapters, [
        (title: 'One', page: 1, depth: 0),
        (title: 'Middle', page: 2, depth: 1),
        (title: 'Two', page: 5, depth: 0),
      ]);
    });

    test('a heading is not alone at the end of a page', () async {
      final document = await _open(
        makeEpub(chapters: {'a.xhtml': '${paragraphs(4)}<h2>New</h2>${paragraphs(2)}'}),
      );
      expect(_show(document.blocksOf(2).first), 'h2 New');
    });

    test('can be written in other alphabets', () async {
      Future<String> read(List<int> chapter) async {
        final archive = ZipDecoder().decodeBytes(makeEpub(chapters: {'a.xhtml': '<p/>'}));
        final changed = Archive();
        for (final file in archive.files) {
          final isChapter = file.name.endsWith('a.xhtml');
          changed.add(ArchiveFile.bytes(file.name, isChapter ? chapter : file.content));
        }
        final document = await _open(ZipEncoder().encodeBytes(changed));
        final text = _show(document.blocksOf(1).single);
        await document.close();
        return text;
      }

      const page = '<body><p>Zwölf Züge</p></body>';
      List<int> utf16(List<int> Function(int unit) write) => [
        for (final unit in '\uFEFF$page'.codeUnits) ...write(unit),
      ];
      expect(await read(utf16((it) => [it & 255, it >> 8])), 'Zwölf Züge');
      expect(await read(utf16((it) => [it >> 8, it & 255])), 'Zwölf Züge');
      expect(
        await read(latin1.encode('<?xml version="1.0" encoding="ISO-8859-1"?>$page')),
        'Zwölf Züge',
      );
    });

    test('says if it is locked, and not if only its fonts are', () async {
      String locked(String name) =>
          '<encryption><enc:EncryptedData><enc:CipherData><enc:CipherReference URI="$name"/></enc:CipherData>'
          '</enc:EncryptedData></encryption>';
      final font = makeEpub(
        chapters: {'a.xhtml': '<p>Free</p>'},
        about: {'META-INF/encryption.xml': locked('OEBPS/font.otf')},
      );
      expect((await _open(font)).length, 1);
      final book = makeEpub(
        chapters: {'a.xhtml': '<p>Free</p>'},
        about: {'META-INF/encryption.xml': locked('OEBPS/a.xhtml')},
      );
      await expectLater(_open(book), _fails(DocumentProblem.isLocked));
    });

    test('never unpacks more than a book needs, whatever it says about itself', () async {
      const mega = 1024 * 1024;
      // Half a gigabyte of spaces, which is half a megabyte when it is packed.
      final packed = BytesBuilder();
      final packer = ZLibEncoder(
        raw: true,
        level: 1,
      ).startChunkedConversion(ByteConversionSink.withCallback(packed.add));
      final spaces = Uint8List(mega)..fillRange(0, mega, 0x20);
      for (var i = 0; i < 512; i++) {
        packer.add(spaces);
      }
      packer.close();
      final bomb = packed.takeBytes();
      for (final says in [0, 1000, 48 * mega, 48 * mega + 1, 512 * mega, 0xFFFFFFFF]) {
        final file = File('${_folder.path}/bomb.zip')
          ..writeAsBytesSync(zipOf('a.xhtml', bomb, says: says));
        final before = ProcessInfo.maxRss;
        final epub = EpubFile.open(file.path);
        expect(epub.has('a.xhtml'), isTrue);
        expect(epub.read('a.xhtml'), isNull, reason: 'It says that it has $says bytes');
        epub.close();
        // The buffer grows by doubling, so for a moment there are two of them.
        expect(ProcessInfo.maxRss - before, lessThan(200 * mega), reason: '$says');
      }
      // What it says is true here, but no ePub is packed in this way.
      final file = File('${_folder.path}/other.zip')
        ..writeAsBytesSync(zipOf('a.xhtml', utf8.encode('BZh9'), says: 4, method: 12));
      final epub = EpubFile.open(file.path);
      expect(epub.read('a.xhtml'), isNull);
      epub.close();
    });

    test('says if it is damaged', () async {
      final good = makeEpub(chapters: {'a.xhtml': '<p>Good</p>'});
      for (final bytes in [
        Uint8List.sublistView(good, 0, good.length ~/ 2),
        Uint8List.fromList('PK\x03\x04 and nothing else'.codeUnits),
        makeEpub(chapters: {}),
        makeEpub(chapters: {'a.xhtml': '<p/>'}),
        ZipEncoder().encodeBytes(Archive()..add(ArchiveFile.string('notes.txt', 'No book'))),
      ]) {
        await expectLater(_open(bytes), _fails(DocumentProblem.damaged));
      }
    });
  });
}
