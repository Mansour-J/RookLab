import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/l10n/app_localizations.dart';

extension DownloadWords on Download {
  /// What it is for.
  String purpose(AppLocalizations l10n) => switch (this) {
    Download.stockfish => l10n.aboutStockfishDownload,
    Download.maia => l10n.aboutMaiaDownload,
    Download.puzzles100k => l10n.aboutSmallCollection,
    Download.puzzles1m => l10n.aboutMediumCollection,
    Download.puzzlesAll => l10n.aboutWholeCollection,
  };
}

extension DownloadProblemWords on DownloadProblem {
  String inWords(AppLocalizations l10n) => switch (this) {
    DownloadProblem.notConnected => l10n.downloadNotConnected,
    DownloadProblem.siteFailed => l10n.downloadSiteFailed,
    DownloadProblem.wrongFile => l10n.downloadWrongFile,
    DownloadProblem.noRoom => l10n.downloadNoRoom,
    DownloadProblem.notSaved => l10n.downloadNotSaved,
    DownloadProblem.appClosed => l10n.downloadAppClosed,
  };
}

/// In megabytes, as computers show them.
String megabytes(int bytes) => (bytes / (1 << 20)).round().toString();
