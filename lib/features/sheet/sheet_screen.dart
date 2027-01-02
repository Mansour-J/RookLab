import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/annotations.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/design/setting_title.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/game_title.dart';
import 'package:rooklab/sheets/make_sheet.dart';
import 'package:rooklab/sheets/paper.dart';
import 'package:rooklab/sheets/sheet.dart';
import 'package:rooklab/sheets/sheet_fonts.dart';
import 'package:rooklab/sheets/sheet_page.dart';
import 'package:rooklab/sheets/sheet_painter.dart';
import 'package:rooklab/sheets/sheet_settings.dart';
import 'package:rooklab/storage/files.dart';
import 'package:rooklab/storage/report_storage_error.dart';

/// Shows how a sheet with exercises will look on paper, next to what can be changed, and saves it as a PDF.
class SheetScreen extends ConsumerStatefulWidget {
  const SheetScreen(this.entries, {super.key, this.title});

  final List<SheetEntry> entries;
  final String? title;

  @override
  ConsumerState<SheetScreen> createState() => _SheetScreenState();
}

class _SheetScreenState extends ConsumerState<SheetScreen> {
  late final _header = TextEditingController(text: widget.title);
  late final _footer = TextEditingController(text: ref.read(sheetOptionsProvider).footer);

  final Future<SheetFonts> _fonts = SheetFonts.load();

  /// Empty until the first one is ready.
  List<SheetPage> _pages = const [];

  /// Counts the changes, so that the last one stays.
  int _changes = 0;
  bool _isSaving = false;

  SheetOptions get _options => ref.read(sheetOptionsProvider).copyWith(header: _header.text);

  @override
  void initState() {
    super.initState();
    unawaited(_layOut());
  }

  @override
  void dispose() {
    _header.dispose();
    _footer.dispose();
    super.dispose();
  }

  Future<void> _layOut() async {
    final change = ++_changes;
    final pages = await makeSheetPages(
      widget.entries,
      _options,
      paper: ref.read(paperProvider),
      fonts: await _fonts,
    );
    if (mounted && change == _changes) setState(() => _pages = pages);
  }

  void _change(SheetOptions options) =>
      unawaited(ref.read(sheetOptionsProvider.notifier).select(options));

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isSaving = true);
    String? message;
    try {
      final bytes = await ref.read(makeSheetProvider)(widget.entries, _options);
      // Not every system allows other signs in the name of a file.
      final name = _header.text.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ').trim();
      final isSaved = await ref.read(saveFileProvider)(
        '${name.isEmpty ? l10n.sheetFileName : name}.pdf',
        bytes,
      );
      if (isSaved) message = l10n.sheetSaved;
    } on Object catch (error, stackTrace) {
      reportStorageError(error, stackTrace, 'while saving a sheet with exercises');
      message = l10n.saveFailed;
    }
    if (mounted) setState(() => _isSaving = false);
    if (message == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final options = ref.watch(sheetOptionsProvider);
    ref
      ..listen(sheetOptionsProvider, (_, _) => _layOut())
      ..listen(paperProvider, (_, _) => _layOut());

    final save = FilledButton.icon(
      onPressed: _isSaving || _pages.isEmpty ? null : _save,
      icon: const Icon(Icons.save_alt),
      label: Text(l10n.sheetSave),
    );
    final choices = _Choices(
      options,
      entries: widget.entries,
      header: _header,
      footer: _footer,
      onChanged: _change,
      onHeader: _layOut,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 840;
        return PageFrame(
          leading: IconButton(
            onPressed: () => Navigator.pop(context),
            tooltip: l10n.close,
            icon: const Icon(Icons.close),
          ),
          title: Text(l10n.sheetTitle),
          body: SafeArea(
            child: isWide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: _Preview(_pages, direction: Axis.vertical)),
                      SizedBox(
                        width: 400,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: ListView(
                                padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
                                children: [_Summary(widget.entries.length, _pages.length), choices],
                              ),
                            ),
                            Padding(padding: const EdgeInsets.fromLTRB(8, 8, 16, 16), child: save),
                          ],
                        ),
                      ),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.only(bottom: 16),
                    children: [
                      SizedBox(
                        height: math.min(420, constraints.maxHeight * 0.45),
                        child: _Preview(_pages, direction: Axis.horizontal),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [_Summary(widget.entries.length, _pages.length), choices],
                        ),
                      ),
                    ],
                  ),
          ),
          bottom: isWide
              ? null
              : SafeArea(
                  child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: save),
                ),
        );
      },
    );
  }
}

/// How much paper it will be.
class _Summary extends StatelessWidget {
  const _Summary(this.exercises, this.pages);

  final int exercises;
  final int pages;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        // Until the pages are known, the line is empty, so that nothing moves.
        pages == 0 ? '' : AppLocalizations.of(context).sheetSummary(exercises, pages),
        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
    );
  }
}

/// The pages, as large as they fit beside or above the choices.
class _Preview extends StatelessWidget {
  const _Preview(this.pages, {required this.direction});

  final List<SheetPage> pages;
  final Axis direction;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (pages.isEmpty) return const Center(child: CircularProgressIndicator());
    return ListView.separated(
      scrollDirection: direction,
      padding: const EdgeInsets.all(16),
      itemCount: pages.length,
      separatorBuilder: (_, _) => const SizedBox.square(dimension: 16),
      itemBuilder: (context, index) {
        final page = pages[index];
        final paper = AspectRatio(
          aspectRatio: page.size.aspectRatio,
          child: Semantics(
            label: l10n.sheetPageOf(index + 1, pages.length),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 8)],
              ),
              child: RepaintBoundary(child: CustomPaint(painter: SheetPainter(page))),
            ),
          ),
        );
        return direction == Axis.horizontal
            ? paper
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: paper,
                ),
              );
      },
    );
  }
}

class _Choices extends ConsumerWidget {
  const _Choices(
    this.options, {
    required this.entries,
    required this.header,
    required this.footer,
    required this.onChanged,
    required this.onHeader,
  });

  final SheetOptions options;
  final List<SheetEntry> entries;
  final TextEditingController header;
  final TextEditingController footer;
  final ValueChanged<SheetOptions> onChanged;
  final VoidCallback onHeader;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    // What makes no difference is not asked.
    final hasPlayers = entries.any(
      (entry) => entry.game.tags.players != null || entry.game.tags.occasion(l10n) != null,
    );
    final hasSolutions = entries.any((entry) {
      final start = entry.game.start;
      return start.children.isNotEmpty || start.words.isNotEmpty;
    });
    Widget choice(
      String title, {
      String? explanation,
      required bool isOn,
      required SheetOptions Function(bool isOn) change,
    }) => SwitchTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: explanation == null ? null : Text(explanation),
      value: isOn,
      onChanged: (isOn) => onChanged(change(isOn)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingTitle(l10n.sheetPerPage),
        ChoiceBar<int>(
          choices: [
            for (final count in SheetOptions.perPageChoices)
              (value: count, label: '$count', icon: null),
          ],
          selected: options.perPage,
          onSelected: (count) => onChanged(options.copyWith(perPage: count)),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: header,
          onChanged: (_) => onHeader(),
          decoration: InputDecoration(labelText: l10n.sheetHeader),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: footer,
          onChanged: (text) => onChanged(options.copyWith(footer: text)),
          decoration: InputDecoration(labelText: l10n.sheetFooter),
        ),
        const SizedBox(height: 8),
        choice(
          l10n.sheetLines,
          isOn: options.hasLines,
          change: (isOn) => options.copyWith(hasLines: isOn),
        ),
        if (hasSolutions)
          choice(
            l10n.sheetHasSolutions,
            explanation: l10n.sheetAboutSolutions,
            isOn: options.hasSolutions,
            change: (isOn) => options.copyWith(hasSolutions: isOn),
          ),
        if (hasPlayers)
          choice(
            l10n.sheetPlayers,
            explanation: l10n.sheetAboutPlayers,
            isOn: options.showsPlayers,
            change: (isOn) => options.copyWith(showsPlayers: isOn),
          ),
        choice(
          l10n.sheetFromTurn,
          explanation: l10n.sheetAboutFromTurn,
          isOn: options.isSeenFromTurn,
          change: (isOn) => options.copyWith(isSeenFromTurn: isOn),
        ),
        const SizedBox(height: 16),
        SettingTitle(l10n.sheetPaper),
        ChoiceBar<Paper>(
          choices: [
            (value: Paper.a4, label: 'A4', icon: null),
            (value: Paper.letter, label: l10n.sheetLetter, icon: null),
          ],
          selected: ref.watch(paperProvider),
          onSelected: (paper) => unawaited(ref.read(paperProvider.notifier).select(paper)),
        ),
      ],
    );
  }
}
