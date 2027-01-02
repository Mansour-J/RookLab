import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/form_dialog.dart';
import 'package:rooklab/features/studies/card_choice.dart';
import 'package:rooklab/features/studies/folder_picker.dart';
import 'package:rooklab/features/studies/study_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/studies/folders.dart';
import 'package:rooklab/studies/keep_studies.dart';
import 'package:rooklab/studies/studies.dart';
import 'package:rooklab/studies/study_cards.dart';

/// Asks for a name, a folder and what to learn, and keeps the [studies]. Returns their identifiers, and none if the user
/// does not want to.
Future<List<String>> showKeepDialog(
  BuildContext context,
  List<NewStudy> studies, {
  String? folder,
}) async =>
    await showDialog<List<String>>(
      context: context,
      builder: (_) => _KeepDialog(studies, folder: folder),
    ) ??
    const [];

class _KeepDialog extends ConsumerStatefulWidget {
  const _KeepDialog(this.studies, {required this.folder});

  final List<NewStudy> studies;
  final String? folder;

  @override
  ConsumerState<_KeepDialog> createState() => _KeepDialogState();
}

class _KeepDialogState extends ConsumerState<_KeepDialog> {
  late final _name = TextEditingController(text: _one?.name);
  final _tags = TextEditingController();
  late String? _folder = widget.folder;
  late Side _side = widget.studies.first.side;
  CardKind? _cards;
  var _goal = const StudyGoal(GoalAim.win);

  /// Several of them keep their names and sides.
  NewStudy? get _one => widget.studies.length == 1 ? widget.studies.single : null;

  @override
  void dispose() {
    _name.dispose();
    _tags.dispose();
    super.dispose();
  }

  Future<void> _chooseFolder() async {
    final chosen = await showFolderPicker(context, current: _folder);
    if (chosen != null && mounted) setState(() => _folder = chosen.id);
  }

  void _keep() {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(studiesProvider.notifier);
    final name = _name.text.trim();
    final ids = controller.addAll(
      [
        for (final study in widget.studies)
          _one == null
              ? study
              : (
                  name: name.isNotEmpty
                      ? name
                      : study.game.position.turn == Side.white
                      ? l10n.whiteToMove
                      : l10n.blackToMove,
                  game: study.game,
                  side: _side,
                ),
      ],
      folder: _folder,
      tags: readTags(_tags.text),
      cards: _cards,
    );
    if (_cards == CardKind.goal) {
      for (final id in ids) {
        controller.change(id, (study) => study.copyWith(goal: _goal));
      }
    }
    Navigator.pop(context, ids);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final folder = ref.watch(foldersProvider)[_folder];
    return FormDialog(
      title: _one == null ? l10n.studyKeepMany(widget.studies.length) : l10n.studyKeep,
      fields: [
        if (_one != null)
          TextField(
            controller: _name,
            decoration: InputDecoration(labelText: l10n.studyName),
            onSubmitted: (_) => _keep(),
          ),
        OutlinedButton.icon(
          onPressed: _chooseFolder,
          icon: const Icon(Icons.folder_outlined),
          label: Text(folder?.name ?? l10n.studyNoFolder),
        ),
        TextField(
          controller: _tags,
          decoration: InputDecoration(labelText: l10n.studyTags, helperText: l10n.studyTagsHelp),
        ),
        if (_one != null)
          SideChoice(side: _side, onSelected: (side) => setState(() => _side = side)),
        Text(l10n.studyCardsTitle, style: theme.textTheme.titleSmall),
        CardChoice(
          cards: _cards,
          goal: _goal,
          onChanged: (cards, goal) => setState(() {
            _cards = cards;
            _goal = goal;
          }),
        ),
      ],
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        FilledButton(onPressed: _keep, child: Text(l10n.save)),
      ],
    );
  }
}
