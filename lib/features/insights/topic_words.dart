import 'package:material_ui/material_ui.dart';
import 'package:rooklab/insights/insights.dart';
import 'package:rooklab/insights/missed_chance.dart';
import 'package:rooklab/insights/mistake_cause.dart';
import 'package:rooklab/insights/topic.dart';
import 'package:rooklab/l10n/app_localizations.dart';

String percent(num part, num all) => all == 0 ? '0' : '${(100 * part / all).round()}';

/// In pawns, because hundredths of a pawn mean little to most people.
String pawns(double centipawns) => (centipawns / 100).toStringAsFixed(2);

extension TopicWords on Topic {
  String title(AppLocalizations l10n, Insights insights) => switch (this) {
    final Finding finding => finding.titleIn(l10n, insights),
    final Strength strength => strength.label(l10n),
    final MistakeCause cause => cause.label(l10n),
    final Blow blow => blow.label(l10n),
    final ChanceKind kind => kind.label(l10n),
    IdeaTopic(:final idea, :final use) => l10n.ideaTopic(idea.label(l10n), use.label(l10n)),
    _ => throw UnsupportedError('No words for $id'),
  };

  /// What there is to know about it, if the title does not say it all.
  String? about(AppLocalizations l10n, Insights insights) => switch (this) {
    final Finding finding => [finding.aboutIn(l10n, insights), finding.advice(l10n)].join(' '),
    final Strength strength => strength.aboutIn(l10n, insights),
    MistakeCause() => l10n.whyMistakes,
    Blow() => l10n.whereItHit,
    ChanceKind() => l10n.whatYouMissed,
    _ => null,
  };
}

extension FindingWords on Finding {
  String titleIn(AppLocalizations l10n, Insights insights) => switch (this) {
    Finding.oneMistake => l10n.findingOneMistake,
    Finding.unconverted => l10n.findingUnconverted,
    Finding.missedMates => l10n.findingMissedMates,
    Finding.hurry => l10n.findingHurry,
    Finding.opening => l10n.findingOpening,
    Finding.resigned => l10n.findingResigned,
    Finding.weakPart => l10n.findingWeakPart(insights.weakPart!.name),
  };

  String aboutIn(AppLocalizations l10n, Insights insights) {
    final count = insights.of(this).length;
    switch (this) {
      case Finding.oneMistake:
        return l10n.aboutOneMistake(count, insights.lost.length);
      case Finding.unconverted:
        return l10n.aboutUnconverted(insights.ahead.length, count);
      case Finding.missedMates:
        return l10n.aboutMissedMates(count);
      case Finding.hurry:
        final Insights(:hasty, :timed) = insights;
        return l10n.aboutHurry(
          percent(hasty.blunders, timed.blunders),
          percent(hasty.moves, timed.moves),
        );
      case Finding.opening:
        final (:key, :record) = insights.weakOpening!;
        return l10n.aboutOpening(
          key.name,
          key.side.name,
          percent(record.score, 1),
          percent(insights.record.score, 1),
        );
      case Finding.resigned:
        return l10n.aboutResigned(count);
      case Finding.weakPart:
        return l10n.aboutWeakPart(
          pawns(insights.parts[insights.weakPart]!.averageLoss!),
          pawns(insights.totals.averageLoss!),
        );
    }
  }

  /// What to do about it.
  String advice(AppLocalizations l10n) => switch (this) {
    Finding.oneMistake => l10n.adviseOneMistake,
    Finding.unconverted => l10n.adviseUnconverted,
    Finding.missedMates => l10n.adviseMissedMates,
    Finding.hurry => l10n.adviseHurry,
    Finding.opening => l10n.adviseOpening,
    Finding.resigned => l10n.adviseResigned,
    Finding.weakPart => l10n.adviseWeakPart,
  };

  /// Whether the button of `workOn` does what the [advice] says, so that nobody has to read it too.
  bool get isAdviceOnButton => switch (this) {
    Finding.unconverted || Finding.opening || Finding.resigned || Finding.weakPart => true,
    Finding.oneMistake || Finding.missedMates || Finding.hurry => false,
  };

  IconData get icon => switch (this) {
    Finding.oneMistake => Icons.trending_down,
    Finding.unconverted => Icons.flag_outlined,
    Finding.missedMates => Icons.gps_off,
    Finding.hurry => Icons.timer_outlined,
    Finding.opening => Icons.account_tree_outlined,
    Finding.resigned => Icons.waving_hand_outlined,
    Finding.weakPart => Icons.timeline,
  };
}

extension StrengthWords on Strength {
  String label(AppLocalizations l10n) => switch (this) {
    Strength.chancesTaken => l10n.strengthChancesTaken,
    Strength.converted => l10n.strengthConverted,
    Strength.clean => l10n.strengthClean,
    Strength.strongerHeld => l10n.strengthStrongerHeld,
  };

  String aboutIn(AppLocalizations l10n, Insights insights) => switch (this) {
    Strength.chancesTaken => l10n.aboutChancesTaken,
    Strength.converted => l10n.aboutConverted,
    Strength.clean => l10n.aboutClean,
    Strength.strongerHeld => l10n.aboutStrongerHeld,
  }(insights.of(this).length, insights.outOf(this));

  IconData get icon => switch (this) {
    Strength.chancesTaken => Icons.redeem,
    Strength.converted => Icons.emoji_events_outlined,
    Strength.clean => Icons.auto_awesome_outlined,
    Strength.strongerHeld => Icons.shield_outlined,
  };
}

extension CauseWords on MistakeCause {
  String label(AppLocalizations l10n) => switch (this) {
    MistakeCause.freePiece => l10n.causeFreePiece,
    MistakeCause.tactic => l10n.causeTactic,
    MistakeCause.mate => l10n.causeMate,
    MistakeCause.position => l10n.causePosition,
  };
}

extension BlowWords on Blow {
  String label(AppLocalizations l10n) => switch (this) {
    Blow.movedFree => l10n.blowMovedFree,
    Blow.movedTraded => l10n.blowMovedTraded,
    Blow.otherTraded => l10n.blowOtherTraded,
    Blow.otherLoose => l10n.blowOtherLoose,
    Blow.otherUnguarded => l10n.blowOtherUnguarded,
    Blow.openedLine => l10n.blowOpenedLine,
    Blow.check => l10n.blowCheck,
  };
}

extension ChanceWords on ChanceKind {
  String label(AppLocalizations l10n) => switch (this) {
    ChanceKind.wrongPiece => l10n.chanceWrongPiece,
    ChanceKind.movedFree => l10n.chanceMovedFree,
    ChanceKind.movedTraded => l10n.chanceMovedTraded,
    ChanceKind.otherTraded => l10n.chanceOtherTraded,
    ChanceKind.otherLoose => l10n.chanceOtherLoose,
    ChanceKind.otherUnguarded => l10n.chanceOtherUnguarded,
    ChanceKind.openedLine => l10n.chanceOpenedLine,
    ChanceKind.mate => l10n.chanceMate,
    ChanceKind.check => l10n.chanceCheck,
    ChanceKind.attack => l10n.chanceAttack,
    ChanceKind.quiet => l10n.chanceQuiet,
  };
}

extension IdeaWords on Idea {
  String label(AppLocalizations l10n) => switch (this) {
    Idea.freePiece => l10n.ideaFreePiece,
    Idea.fork => l10n.themeFork,
    Idea.pin => l10n.themePin,
    Idea.skewer => l10n.themeSkewer,
    Idea.discoveredAttack => l10n.themeDiscoveredAttack,
  };
}

extension IdeaUseWords on IdeaUse {
  String label(AppLocalizations l10n) => switch (this) {
    IdeaUse.taken => l10n.ideaTaken,
    IdeaUse.missed => l10n.ideaMissed,
    IdeaUse.allowed => l10n.ideaAllowed,
  };
}

extension IdeaLevelWords on IdeaLevel {
  String label(AppLocalizations l10n) => switch (this) {
    IdeaLevel.mastered => l10n.levelMastered,
    IdeaLevel.learning => l10n.levelLearning,
    IdeaLevel.needsWork => l10n.levelNeedsWork,
    IdeaLevel.unknown => l10n.levelUnknown,
  };
}
