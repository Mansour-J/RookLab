import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/statistics/log_line.dart';
import 'package:rooklab/updates/update_installer.dart';

void main() {
  LogLine site(int? status, {String address = 'https://lichess.org/api/games/user/ada'}) =>
      LogLine.site(Uri.parse(address), status: status, time: const Duration(milliseconds: 250));

  test('there is a way to write every kind of line', () {
    final lines = [
      LogLine.start(const Duration(milliseconds: 900)),
      LogLine.start(const Duration(seconds: 10)),
      LogLine.hide(),
      LogLine.show(),
      LogLine.freeze(build: const Duration(seconds: 2), draw: const Duration(milliseconds: 3)),
      LogLine.lowMemory(),
      LogLine.engineStart(),
      LogLine.engineReady(threads: 4, memory: 64),
      LogLine.maiaStart(),
      LogLine.maiaReady(),
      LogLine.analysisStart(3),
      LogLine.analysisEnd(),
      LogLine.downloadStart(Download.maia),
      LogLine.downloadEnd(Download.maia),
      LogLine.downloadCancel(Download.maia),
      LogLine.downloadFail(Download.maia, DownloadProblem.noRoom, received: 3999999),
      LogLine.interruption(),
      LogLine.update(UpdateStep.byHand),
      LogLine.updateFail(UpdateProblem.refused),
      site(200),
      site(429),
      site(null),
    ];
    expect([for (final line in lines) line.kind], LineKind.values);
    for (final line in lines) {
      expect(line.facts.keys, [
        for (final fact in line.kind.facts) fact.key,
      ], skip: line == lines.last);
    }
    expect(lines[4].facts, {'build_milliseconds': 2000, 'draw_milliseconds': 3});
    expect(lines[15].facts, {'download': 'maia', 'problem': 'no_room', 'megabytes': 3});
  });

  test('a site is named, and never the address, which can have a player in it', () {
    expect(site(200).facts, {'site': 'lichess', 'status': 200, 'milliseconds': 250});
    expect(site(null).facts, {'site': 'lichess', 'milliseconds': 250});
    final sites = {
      'https://api.chess.com/pub/player/ada': 'chess_com',
      'https://images.chesscomfiles.com/ada.png': 'chess_com',
      'https://github.com/Mansour-J/RookLab': 'github',
      'https://rooklab.mansour.co.nz/': 'rooklab',
      'https://notlichess.org/': 'other',
    };
    sites.forEach((address, name) {
      expect(site(200, address: address).facts['site'], name);
    });
  });

  test('only what somebody has to look at is trouble', () {
    expect(
      {
        for (final status in [200, 302, 404, 410, null, 400, 403, 429, 500])
          status: site(status).kind.level.isTrouble,
      },
      {
        for (final status in [200, 302, 404, 410, null]) status: false,
        for (final status in [400, 403, 429, 500]) status: true,
      },
    );
  });
}
