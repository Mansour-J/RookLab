import 'package:dartchess/dartchess.dart' show Chess, Position;
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/studies/studies.dart';
import 'package:rooklab/studies/study_cards.dart';
import 'package:rooklab/training/study_training.dart';

const studiesLocation = '/training/studies';

String folderLocation(String? folder) =>
    folder == null ? studiesLocation : '$studiesLocation/folder/$folder';

String studyLocation(String id) => '$studiesLocation/study/$id';

/// Trains these [studies], or a [folder] with all below it, or everything.
String trainLocation({Iterable<String>? studies, String? folder}) => Uri(
  path: '$studiesLocation/train',
  queryParameters: studies == null && folder == null
      ? null
      : {'studies': ?studies?.join(' '), 'folder': ?folder},
).toString();

extension CardKindWords on CardKind {
  String title(AppLocalizations l10n) => switch (this) {
    CardKind.opening => l10n.studyCardsOpening,
    CardKind.lines => l10n.studyCardsLines,
    CardKind.oneLine => l10n.studyCardsOneLine,
    CardKind.goal => l10n.studyCardsGoal,
  };

  String help(AppLocalizations l10n) => switch (this) {
    CardKind.opening => l10n.studyCardsOpeningHelp,
    CardKind.lines => l10n.studyCardsLinesHelp,
    CardKind.oneLine => l10n.studyCardsOneLineHelp,
    CardKind.goal => l10n.studyCardsGoalHelp,
  };
}

extension GoalAimWords on GoalAim {
  String title(AppLocalizations l10n) => switch (this) {
    GoalAim.mate => l10n.studyAimMate,
    GoalAim.win => l10n.studyAimWin,
    GoalAim.hold => l10n.studyAimHold,
  };
}

/// What there is to do with [cards] on the day [today]. Null if there are none.
String? statusOf(List<StudyCard> cards, DateTime today, AppLocalizations l10n) {
  if (cards.isEmpty) return null;
  final due = cards.where((it) => it.isDueOn(today)).length;
  final fresh = cards.where((it) => it.isNew).length;
  return due + fresh == 0
      ? l10n.studyKnows
      : [if (due > 0) l10n.toRepeat(due), if (fresh > 0) l10n.studyNewCards(fresh)].join(' · ');
}

/// By which position somebody knows a [study] again. One that is set up is its own picture. Of an opening, it is the
/// position in which there is a choice for the first time.
Position faceOf(Study study) {
  GameNode node = study.game.start;
  if (node.position != Chess.initial) return node.position;
  while (node.children.length == 1) {
    node = node.children.single;
  }
  return node.position;
}

/// What the user wrote as tags, one after the other.
Set<String> readTags(String text) => {
  for (final tag in text.split(','))
    if (tag.trim().isNotEmpty) tag.trim(),
};
