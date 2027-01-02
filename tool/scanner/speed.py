"""Measures how long lib/scanner needs for pictures, compiled as it is in the app.

    python tool/scanner/speed.py <folder for the work> [pictures]

A program without Flutter does not have dart:ui. So this takes copies of the files that matter, with an Offset of their
own, and compiles these.
"""

import json
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image

from artwork import REPOSITORY

OFFSET = """
import 'dart:math' as math;

class Offset {
  const Offset(this.dx, this.dy);
  final double dx, dy;
  double get distance => math.sqrt(dx * dx + dy * dy);
  Offset operator +(Offset other) => Offset(dx + other.dx, dy + other.dy);
  Offset operator -(Offset other) => Offset(dx - other.dx, dy - other.dy);
  Offset operator *(double by) => Offset(dx * by, dy * by);
  Offset operator /(double by) => Offset(dx / by, dy / by);
}
"""

PICTURE = """
import 'dart:typed_data';

class Picture {
  Picture({required this.width, required this.height, required this.pixels});
  final int width, height;
  final Uint8List pixels;
}
"""

MAIN = """
import 'dart:convert';
import 'dart:io';
import 'eyes.dart';
import 'picture.dart';

void main(List<String> arguments) {
  final folder = arguments.single;
  final watch = Stopwatch()..start();
  final eyes = Eyes.read(File('$folder/eyes.bin').readAsBytesSync().buffer.asByteData());
  print('opened in ${watch.elapsedMilliseconds} ms');
  for (final it in jsonDecode(File('$folder/pictures.json').readAsStringSync()) as List) {
    final pixels = File('$folder/${it['file']}').readAsBytesSync();
    final times = <int>[];
    var boards = 0;
    for (var i = 0; i < 7; i++) {
      watch.reset();
      final picture = Picture(width: it['width'] as int, height: it['height'] as int, pixels: pixels);
      boards = eyes.look(picture).length;
      times.add(watch.elapsedMilliseconds);
    }
    final first = times.first;
    times.sort();
    print('${it['name']}: ${it['width']}x${it['height']}, $boards boards, ${times[3]} ms, the first time $first ms');
  }
}
"""


def main(work, pictures):
    folder = Path(work) / 'speed'
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    for name in ('eyes', 'found_board', 'network', 'pixels', 'understand'):
        text = (REPOSITORY / f'lib/scanner/{name}.dart').read_text('utf-8')
        text = text.replace("import 'dart:ui' show Offset;", "import 'offset.dart';")
        (folder / f'{name}.dart').write_text(text.replace('package:rooklab/scanner/', ''), 'utf-8')
    for name, text in [('offset', OFFSET), ('picture', PICTURE), ('main', MAIN)]:
        (folder / f'{name}.dart').write_text(text, 'utf-8')
    shutil.copy(REPOSITORY / 'assets/scanner/eyes.bin', folder)

    found = []
    for index, path in enumerate(pictures):
        picture = Image.open(path).convert('RGBA')
        (folder / f'{index}.raw').write_bytes(picture.tobytes())
        found.append({'name': Path(path).name, 'file': f'{index}.raw', 'width': picture.width, 'height': picture.height})
    (folder / 'pictures.json').write_text(json.dumps(found), 'utf-8')

    dart, program = shutil.which('dart'), folder / 'speed.exe'
    packages = REPOSITORY / '.dart_tool/package_config.json'
    subprocess.run([dart, 'compile', 'exe', f'--packages={packages}', folder / 'main.dart', '-o', program], check=True)
    subprocess.run([program, folder], check=True)


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2:] or sorted((REPOSITORY / 'test/scanner/pictures').glob('*.webp')))
