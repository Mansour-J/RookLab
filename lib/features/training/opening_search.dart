import 'package:material_ui/material_ui.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/openings.dart';

/// Lets the user look for an opening by its name. Returns null if they choose none.
Future<Opening?> showOpeningSearch(BuildContext context, OpeningBook book) =>
    showDialog<Opening>(context: context, builder: (context) => _OpeningSearch(book));

class _OpeningSearch extends StatefulWidget {
  const _OpeningSearch(this.book);

  final OpeningBook book;

  @override
  State<_OpeningSearch> createState() => _OpeningSearchState();
}

class _OpeningSearchState extends State<_OpeningSearch> {
  late List<Opening> _found = widget.book.search('');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      autofocus: true,
                      onChanged: (text) => setState(() => _found = widget.book.search(text)),
                      decoration: InputDecoration(
                        hintText: l10n.searchOpenings,
                        prefixIcon: const Icon(Icons.search),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    tooltip: l10n.close,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _found.isEmpty
                  ? Padding(padding: const EdgeInsets.all(16), child: Text(l10n.noOpeningFound))
                  : ListView.builder(
                      itemCount: _found.length,
                      itemBuilder: (context, index) => ListTile(
                        title: Text(_found[index].name),
                        subtitle: Text('${_found[index].eco}  ${_found[index].moves}'),
                        onTap: () => Navigator.pop(context, _found[index]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
