import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/documents/document.dart';
import 'package:rooklab/documents/documents.dart';
import 'package:rooklab/features/books/rename_dialog.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/document_table.dart';

/// Where a book is read, from where the user was, or from one of its diagrams.
String documentLocation(String id, {int? page, int? diagram}) => Uri(
  path: '/books/document/$id',
  queryParameters: page == null
      ? null
      : {'page': '$page', if (diagram != null) 'diagram': '$diagram'},
).toString();

extension DocumentProblemInWords on DocumentProblem {
  String inWords(AppLocalizations l10n) => switch (this) {
    DocumentProblem.damaged => l10n.documentDamaged,
    DocumentProblem.hasPassword => l10n.documentHasPassword,
    DocumentProblem.isLocked => l10n.documentIsLocked,
    DocumentProblem.missing => l10n.documentFileMissing,
  };
}

/// A book with pages on the shelf.
class DocumentTile extends ConsumerWidget {
  const DocumentTile(this.document, {super.key});

  final DocumentRow document;

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final title = await askForTitle(context, document.title);
    if (title == null || !context.mounted) return;
    ref.read(documentsProvider.notifier).rename(document.id, title);
  }

  void _remove(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final restore = ref.read(documentsProvider.notifier).delete(document.id);
    showWithUndo(context, l10n.documentRemoved(document.title), label: l10n.undo, onUndo: restore);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final DocumentRow(:id, :title, :pages, :place, :isPinned) = document;
    final page = pageOf(place, length: pages).floor();
    final isMissing = !(ref.watch(presentDocumentsProvider).value?.contains(id) ?? true);
    return Row(
      children: [
        Expanded(
          child: AsButton(
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: AppTheme.cardRadius,
                onTap: () => context.go(documentLocation(id)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  child: Row(
                    children: [
                      _Cover(document),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            BookTitle(title, isPinned: isPinned),
                            const SizedBox(height: 2),
                            Text(
                              [
                                document.format.label,
                                if (place == null)
                                  l10n.documentPages(pages)
                                else
                                  l10n.documentProgress(page, pages),
                                if (isMissing) l10n.documentFileMissing,
                              ].join(' · '),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            if (place != null) ...[
                              const SizedBox(height: 8),
                              ExcludeSemantics(
                                child: LinearProgressIndicator(
                                  value: page / pages,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        MenuAnchor(
          menuChildren: [
            PinItem(
              isPinned: isPinned,
              onPressed: () =>
                  ref.read(documentsProvider.notifier).setPinned(id, isPinned: !isPinned),
            ),
            for (final (icon, label, action) in [
              (Icons.edit_outlined, l10n.renameBook, () => _rename(context, ref)),
              (Icons.delete_outline, l10n.removeBook, () => _remove(context, ref)),
            ])
              AsButton(
                child: MenuItemButton(
                  onPressed: action,
                  leadingIcon: Icon(icon),
                  child: Text(label),
                ),
              ),
          ],
          builder: (context, menu, _) => IconButton(
            onPressed: () => menu.isOpen ? menu.close() : menu.open(),
            tooltip: '${l10n.moreActions}: $title',
            icon: const Icon(Icons.more_vert),
          ),
        ),
      ],
    );
  }
}

/// The title of a book on the shelf, with a pin if it stays at the top.
class BookTitle extends StatelessWidget {
  const BookTitle(this.title, {super.key, required this.isPinned});

  final String title;
  final bool isPinned;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        if (isPinned) ...[
          Icon(
            Icons.push_pin,
            size: 16,
            color: theme.colorScheme.primary,
            semanticLabel: AppLocalizations.of(context).documentIsPinned,
          ),
          const SizedBox(width: 4),
        ],
        Expanded(
          child: Text(
            title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium,
          ),
        ),
      ],
    );
  }
}

/// Keeps a book at the top of the shelf, or no longer.
class PinItem extends StatelessWidget {
  const PinItem({super.key, required this.isPinned, required this.onPressed});

  final bool isPinned;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AsButton(
      child: MenuItemButton(
        onPressed: onPressed,
        leadingIcon: Icon(isPinned ? Icons.push_pin : Icons.push_pin_outlined),
        child: Text(isPinned ? l10n.documentUnpin : l10n.documentPin),
      ),
    );
  }
}

extension on String {
  /// The name of a format, as people write it.
  String get label => switch (this) {
    'pdf' => 'PDF',
    'epub' => 'ePub',
    _ => 'DjVu',
  };
}

/// The first page, or something in its place.
class _Cover extends ConsumerWidget {
  const _Cover(this.document);

  final DocumentRow document;

  static const _size = Size(48, 66);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = Accent.values[document.title.hashCode % Accent.values.length];
    final picture = ref.watch(coverProvider(document.id)).value;
    if (picture == null) {
      return SizedBox(
        width: _size.width,
        child: AccentIcon(Icons.auto_stories_outlined, accent: accent),
      );
    }
    return Container(
      constraints: BoxConstraints.loose(_size),
      foregroundDecoration: BoxDecoration(
        borderRadius: const BorderRadius.all(Radius.circular(4)),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.all(Radius.circular(4)),
        child: Image.memory(
          picture,
          excludeFromSemantics: true,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => AccentIcon(Icons.auto_stories_outlined, accent: accent),
        ),
      ),
    );
  }
}
