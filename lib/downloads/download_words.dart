import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/l10n/app_localizations.dart';

extension DownloadWords on Download {
  /// What it is for.
  String purpose(AppLocalizations l10n) => switch (this) {
    Download.stockfish => l10n.aboutStockfishDownload,
    Download.maia => l10n.aboutMaiaDownload,
  };
}

extension DownloadProblemWords on DownloadProblem {
  String inWords(AppLocalizations l10n) => switch (this) {
    DownloadProblem.notConnected => l10n.downloadNotConnected,
    DownloadProblem.siteFailed => l10n.downloadSiteFailed,
    DownloadProblem.wrongFile => l10n.downloadWrongFile,
    DownloadProblem.notSaved => l10n.downloadNotSaved,
  };
}

/// In megabytes, as computers show them.
String megabytes(int bytes) => (bytes / (1 << 20)).round().toString();
