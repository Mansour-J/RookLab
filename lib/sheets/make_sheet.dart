import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/widgets.dart' show basicLocaleListResolution;
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/sheets/paper.dart';
import 'package:rooklab/sheets/sheet.dart';
import 'package:rooklab/sheets/sheet_fonts.dart';
import 'package:rooklab/sheets/sheet_layout.dart';
import 'package:rooklab/sheets/sheet_page.dart';
import 'package:rooklab/sheets/sheet_pdf.dart';

/// Lays out a sheet for [paper], to show it or to write it as a PDF.
Future<List<SheetPage>> makeSheetPages(
  List<SheetEntry> entries,
  SheetOptions options, {
  required Paper paper,
  required SheetFonts fonts,
}) async {
  final l10n = lookupAppLocalizations(
    basicLocaleListResolution(
      PlatformDispatcher.instance.locales,
      AppLocalizations.supportedLocales,
    ),
  );
  List<SheetPage> layOut() =>
      layOutSheet(entries, options, paper: paper.size, fonts: fonts, l10n: l10n);

  final pages = layOut();
  if (fonts.missing.isEmpty) return pages;
  await fonts.draw();
  return layOut();
}

/// A sheet as a PDF. Writing many pages takes a while, so that happens away from the screen.
Future<Uint8List> makeSheetPdf(
  List<SheetEntry> entries,
  SheetOptions options, {
  required Paper paper,
}) async {
  final fonts = await SheetFonts.load();
  final pages = await makeSheetPages(entries, options, paper: paper, fonts: fonts);
  final title = options.header.trim();
  return Isolate.run(() => writeSheet(pages, fonts: fonts, title: title.isEmpty ? null : title));
}
